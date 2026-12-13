import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:om_cryfio/core/crypto/encrypted_file_format.dart';
import 'package:om_cryfio/core/crypto/file_crypto.dart';
import 'package:om_cryfio/core/crypto/file_key_envelope.dart';
import 'package:om_cryfio/core/crypto/identity_crypto.dart';
import 'package:om_cryfio/core/network/api_response.dart';
import 'package:om_cryfio/features/files/application/download_service.dart';
import 'package:om_cryfio/features/files/data/azure_blob_downloader.dart';
import 'package:om_cryfio/features/files/data/files_api.dart';
import 'package:om_cryfio/features/files/data/resources_api.dart';

Uint8List _sample(int length) =>
    Uint8List.fromList(List<int>.generate(length, (i) => (i * 31 + 7) % 256));

/// A Dio whose requests are answered by [reply]. [requests] records them.
Dio _fake(
  List<RequestOptions> requests,
  Response<dynamic> Function(RequestOptions options) reply, {
  String? baseUrl = 'http://localhost:8080',
}) {
  final dio = Dio(BaseOptions(baseUrl: baseUrl ?? ''));
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        requests.add(options);
        final response = reply(options);
        if ((response.statusCode ?? 500) >= 400) {
          handler.reject(
            DioException(
              requestOptions: options,
              type: DioExceptionType.badResponse,
              response: response,
            ),
          );
        } else {
          handler.resolve(response);
        }
      },
    ),
  );
  return dio;
}

Response<dynamic> _ok(
  RequestOptions options,
  Object? data, {
  int status = 200,
  String code = 'OK',
  Map<String, List<String>> headers = const {},
}) => Response<dynamic>(
  requestOptions: options,
  statusCode: status,
  headers: Headers.fromMap(headers),
  data: {'success': true, 'status': status, 'code': code, 'data': data},
);

const _sas = 'https://store.blob.core.windows.net/files/v1?sv=2026&sig=abc';

/// An encrypted file as Azure would store it, with its key wrapped for
/// [owner].
Future<({Uint8List blob, Uint8List dek, int chunks})> _stored(
  Uint8List plain,
  IdentityKeyPair owner,
) async {
  final crypto = FileCrypto();
  final key = await crypto.newFileVersionKey();
  final encrypted = await crypto.encryptBytes(plain, fileKey: key);
  final dek = await FileKeyEnvelope().wrap(
    fileKey: key,
    recipientPublicKey: owner.publicKey,
  );
  return (
    blob: EncryptedFileFormat.encode(encrypted),
    dek: dek,
    chunks: encrypted.chunks.length,
  );
}

void main() {
  group('recycle bin', () {
    test('lists the bin with paging headers and days left', () async {
      final requests = <RequestOptions>[];
      final api = FilesApi(
        _fake(
          requests,
          (o) => _ok(
            o,
            [
              {
                'id': 'f1',
                'name': 'report.pdf',
                'fileExtension': 'pdf',
                'parentFolderId': null,
                'deletedAt': '2026-12-10T10:00:00Z',
              },
            ],
            headers: {
              'X-Page': ['0'],
              'X-Page-Size': ['50'],
              'X-Has-Next': ['true'],
            },
          ),
        ),
      );

      final page = await api.listRecycleBin();

      expect(requests.single.path, '/api/v1/files/recycle-bin');
      expect(requests.single.queryParameters, {'page': 0, 'size': 50});
      expect(page.hasNext, isTrue);
      final file = page.items.single;
      expect(file.name, 'report.pdf');
      expect(file.purgeAt, DateTime.utc(2026, 12, 17, 10));
      expect(file.daysLeft(DateTime.utc(2026, 12, 13, 9)), 5);
      expect(file.daysLeft(DateTime.utc(2026, 12, 18)), 0);
    });

    test(
      'delete, restore and permanent delete call the right endpoints',
      () async {
        final requests = <RequestOptions>[];
        final api = FilesApi(
          _fake(
            requests,
            (o) =>
                _ok(o, null, status: o.path.endsWith('permanent') ? 202 : 200),
          ),
        );

        await api.moveToRecycleBin('f1');
        await api.restore('f1');
        await api.deletePermanently('f1');

        expect(
          [for (final r in requests) '${r.method} ${r.path}'],
          [
            'DELETE /api/v1/files/f1',
            'POST /api/v1/files/f1/restore',
            'DELETE /api/v1/files/f1/permanent',
          ],
        );
      },
    );

    test('a 409 becomes an ApiException', () async {
      final api = FilesApi(
        _fake(
          [],
          (o) => Response<dynamic>(
            requestOptions: o,
            statusCode: 409,
            data: {
              'success': false,
              'status': 409,
              'code': 'CONFLICT',
              'message': 'File is already in the recycle bin',
            },
          ),
        ),
      );

      await expectLater(
        api.moveToRecycleBin('f1'),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'statusCode', 409)
              .having((e) => e.message, 'message', contains('recycle bin')),
        ),
      );
    });

    test('a move reads parentFolderId', () async {
      final api = ResourcesApi(
        _fake(
          [],
          (o) => _ok(o, {
            'id': 'f1',
            'parentFolderId': 'folder-2',
            'updatedAt': '2026-12-13T10:00:00Z',
          }),
        ),
      );

      final moved = await api.move(id: 'f1', parentFolderId: 'folder-2');

      expect(moved.parentFolderId, 'folder-2');
    });
  });

  group('download', () {
    late IdentityKeyPair owner;
    setUpAll(() async => owner = await IdentityCrypto().generateIdentity());

    Future<
      ({
        DownloadService service,
        List<RequestOptions> backend,
        List<RequestOptions> azure,
      })
    >
    setUpCloud(
      Uint8List plain, {
      int azureFailures = 0,
      int? reportedPlainSize,
    }) async {
      final stored = await _stored(plain, owner);
      final backend = <RequestOptions>[];
      final azure = <RequestOptions>[];
      var failures = azureFailures;
      final service = DownloadService(
        api: FilesApi(
          _fake(
            backend,
            (o) => _ok(o, {
              'encryptedDek': base64Url.encode(stored.dek).replaceAll('=', ''),
              'plaintextSizeBytes': reportedPlainSize ?? plain.length,
              'encryptedSizeBytes': stored.blob.length,
              'chunkCount': stored.chunks,
              'downloadUrl': _sas,
              'downloadUrlExpiresAt': '2100-01-01T00:00:00Z',
            }),
          ),
        ),
        azure: AzureBlobDownloader(
          dio: _fake(azure, (o) {
            if (failures > 0) {
              failures--;
              return Response<dynamic>(requestOptions: o, statusCode: 403);
            }
            return Response<dynamic>(
              requestOptions: o,
              statusCode: 200,
              data: stored.blob,
            );
          }, baseUrl: null),
        ),
      );
      return (service: service, backend: backend, azure: azure);
    }

    test('downloads and decrypts a file of several chunks', () async {
      final plain = _sample(FileCrypto.defaultChunkSize + 500);
      final cloud = await setUpCloud(plain);

      final result = await cloud.service.downloadFile(
        fileId: 'f1',
        identity: owner,
      );

      expect(result, plain);
      expect(cloud.backend.single.path, '/api/v1/files/f1/download');
      expect(cloud.azure.single.uri.toString(), _sas);
      expect(cloud.azure.single.headers.containsKey('Authorization'), isFalse);
    });

    test('gets a new URL once when Azure refuses the old one', () async {
      final cloud = await setUpCloud(_sample(10), azureFailures: 1);

      final result = await cloud.service.downloadFile(
        fileId: 'f1',
        identity: owner,
      );

      expect(result, _sample(10));
      expect(cloud.backend, hasLength(2));
      expect(cloud.azure, hasLength(2));
    });

    test('another account\'s key can\'t open it', () async {
      final cloud = await setUpCloud(_sample(10));
      final stranger = await IdentityCrypto().generateIdentity();

      await expectLater(
        cloud.service.downloadFile(fileId: 'f1', identity: stranger),
        throwsA(isA<DownloadException>()),
      );
    });

    test('sizes that don\'t match are refused', () async {
      final cloud = await setUpCloud(_sample(10), reportedPlainSize: 11);

      await expectLater(
        cloud.service.downloadFile(fileId: 'f1', identity: owner),
        throwsA(isA<DownloadException>()),
      );
    });
  });
}
