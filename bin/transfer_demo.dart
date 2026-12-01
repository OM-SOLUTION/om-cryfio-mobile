// ignore_for_file: avoid_print
// End-to-end proof of upload and download against a local backend and Garage.
//
// It registers a throwaway account, logs in, then encrypts files, uploads them,
// downloads them and checks they come back byte for byte, and checks that
// tampering and wrong keys are refused.
//
//   dart run -DBACKEND_LOG=<path to the backend's console output> \
//     bin/transfer_demo.dart
//
// The backend prints the registration's email code to its console, so the
// demo reads it from BACKEND_LOG (the file the backend's output goes to).
// API_BASE_URL defaults to http://localhost:8080.
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:dio/dio.dart';

import 'package:om_cryfio/core/crypto/dek_envelope.dart';
import 'package:om_cryfio/core/crypto/identity_crypto.dart';
import 'package:om_cryfio/features/auth/application/login_flow.dart';
import 'package:om_cryfio/features/auth/application/registration_flow.dart';
import 'package:om_cryfio/features/auth/data/datasources/auth_api.dart';
import 'package:om_cryfio/features/auth/data/datasources/registration_api.dart';
import 'package:om_cryfio/features/auth/data/registration_crypto_service.dart';
import 'package:om_cryfio/features/files/data/datasources/files_api.dart';
import 'package:om_cryfio/features/files/data/datasources/object_store_client.dart';
import 'package:om_cryfio/features/files/data/services/file_transfer_service.dart';

const baseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'http://localhost:8080',
);
const backendLog = String.fromEnvironment('BACKEND_LOG');

var failures = 0;

void check(String name, bool ok, [String detail = '']) {
  if (!ok) failures++;
  print(
    '${ok ? '  PASS' : '  FAIL'}  $name${detail.isEmpty ? '' : '  ($detail)'}',
  );
}

Future<void> expectError(
  String name,
  Future<void> Function() action,
  bool Function(Object error) matches,
) async {
  try {
    await action();
    check(name, false, 'it was accepted');
  } catch (error) {
    check(name, matches(error), '$error');
  }
}

/// A store that flips one byte of everything it reads.
final class TamperingStore extends ObjectStoreClient {
  @override
  Future<Uint8List> get(
    String url, {
    void Function(int receivedBytes, int totalBytes)? onProgress,
  }) async {
    final bytes = Uint8List.fromList(
      await super.get(url, onProgress: onProgress),
    );
    bytes[bytes.length - 20] ^= 0x01;
    return bytes;
  }
}

Uint8List sample(int length, int seed) {
  final random = Random(seed);
  return Uint8List.fromList(List.generate(length, (_) => random.nextInt(256)));
}

bool sameBytes(Uint8List a, Uint8List b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

Future<String> readEmailCode(String email) async {
  if (backendLog.isEmpty) {
    throw StateError(
      'Pass -DBACKEND_LOG=<path to the backend console output>.',
    );
  }
  final pattern = RegExp(
    'DEV EMAIL VERIFICATION: email=${RegExp.escape(email)}, code=(\\d+)',
  );
  for (var i = 0; i < 40; i++) {
    final text = await File(backendLog).readAsString();
    final matches = pattern.allMatches(text).toList();
    if (matches.isNotEmpty) return matches.last.group(1)!;
    await Future<void>.delayed(const Duration(milliseconds: 500));
  }
  throw StateError('The email code for $email did not show in $backendLog.');
}

Future<void> main() async {
  final stopwatch = Stopwatch()..start();
  final json = BaseOptions(
    baseUrl: baseUrl,
    headers: {'Accept': 'application/json', 'Content-Type': 'application/json'},
    connectTimeout: const Duration(seconds: 15),
    receiveTimeout: const Duration(seconds: 60),
    sendTimeout: const Duration(seconds: 60),
  );
  final plain = Dio(json);

  print('Backend: $baseUrl');

  // ---- an account, as the app would make one --------------------------------
  final stamp = DateTime.now().millisecondsSinceEpoch;
  final email = 'transfer.$stamp@example.com';
  const password = 'demo-password-only-for-local-test';
  print('\n[1] Registering $email (a few seconds: Argon2 runs twice)');

  final registration = RegistrationApi(plain);
  final flow = RegistrationFlow(registration);
  final pending = await flow.startRegistration(
    email: email,
    firstName: 'Transfer',
    lastName: 'Demo',
    username: 'tr$stamp',
  );
  final verified = await flow.verifyEmail(
    accountId: pending.accountId,
    code: await readEmailCode(email),
  );
  final payload = await RegistrationCryptoService().createRegistrationPayload(
    email: verified.email,
    password: password,
    accountId: verified.accountId,
  );
  await registration.uploadEncryptionMaterial(
    registrationToken: verified.registrationToken,
    encryptionMaterial: payload,
  );
  final accountId = verified.accountId;
  check('account created', true, accountId);

  // ---- login ----------------------------------------------------------------
  print('\n[2] Logging in');
  final tokens = await LoginFlow(AuthApi(plain))
      .login(email: email, password: password, deviceName: 'transfer_demo');
  check('got an access token', tokens.accessToken.isNotEmpty);

  final authed = Dio(json)
    ..options.headers['Authorization'] = 'Bearer ${tokens.accessToken}';
  final api = FilesApi(authed);

  // ---- the key pair, as the app will get it after login ---------------------
  // (The backend has no endpoint to read the key backup yet, so the demo keeps
  // what it uploaded and opens it the way the app will.)
  print('\n[3] Opening the private key backup with the password');
  final backup = EncryptedIdentityBackup.fromJson(
    Map<String, dynamic>.from(payload['privateKeyBackup'] as Map),
  );
  final identity = await IdentityCrypto().decryptPrivateKeyBackup(
    password: password,
    accountId: accountId,
    backup: backup,
  );
  check(
    'the recovered public key is the registered one',
    base64UrlEncode(identity.publicKey) ==
        base64UrlEncode(
          base64Url.decode(
            base64Url.normalize(
              (payload['encryptionIdentity'] as Map)['publicKey'] as String,
            ),
          ),
        ),
  );

  final service = FileTransferService(api: api, store: ObjectStoreClient());

  // ---- folder ----------------------------------------------------------------
  print('\n[4] Creating a folder');
  final folder = await api.createFolder(name: 'Demo $stamp');
  check('folder created', folder.id.isNotEmpty, folder.id);

  // ---- round trips -----------------------------------------------------------
  print('\n[5] Upload, download and compare');
  final uploaded = <String, (String, Uint8List)>{};
  final cases = <(String, int, int)>[
    ('hello.txt', 1024, 1),
    ('empty.bin', 0, 2),
    ('three-and-a-half.bin', 3 * 1024 * 1024 + 512 * 1024, 3),
    ('twenty-mib.bin', 20 * 1024 * 1024, 4),
  ];
  for (final (name, size, seed) in cases) {
    final content = sample(size, seed);
    final watch = Stopwatch()..start();
    final result = await service.upload(
      plaintext: content,
      fileName: name,
      parentFolderId: folder.id,
      accountId: accountId,
      publicKey: identity.publicKey,
    );
    final up = watch.elapsedMilliseconds;
    watch.reset();
    final back = await service.download(
      resourceId: result.resourceId,
      identity: identity,
      accountId: accountId,
    );
    final down = watch.elapsedMilliseconds;
    uploaded[name] = (result.resourceId, content);
    check(
      '$name ($size bytes) comes back identical',
      // The 20 MiB file must also have gone as more than one part.
      sameBytes(content, back) &&
          (name != 'twenty-mib.bin' || result.parts > 1),
      '${result.parts} part(s), stored ${result.encryptedSizeBytes} bytes, '
          'up ${up}ms, down ${down}ms',
    );
  }

  // ---- listing --------------------------------------------------------------
  print('\n[6] Listing the folder');
  final page = await api.browse(parentFolderId: folder.id);
  final names = page.items.map((e) => e.name).toSet();
  check(
    'the listing has the four files',
    names.containsAll(cases.map((c) => c.$1)) && page.items.length == 4,
    names.join(', '),
  );
  final listed = page.items.firstWhere((e) => e.name == 'hello.txt');
  check(
    'sizes match: plain 1024, extension "txt"',
    listed.plaintextSizeBytes == 1024 && listed.fileExtension == 'txt',
    'plain ${listed.plaintextSizeBytes}, encrypted ${listed.encryptedSizeBytes}',
  );

  // ---- refusals --------------------------------------------------------------
  print('\n[7] Things that must be refused');
  final hello = uploaded['hello.txt']!;

  await expectError(
    'a changed byte in the stored file fails to decrypt',
    () => FileTransferService(
      api: api,
      store: TamperingStore(),
    ).download(resourceId: hello.$1, identity: identity, accountId: accountId),
    (e) => e is FileTransferException,
  );

  final stranger = await IdentityCrypto().generateIdentity();
  await expectError(
    'another key cannot open the key envelope',
    () => service.download(
      resourceId: hello.$1,
      identity: stranger,
      accountId: accountId,
    ),
    (e) => e is FileTransferException && e.message.contains('key cannot open'),
  );

  await expectError(
    'a wrong ciphertext hash is refused when the upload is completed',
    () async {
      final content = sample(2048, 9);
      final key = SecretKey(sample(32, 10));
      final envelope = await DekEnvelope().seal(
        dek: await key.extractBytes(),
        recipientPublicKey: identity.publicKey,
        recipientAccountId: accountId,
      );
      final plan = await api.initializeUpload(
        fileName: 'wrong-hash.bin',
        plaintextSizeBytes: content.length,
        encryptedSizeBytes: content.length,
        // The hash of other bytes.
        ciphertextSha256: base64UrlEncode(
          (await Sha256().hash(sample(10, 11))).bytes,
        ).replaceAll('=', ''),
        chunkCount: 1,
        recipientAccountId: accountId,
        encryptedDek: base64UrlEncode(envelope).replaceAll('=', ''),
      );
      await ObjectStoreClient().putPart(plan.parts.single.uploadUrl, content);
      await api.completeUpload(versionId: plan.versionId, parts: const []);
    },
    (e) => e is FilesApiException && e.code == 'CONFLICT',
  );

  await expectError(
    'a missing file gives a clear error',
    () => api.prepareDownload('00000000-0000-0000-0000-000000000000'),
    (e) => e is FilesApiException && e.statusCode == 404,
  );

  await expectError(
    'a file over the first version\'s size limit is refused before sending',
    () => service.upload(
      plaintext: Uint8List(FileTransferService.maxBytes + 1),
      fileName: 'too-big.bin',
      accountId: accountId,
      publicKey: identity.publicKey,
    ),
    (e) => e is FileTransferException,
  );

  identity.destroy();
  stranger.destroy();
  plain.close();
  authed.close();

  print(
    '\n${failures == 0 ? 'ALL CHECKS PASSED' : '$failures CHECK(S) FAILED'} '
    'in ${(stopwatch.elapsedMilliseconds / 1000).toStringAsFixed(1)}s',
  );
  exit(failures == 0 ? 0 : 1);
}
