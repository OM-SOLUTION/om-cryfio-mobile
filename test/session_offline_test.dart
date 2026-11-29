import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:om_cryfio/features/auth/application/login_flow.dart';
import 'package:om_cryfio/features/auth/application/session_service.dart';
import 'package:om_cryfio/features/auth/data/datasources/auth_api.dart';
import 'package:om_cryfio/features/auth/data/services/token_storage.dart';

final class _MemoryTokenStore implements RefreshTokenStore {
  String? refreshToken = 'original-refresh-token';
  bool pending = false;

  @override
  Future<String?> readRefreshToken() async => refreshToken;

  @override
  Future<void> saveRefreshToken(String token) async {
    refreshToken = token;
  }

  @override
  Future<void> deleteRefreshToken() async {
    refreshToken = null;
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

void main() {
  test(
    'offline restoration can be retried after a service restart',
        () async {
      final storage = _MemoryTokenStore();
      var online = false;
      var refreshRequests = 0;

      final dio = Dio(BaseOptions(baseUrl: 'http://localhost:8080'));

      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            refreshRequests++;

            expect(options.path, '/api/v1/auth/refresh');

            handler.resolve(
              Response<dynamic>(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'success': true,
                  'data': {
                    'accessToken': 'new-access-token',
                    'refreshToken': 'new-refresh-token',
                  },
                },
              ),
            );
          },
        ),
      );

      final api = AuthApi(dio);

      SessionService createSession() {
        return SessionService(
          LoginFlow(api),
          storage,
          api,
          isNetworkAvailable: () async => online,
        );
      }

      final firstSession = createSession();
      final restartedSession = createSession();

      addTearDown(() {
        firstSession.dispose();
        restartedSession.dispose();
        dio.close();
      });

      // The device is offline: no request should be sent.
      await expectLater(
        firstSession.restoreSession(),
        throwsA(isA<NetworkUnavailableException>()),
      );

      expect(
        firstSession.state.phase,
        SessionPhase.temporarilyUnavailable,
      );
      expect(storage.refreshToken, 'original-refresh-token');
      expect(storage.pending, isFalse);
      expect(refreshRequests, 0);

      // Simulate a new service after the connection returns.
      online = true;

      final restored = await restartedSession.restoreSession();

      expect(restored, isTrue);
      expect(
        restartedSession.state.phase,
        SessionPhase.authenticated,
      );
      expect(restartedSession.accessToken, 'new-access-token');
      expect(storage.refreshToken, 'new-refresh-token');
      expect(storage.pending, isFalse);
      expect(refreshRequests, 1);
    },
  );
}