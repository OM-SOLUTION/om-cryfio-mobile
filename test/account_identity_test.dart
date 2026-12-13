import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:om_cryfio/core/crypto/identity_crypto.dart';
import 'package:om_cryfio/core/crypto/password_derivation.dart';
import 'package:om_cryfio/core/network/api_response.dart';
import 'package:om_cryfio/features/auth/application/identity_service.dart';
import 'package:om_cryfio/features/auth/data/datasources/account_api.dart';
import 'package:om_cryfio/features/auth/data/services/identity_key_store.dart';

const _accountId = '7f1c2a9e-0000-4000-8000-000000000001';
const _password = 'correct horse battery staple';

/// Removes base64 padding everywhere, as the real server does.
Object? _unpadded(Object? value) => switch (value) {
  String s => s.replaceAll('=', ''),
  Map m => {for (final e in m.entries) e.key: _unpadded(e.value)},
  _ => value,
};

/// A Dio that answers GET paths from [routes], each a full response body.
Dio _fakeBackend(Map<String, Object> routes, {int status = 200}) {
  final dio = Dio(BaseOptions(baseUrl: 'http://localhost:8080'));
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        final body = routes[options.path];
        if (body == null || status != 200) {
          handler.reject(
            DioException(
              requestOptions: options,
              type: DioExceptionType.badResponse,
              response: Response<dynamic>(
                requestOptions: options,
                statusCode: body == null ? 404 : status,
                data: body,
              ),
            ),
          );
          return;
        }
        handler.resolve(
          Response<dynamic>(
            requestOptions: options,
            statusCode: 200,
            data: body,
          ),
        );
      },
    ),
  );
  return dio;
}

Map<String, Object> _profile() => {
  'success': true,
  'code': 'OK',
  'data': {
    'accountId': _accountId,
    'email': 'sara@example.com',
    'firstName': 'Sara',
    'lastName': 'Ali',
    'username': 'sara_ali',
    'quotaBytes': 5368709120,
  },
};

Map<String, Object> _material(EncryptedIdentityBackup backup) => {
  'success': true,
  'code': 'OK',
  'data': _unpadded({
    'schemaVersion': 1,
    'encryptionIdentity': {
      'algorithm': 'X25519',
      'publicKey': base64Url.encode(backup.publicKey),
    },
    'privateKeyBackup': backup.toJson(),
  })!,
};

void main() {
  late IdentityKeyPair original;
  late EncryptedIdentityBackup backup;
  late PasswordKeys loginKeys;

  // One Argon2id run for the backup and one for the "login", shared by all.
  setUpAll(() async {
    final crypto = IdentityCrypto();
    original = await crypto.generateIdentity();
    backup = (await crypto.prepareIdentityBackup(
      password: _password,
      accountId: _accountId,
      identity: original,
    )).backup;
    loginKeys = await PasswordDerivation().derive(
      password: _password,
      salt: backup.salt,
      memoryKiB: backup.memoryKiB,
      iterations: backup.iterations,
      parallelism: backup.parallelism,
    );
  });

  test('AccountApi reads the profile', () async {
    final dio = _fakeBackend({'/api/v1/account/profile': _profile()});
    addTearDown(dio.close);

    final profile = await AccountApi(dio).getProfile();

    expect(profile.accountId, _accountId);
    expect(profile.username, 'sara_ali');
    expect(profile.quotaBytes, 5368709120);
  });

  test('AccountApi reads unpadded encryption material', () async {
    final dio = _fakeBackend({
      '/api/v1/account/encryption-material': _material(backup),
    });
    addTearDown(dio.close);

    final material = await AccountApi(dio).getEncryptionMaterial();

    expect(material.publicKey, original.publicKey);
    expect(material.privateKeyBackup.salt, backup.salt);
  });

  test('AccountApi turns a 401 into an ApiException', () async {
    final dio = _fakeBackend({
      '/api/v1/account/profile': {
        'timestamp': 'now',
        'status': 401,
        'error': 'Unauthorized',
        'path': '/api/v1/account/profile',
      },
    }, status: 401);
    addTearDown(dio.close);

    await expectLater(
      AccountApi(dio).getProfile(),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'status', 401)),
    );
  });

  test('unlockAfterLogin decrypts, saves and restores the identity', () async {
    final dio = _fakeBackend({
      '/api/v1/account/profile': _profile(),
      '/api/v1/account/encryption-material': _material(backup),
    });
    addTearDown(dio.close);
    final store = MemoryIdentityKeyStore();
    final service = IdentityService(accountApi: AccountApi(dio), store: store);

    final unlocked = await service.unlockAfterLogin(loginKeys.backupKey);

    expect(unlocked.privateKey, original.privateKey);
    expect(service.identity, same(unlocked));
    expect(service.account?.email, 'sara@example.com');

    // A new start of the app finds the key in storage.
    final restarted = IdentityService(accountApi: AccountApi(dio), store: store);
    final restored = await restarted.restore();
    expect(restored?.privateKey, original.privateKey);

    await restarted.clear();
    expect(restarted.identity, isNull);
    expect(await store.readIdentity(_accountId), isNull);
  });

  test('a wrong backup key does not unlock or save anything', () async {
    final dio = _fakeBackend({
      '/api/v1/account/profile': _profile(),
      '/api/v1/account/encryption-material': _material(backup),
    });
    addTearDown(dio.close);
    final store = MemoryIdentityKeyStore();
    final service = IdentityService(accountApi: AccountApi(dio), store: store);

    await expectLater(
      service.unlockAfterLogin(loginKeys.srpInput),
      throwsA(isA<IdentityException>()),
    );
    expect(service.identity, isNull);
    expect(await store.readIdentity(_accountId), isNull);
  });
}
