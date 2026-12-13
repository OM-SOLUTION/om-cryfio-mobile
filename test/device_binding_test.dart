import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:om_cryfio/core/crypto/device_key.dart';
import 'package:om_cryfio/core/crypto/device_proofs.dart';
import 'package:om_cryfio/features/auth/application/login_flow.dart';
import 'package:om_cryfio/features/auth/application/session_service.dart';
import 'package:om_cryfio/features/auth/data/datasources/auth_api.dart';
import 'package:om_cryfio/features/auth/data/services/device_key_store.dart';
import 'package:om_cryfio/features/auth/data/services/token_storage.dart';

const _refreshUrl = 'http://localhost:8080/api/v1/auth/refresh';

final class _MemoryTokenStore implements RefreshTokenStore {
  String? token;
  bool pending = false;

  @override
  Future<void> saveRefreshToken(String refreshToken) async {
    token = refreshToken;
  }

  @override
  Future<String?> readRefreshToken() async => token;

  @override
  Future<void> deleteRefreshToken() async {
    token = null;
  }

  @override
  Future<bool> isRefreshPending() async => pending;

  @override
  Future<void> markRefreshPending() async {
    pending = true;
  }

  @override
  Future<void> clearRefreshPending() async {
    pending = false;
  }
}

Map<String, dynamic> _claims(String jws) {
  final payload = jws.split('.')[1];
  return jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(payload))))
  as Map<String, dynamic>;
}

/// A Dio whose every request is answered by [reply]; [sent] collects bodies.
Dio _fakeBackend(
    List<Map<String, dynamic>> sent,
    Map<String, dynamic> Function(RequestOptions options) reply,
    ) {
  final dio = Dio(BaseOptions(baseUrl: 'http://localhost:8080'));
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        sent.add(Map<String, dynamic>.from(options.data as Map));
        handler.resolve(
          Response<dynamic>(
            requestOptions: options,
            statusCode: 200,
            data: reply(options),
          ),
        );
      },
    ),
  );
  return dio;
}

Map<String, dynamic> _refreshed(RequestOptions _) => {
  'success': true,
  'data': {'accessToken': 'new-access', 'refreshToken': 'new-refresh'},
};

void main() {
  test('finishSrpLogin sends the device key and login proof', () async {
    final sent = <Map<String, dynamic>>[];
    final dio = _fakeBackend(
      sent,
          (_) => {
        'success': true,
        'data': {
          'serverProof': 'm2',
          'accessToken': 'access',
          'refreshToken': 'refresh',
        },
      },
    );
    addTearDown(dio.close);

    await AuthApi(dio).finishSrpLogin(
      challengeId: 'challenge',
      clientProof: 'm1',
      deviceName: 'Test device',
      devicePublicJwk: '{"kty":"EC"}',
      deviceLoginProof: 'a.b.c',
    );

    expect(sent.single['devicePublicJwk'], '{"kty":"EC"}');
    expect(sent.single['deviceLoginProof'], 'a.b.c');
  });

  test('refresh sends a proof signed by the saved device key', () async {
    final key = DeviceKey.generate();
    final storage = _MemoryTokenStore()..token = 'old-refresh';
    final sent = <Map<String, dynamic>>[];
    final dio = _fakeBackend(sent, _refreshed);
    addTearDown(dio.close);
    final api = AuthApi(dio);
    final session = SessionService(
      LoginFlow(api),
      storage,
      api,
      deviceBinding: DeviceBinding(
        store: MemoryDeviceKeyStore(key),
        refreshUrl: _refreshUrl,
      ),
    );
    addTearDown(session.dispose);

    expect(await session.restoreSession(), isTrue);

    final body = sent.single;
    expect(body['refreshToken'], 'old-refresh');
    final proof = body['deviceRefreshProof'] as String;
    final claims = _claims(proof);
    expect(claims['htm'], 'POST');
    expect(claims['htu'], _refreshUrl);
    expect(claims['refresh_token_hash'], DeviceProofs.proofHash('old-refresh'));
    final parts = proof.split('.');
    expect(
      key.verify(
        ascii.encode('${parts[0]}.${parts[1]}'),
        base64Url.decode(base64Url.normalize(parts[2])),
      ),
      isTrue,
    );
    expect(storage.token, 'new-refresh');
  });

  test('a session without a device key must log in again', () async {
    final storage = _MemoryTokenStore()..token = 'old-refresh';
    final sent = <Map<String, dynamic>>[];
    final dio = _fakeBackend(sent, _refreshed);
    addTearDown(dio.close);
    final api = AuthApi(dio);
    final session = SessionService(
      LoginFlow(api),
      storage,
      api,
      deviceBinding: DeviceBinding(
        store: MemoryDeviceKeyStore(),
        refreshUrl: _refreshUrl,
      ),
    );
    addTearDown(session.dispose);

    await expectLater(
      session.restoreSession(),
      throwsA(isA<RefreshRejectedException>()),
    );
    expect(sent, isEmpty);
    expect(session.state.phase, SessionPhase.reauthenticationRequired);
  });

  test('logout deletes the device key', () async {
    final keys = MemoryDeviceKeyStore(DeviceKey.generate());
    final storage = _MemoryTokenStore()..token = 'old-refresh';
    final dio = _fakeBackend(<Map<String, dynamic>>[], _refreshed);
    addTearDown(dio.close);
    final api = AuthApi(dio);
    final session = SessionService(
      LoginFlow(api),
      storage,
      api,
      deviceBinding: DeviceBinding(store: keys, refreshUrl: _refreshUrl),
    );
    addTearDown(session.dispose);
    await session.restoreSession();

    await session.logout(revokeRemote: () async {});

    expect(await keys.readDeviceKey(), isNull);
    expect(storage.token, isNull);
  });
}