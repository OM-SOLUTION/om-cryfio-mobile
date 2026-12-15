import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:om_cryfio/core/crypto/encrypted_file_format.dart';
import 'package:om_cryfio/core/crypto/identity_crypto.dart';
import 'package:om_cryfio/core/network/api_response.dart';
import 'package:om_cryfio/features/auth/application/auth_gate.dart';
import 'package:om_cryfio/features/files/application/download_service.dart';
import 'package:om_cryfio/features/files/application/download_tracker.dart';
import 'package:om_cryfio/features/files/application/file_key.dart';
import 'package:om_cryfio/features/files/application/file_opener_gateway.dart';
import 'package:om_cryfio/features/files/application/file_picker_gateway.dart';
import 'package:om_cryfio/features/files/application/files_providers.dart';
import 'package:om_cryfio/features/files/application/upload_service.dart';
import 'package:om_cryfio/features/files/application/upload_tracker.dart';
import 'package:om_cryfio/features/files/application/uploads_providers.dart';
import 'package:om_cryfio/features/files/data/azure_blob_downloader.dart';
import 'package:om_cryfio/features/files/data/azure_blob_uploader.dart';
import 'package:om_cryfio/features/files/data/files_api.dart';
import 'package:om_cryfio/features/files/data/files_repository.dart';
import 'package:om_cryfio/features/files/data/resources_api.dart';
import 'package:om_cryfio/features/files/data/uploads_api.dart';
import 'package:om_cryfio/features/files/domain/file_item.dart';
import 'package:om_cryfio/ui/file_activity.dart';
import 'package:om_cryfio/ui/file_kind.dart';

String _b64(List<int> bytes) => base64Url.encode(bytes).replaceAll('=', '');

Response<dynamic> _ok(RequestOptions o, Object data, [int status = 200]) =>
    Response<dynamic>(
      requestOptions: o,
      statusCode: status,
      data: {'success': true, 'code': 'OK', 'data': data},
      headers: Headers.fromMap({
        'x-has-next': [o.queryParameters['page'] == 0 ? 'true' : 'false'],
      }),
    );

/// A Dio whose requests are all answered by [reply].
Dio _dio(Response<dynamic> Function(RequestOptions options) reply) {
  final dio = Dio(BaseOptions(baseUrl: 'http://localhost:8080'));
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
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

Map<String, Object?> _resource(String id, String type, String name) => {
  'id': id,
  'type': type,
  'name': name,
  'plaintextSizeBytes': type == 'FILE' ? 2048 : null,
  'createdAt': '2026-12-01T10:00:00Z',
  'updatedAt': type == 'FILE'
      ? '2026-12-01T10:00:01Z'
      : '2026-12-05T10:00:00Z',
};

final class _Opener implements FileOpenerGateway {
  OpenOutcome outcome = OpenOutcome.opened;
  final opened = <String>[];
  var cleared = 0;

  @override
  Future<OpenOutcome> open({
    required String name,
    required Uint8List bytes,
  }) async {
    opened.add(name);
    return outcome;
  }

  @override
  Future<void> clear() async => cleared++;
}

PickedFile _picked(String name, int size) => PickedFile(
  name: name,
  size: size,
  readBytes: () async => Uint8List.fromList(List.filled(size, 7)),
);

void main() {
  group('the files repository', () {
    test('reads every page and shows what the backend sent', () async {
      final seen = <int>[];
      final api = ResourcesApi(
        _dio((o) {
          final page = o.queryParameters['page'] as int;
          seen.add(page);
          return _ok(o, [
            page == 0
                ? _resource('f1', 'FOLDER', 'Docs')
                : _resource('x1', 'FILE', 'Plan.pdf'),
          ]);
        }),
      );

      final items = await ApiFilesRepository(api).list();

      expect(seen, [0, 1]);
      expect(items.map((i) => i.id), ['f1', 'x1']);
      expect(items[0].kind, FileKind.folder);
      expect(items[0].details, '');
      // The folder changed days after it was made, the file one second after.
      expect(items[0].activity!.kind, FileActivityKind.edited);
      expect(items[1].kind, FileKind.pdf);
      expect(items[1].details, '2.0 KB');
      expect(items[1].activity!.kind, FileActivityKind.uploaded);
    });

    test('makes a folder and renames an item', () async {
      final paths = <String>[];
      final api = ResourcesApi(
        _dio((o) {
          paths.add('${o.method} ${o.path}');
          return o.method == 'POST'
              ? _ok(o, {
                  'folderId': 'new-1',
                  'name': 'Taxes',
                  'createdAt': '2026-12-01T10:00:00Z',
                }, 201)
              : _ok(o, {
                  'id': 'x1',
                  'type': 'FILE',
                  'name': 'B.txt',
                  'updatedAt': '2026-12-01T10:00:00Z',
                });
        }),
      );
      final repository = ApiFilesRepository(api);

      final folder = await repository.createFolder(name: 'Taxes');
      await repository.rename(id: 'x1', name: 'B.txt');

      expect(folder.id, 'new-1');
      expect(folder.isFolder, isTrue);
      expect(paths, ['POST /api/v1/folders', 'PATCH /api/v1/resources/x1/name']);
    });
  });

  group('encrypting and decrypting off the main thread', () {
    test('what prepareUpload makes, decryptBlob opens', () async {
      final identity = await IdentityCrypto().generateIdentity();
      final plain = Uint8List.fromList(List.generate(5000, (i) => i % 251));

      final prepared = await UploadService.prepareUpload(
        plain,
        identity.publicKey,
      );
      final encrypted = EncryptedFileFormat.decode(prepared.blob);
      final back = await DownloadService.decryptBlob(
        encrypted,
        prepared.wrappedKey,
        identity,
      );

      expect(back, plain);
      expect(prepared.chunkCount, encrypted.chunks.length);
    });

    test('another account\'s key cannot open it', () async {
      final mine = await IdentityCrypto().generateIdentity();
      final other = await IdentityCrypto().generateIdentity();
      final prepared = await UploadService.prepareUpload(
        Uint8List(100),
        mine.publicKey,
      );

      await expectLater(
        DownloadService.decryptBlob(
          EncryptedFileFormat.decode(prepared.blob),
          prepared.wrappedKey,
          other,
        ),
        throwsA(isA<DownloadException>()),
      );
    });
  });

  group('error messages', () {
    test('uploads', () {
      expect(
        uploadErrorMessage(
          const ApiException(
            message: 'Storage quota would be exceeded',
            code: ApiErrorCode.conflict,
          ),
        ),
        contains('storage is full'),
      );
      expect(
        uploadErrorMessage(const ApiException(message: 'Folder not found')),
        contains('Check your connection'),
        reason: 'no status code means the server was not reached',
      );
      expect(
        uploadErrorMessage(
          const ApiException(message: 'Folder not found', statusCode: 404),
        ),
        'Folder not found',
      );
      expect(
        uploadErrorMessage(const UploadException('Too big.')),
        'Too big.',
      );
      expect(uploadErrorMessage(StateError('x')), contains('failed'));
    });

    test('downloads', () {
      expect(
        downloadErrorMessage(
          const ApiException(
            message: 'x',
            statusCode: 404,
            code: ApiErrorCode.notFound,
          ),
        ),
        contains('could not be found'),
      );
      expect(
        downloadErrorMessage(const DownloadException('Damaged.')),
        'Damaged.',
      );
    });
  });

  group('the upload tracker', () {
    late FileKey key;
    late ProviderContainer container;
    var backendHits = <String>[];

    ProviderContainer containerFor(
      Response<dynamic> Function(RequestOptions) backend,
    ) {
      final azure = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (o, h) => h.resolve(
              Response<dynamic>(requestOptions: o, statusCode: 201),
            ),
          ),
        );
      final service = UploadService(
        api: UploadsApi(_dio(backend)),
        azure: AzureBlobUploader(dio: azure),
        wait: (_) async {},
      );
      final c = ProviderContainer(
        overrides: [
          uploadServiceProvider.overrideWithValue(service),
          filesRepositoryProvider.overrideWithValue(_NoFiles()),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    setUp(() async {
      final identity = await IdentityCrypto().generateIdentity();
      key = FileKey(identity: identity, accountId: 'acc-1');
      backendHits = [];
    });

    Response<dynamic> happy(RequestOptions o) {
      backendHits.add('${o.method} ${o.path}');
      return switch (o.path) {
        '/api/v1/uploads' => _ok(o, {
          'resourceId': 'res-1',
          'versionId': 'ver-1',
          'uploadUrl': 'https://store.blob.core.windows.net/f/v?sig=1',
          'uploadUrlExpiresAt': DateTime.utc(2100).toIso8601String(),
          'blockSizeBytes': 1024,
          'blockCount':
              (((o.data as Map)['encryptedSizeBytes'] as int) + 1023) ~/ 1024,
          'storageServiceVersion': '2026-04-06',
        }, 201),
        _ => _ok(o, {
          'resourceId': 'res-1',
          'versionId': 'ver-1',
          'status': 'ACTIVE',
        }),
      };
    }

    test('goes through the phases and ends done', () async {
      container = containerFor(happy);
      final phases = <UploadPhase>[];
      container.listen(uploadTrackerProvider, (_, s) {
        if (s != null) phases.add(s.phase);
      });

      await container
          .read(uploadTrackerProvider.notifier)
          .start(file: _picked('notes.txt', 3000), folderId: null, key: key);

      final state = container.read(uploadTrackerProvider)!;
      expect(state.phase, UploadPhase.done);
      expect(state.name, 'notes.txt');
      expect(phases.first, UploadPhase.encrypting);
      expect(phases, contains(UploadPhase.sending));
      expect(backendHits.first, 'POST /api/v1/uploads');
      container.read(uploadTrackerProvider.notifier).dismiss();
      expect(container.read(uploadTrackerProvider), isNull);
    });

    test('a refused upload ends failed, with the reason', () async {
      container = containerFor(
        (o) => Response<dynamic>(
          requestOptions: o,
          statusCode: 409,
          data: {
            'success': false,
            'code': 'CONFLICT',
            'message': 'Storage quota would be exceeded',
          },
        ),
      );

      await container
          .read(uploadTrackerProvider.notifier)
          .start(file: _picked('big.bin', 100), folderId: null, key: key);

      final state = container.read(uploadTrackerProvider)!;
      expect(state.phase, UploadPhase.failed);
      expect(state.error, contains('storage is full'));
    });
  });

  group('the download tracker', () {
    late IdentityKeyPair identity;
    late Uint8List plain;
    late PreparedUpload prepared;

    setUp(() async {
      identity = await IdentityCrypto().generateIdentity();
      plain = Uint8List.fromList(List.generate(3000, (i) => (i * 7) % 256));
      prepared = await UploadService.prepareUpload(plain, identity.publicKey);
    });

    ProviderContainer containerFor(_Opener opener, {Uint8List? blob}) {
      final api = FilesApi(
        _dio(
          (o) => _ok(o, {
            'encryptedDek': _b64(prepared.wrappedKey),
            'plaintextSizeBytes': plain.length,
            'encryptedSizeBytes': prepared.blob.length,
            'chunkCount': prepared.chunkCount,
            'downloadUrl': 'https://store.blob.core.windows.net/f/v?sig=1',
            'downloadUrlExpiresAt': DateTime.utc(2100).toIso8601String(),
          }),
        ),
      );
      final azure = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (o, h) => h.resolve(
              Response<List<int>>(
                requestOptions: o,
                statusCode: 200,
                data: blob ?? prepared.blob,
              ),
            ),
          ),
        );
      final c = ProviderContainer(
        overrides: [
          // The tracker drops a file that arrives after sign-out.
          authGateProvider.overrideWithValue(AuthGate.signedIn),
          fileOpenerProvider.overrideWithValue(opener),
          downloadServiceProvider.overrideWithValue(
            DownloadService(api: api, azure: AzureBlobDownloader(dio: azure)),
          ),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    test('downloads, decrypts and opens the file', () async {
      final opener = _Opener();
      final container = containerFor(opener);

      await container
          .read(downloadTrackerProvider.notifier)
          .start(
            resourceId: 'x1',
            name: 'Plan.pdf',
            key: FileKey(identity: identity, accountId: 'acc-1'),
          );

      expect(container.read(downloadTrackerProvider)!.phase, DownloadPhase.done);
      expect(opener.opened, ['Plan.pdf']);
      expect(opener.cleared, 1, reason: 'cleared when the tracker starts');
    });

    test('no app for the file type is explained', () async {
      final opener = _Opener()..outcome = OpenOutcome.noApp;
      final container = containerFor(opener);

      await container
          .read(downloadTrackerProvider.notifier)
          .start(
            resourceId: 'x1',
            name: 'Odd.xyz',
            key: FileKey(identity: identity, accountId: 'acc-1'),
          );

      final state = container.read(downloadTrackerProvider)!;
      expect(state.phase, DownloadPhase.failed);
      expect(state.error, contains('No app'));
    });

    test('a wrong key says so', () async {
      final other = await IdentityCrypto().generateIdentity();
      final container = containerFor(_Opener());

      await container
          .read(downloadTrackerProvider.notifier)
          .start(
            resourceId: 'x1',
            name: 'Plan.pdf',
            key: FileKey(identity: other, accountId: 'acc-2'),
          );

      final state = container.read(downloadTrackerProvider)!;
      expect(state.phase, DownloadPhase.failed);
      expect(state.error, contains('key'));
    });
  });
}

final class _NoFiles implements FilesRepository {
  @override
  Future<List<FileItem>> list({String? parentFolderId}) async => const [];

  @override
  Future<FileItem> createFolder({
    required String name,
    String? parentFolderId,
  }) => throw UnimplementedError();

  @override
  Future<void> rename({required String id, required String name}) async {}
}
