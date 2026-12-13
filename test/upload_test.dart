import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:om_cryfio/core/crypto/encrypted_file_format.dart';
import 'package:om_cryfio/core/crypto/file_crypto.dart';
import 'package:om_cryfio/core/crypto/file_key_envelope.dart';
import 'package:om_cryfio/core/crypto/identity_crypto.dart';
import 'package:om_cryfio/features/files/application/upload_service.dart';
import 'package:om_cryfio/features/files/data/azure_blob_uploader.dart';
import 'package:om_cryfio/features/files/data/uploads_api.dart';

const _sasUrl = 'https://store.blob.core.windows.net/files/v1?sv=2026&sig=abc';

Uint8List _sample(int length) =>
    Uint8List.fromList(List<int>.generate(length, (i) => (i * 31 + 7) % 256));

Uint8List _b64(String value) =>
    Uint8List.fromList(base64Url.decode(base64Url.normalize(value)));

/// A fake backend and a fake Azure that remember everything sent to them.
final class _FakeCloud {
  _FakeCloud({
    this.expiresAt,
    this.finalStatus = 'ACTIVE',
  }) {
    backend.interceptors.add(
      InterceptorsWrapper(onRequest: (o, h) => h.resolve(_backend(o))),
    );
    azure.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final chunks = await (options.data as Stream<List<int>>).toList();
          azureCalls.add((
          url: options.uri.toString(),
          headers: Map<String, dynamic>.from(options.headers),
          body: Uint8List.fromList([for (final c in chunks) ...c]),
          ));
          handler.resolve(
            Response<dynamic>(requestOptions: options, statusCode: 201),
          );
        },
      ),
    );
  }

  final int blockSize = 1024;
  final DateTime? expiresAt;
  final String finalStatus;
  final backend = Dio(BaseOptions(baseUrl: 'http://localhost:8080'));
  final azure = Dio();
  final backendPaths = <String>[];
  final azureCalls =
  <({String url, Map<String, dynamic> headers, Uint8List body})>[];
  Map<String, dynamic>? initBody;

  Response<dynamic> _ok(
      RequestOptions options,
      Object data, [
        int status = 200,
      ]) => Response<dynamic>(
    requestOptions: options,
    statusCode: status,
    data: {'success': true, 'code': 'OK', 'data': data},
  );

  Map<String, Object> _target() => {
    'resourceId': 'res-1',
    'versionId': 'ver-1',
    'uploadUrl': _sasUrl,
    'uploadUrlExpiresAt': (expiresAt ?? DateTime.utc(2100)).toIso8601String(),
    'blockSizeBytes': blockSize,
    'blockCount':
    ((initBody!['encryptedSizeBytes'] as int) + blockSize - 1) ~/ blockSize,
    'storageServiceVersion': '2026-04-06',
  };

  Response<dynamic> _backend(RequestOptions options) {
    backendPaths.add('${options.method} ${options.path}');
    return switch (options.path) {
      '/api/v1/uploads' => () {
        initBody = Map<String, dynamic>.from(options.data as Map);
        return _ok(options, _target(), 201);
      }(),
      '/api/v1/uploads/ver-1/urls/refresh' => _ok(options, _target()),
      '/api/v1/uploads/ver-1/heartbeat' => _ok(options, {}),
      '/api/v1/uploads/ver-1/complete' => _ok(options, {
        'resourceId': 'res-1',
        'versionId': 'ver-1',
        'status': 'VERIFYING',
      }, 202),
      _ => _ok(options, {
        'resourceId': 'res-1',
        'versionId': 'ver-1',
        'status': finalStatus,
      }),
    };
  }

  UploadService service({DateTime Function()? clock}) => UploadService(
    api: UploadsApi(backend),
    azure: AzureBlobUploader(dio: azure),
    clock: clock,
    wait: (_) async {},
  );

  /// The blob Azure received, from its committed blocks.
  Uint8List storedBlob() => Uint8List.fromList([
    for (final call in azureCalls)
      if (call.url.contains('comp=block&')) ...call.body,
  ]);
}

void main() {
  group('encrypted file format', () {
    test('round-trips a file of several chunks', () async {
      final crypto = FileCrypto();
      final key = await crypto.newFileVersionKey();
      final plain = _sample(FileCrypto.defaultChunkSize + 73);

      final blob = EncryptedFileFormat.encode(
        await crypto.encryptBytes(plain, fileKey: key),
      );
      final decoded = EncryptedFileFormat.decode(blob);

      expect(decoded.chunks, hasLength(2));
      expect(await crypto.decryptBytes(decoded, fileKey: key), plain);
    });

    test('round-trips an empty file', () async {
      final crypto = FileCrypto();
      final key = await crypto.newFileVersionKey();

      final blob = EncryptedFileFormat.encode(
        await crypto.encryptBytes(Uint8List(0), fileKey: key),
      );

      expect(
        await crypto.decryptBytes(
          EncryptedFileFormat.decode(blob),
          fileKey: key,
        ),
        isEmpty,
      );
    });

    test('refuses truncated, extended or foreign bytes', () async {
      final crypto = FileCrypto();
      final key = await crypto.newFileVersionKey();
      final blob = EncryptedFileFormat.encode(
        await crypto.encryptBytes(_sample(100), fileKey: key),
      );

      expect(
            () => EncryptedFileFormat.decode(blob.sublist(0, blob.length - 1)),
        throwsFormatException,
      );
      expect(
            () => EncryptedFileFormat.decode([...blob, 0]),
        throwsFormatException,
      );
      expect(
            () => EncryptedFileFormat.decode([0x50, ...blob.sublist(1)]),
        throwsFormatException,
      );
    });
  });

  group('file key envelope', () {
    test('only the recipient can open it', () async {
      final identity = await IdentityCrypto().generateIdentity();
      final stranger = await IdentityCrypto().generateIdentity();
      final fileKey = SecretKey(_sample(32));
      final envelope = FileKeyEnvelope();

      final wrapped = await envelope.wrap(
        fileKey: fileKey,
        recipientPublicKey: identity.publicKey,
      );
      expect(wrapped, hasLength(FileKeyEnvelope.length));

      final opened = await envelope.unwrap(
        envelope: wrapped,
        recipient: identity,
      );
      expect(await opened.extractBytes(), _sample(32));

      await expectLater(
        envelope.unwrap(envelope: wrapped, recipient: stranger),
        throwsA(isA<SecretBoxAuthenticationError>()),
      );
    });
  });

  group('upload', () {
    test('encrypts, uploads in blocks, completes and polls', () async {
      final cloud = _FakeCloud();
      final identity = await IdentityCrypto().generateIdentity();
      final plain = _sample(3000);
      final progress = <int>[];

      final result = await cloud.service().uploadFile(
        fileName: ' notes.txt ',
        bytes: plain,
        accountId: 'acc-1',
        identityPublicKey: identity.publicKey,
        onProgress: (sent, total) => progress.add(sent),
      );

      expect(result.resourceId, 'res-1');
      expect(cloud.backendPaths, [
        'POST /api/v1/uploads',
        'POST /api/v1/uploads/ver-1/complete',
        'GET /api/v1/uploads/ver-1',
      ]);

      final init = cloud.initBody!;
      expect(init['fileName'], 'notes.txt');
      expect(init['parentFolderId'], isNull);
      expect(init['plaintextSizeBytes'], 3000);
      expect(init['chunkCount'], 1);

      // Blocks of 1024 bytes, then the block list, none with a token.
      final blob = cloud.storedBlob();
      expect(init['encryptedSizeBytes'], blob.length);
      expect(progress.last, blob.length);
      final blockCalls = cloud.azureCalls.length - 1;
      expect(blockCalls, (blob.length + 1023) ~/ 1024);
      expect(cloud.azureCalls.last.url, endsWith('&comp=blocklist'));
      for (final call in cloud.azureCalls) {
        expect(call.url, startsWith(_sasUrl));
        expect(call.headers['x-ms-version'], '2026-04-06');
        expect(call.headers.containsKey('Authorization'), isFalse);
      }

      // The hash matches, and the owner can open the stored file.
      final hash = await Sha256().hash(blob);
      expect(_b64(init['ciphertextSha256'] as String), hash.bytes);
      final envelope = (init['keyEnvelopes'] as List).single as Map;
      expect(envelope['recipientAccountId'], 'acc-1');
      final fileKey = await FileKeyEnvelope().unwrap(
        envelope: _b64(envelope['encryptedDek'] as String),
        recipient: identity,
      );
      final decrypted = await FileCrypto().decryptBytes(
        EncryptedFileFormat.decode(blob),
        fileKey: fileKey,
      );
      expect(decrypted, plain);
    });

    test('gets a new URL when the old one is about to expire', () async {
      final now = DateTime.utc(2026, 12, 12, 10);
      final cloud = _FakeCloud(expiresAt: now.add(const Duration(seconds: 30)));
      final identity = await IdentityCrypto().generateIdentity();

      await cloud
          .service(clock: () => now)
          .uploadFile(
        fileName: 'a.bin',
        bytes: _sample(10),
        accountId: 'acc-1',
        identityPublicKey: identity.publicKey,
      );

      expect(
        cloud.backendPaths,
        contains('POST /api/v1/uploads/ver-1/urls/refresh'),
      );
    });

    test('a failed check becomes an UploadException', () async {
      final cloud = _FakeCloud(finalStatus: 'FAILED');
      final identity = await IdentityCrypto().generateIdentity();

      await expectLater(
        cloud.service().uploadFile(
          fileName: 'a.bin',
          bytes: _sample(10),
          accountId: 'acc-1',
          identityPublicKey: identity.publicKey,
        ),
        throwsA(isA<UploadException>()),
      );
    });

    test('an empty name is refused before anything is sent', () async {
      final cloud = _FakeCloud();

      await expectLater(
        cloud.service().uploadFile(
          fileName: '  ',
          bytes: _sample(10),
          accountId: 'acc-1',
          identityPublicKey: _sample(32),
        ),
        throwsA(isA<UploadException>()),
      );
      expect(cloud.backendPaths, isEmpty);
    });
  });
}