import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:om_cryfio/features/auth/application/login_flow.dart';
import 'package:om_cryfio/features/auth/application/session_service.dart';
import 'package:om_cryfio/features/auth/data/datasources/auth_api.dart';
import 'package:om_cryfio/features/auth/data/services/token_storage.dart';

final class FakeTokenStorage implements RefreshTokenStore {
  FakeTokenStorage(this.refreshToken);

  String? refreshToken;
  bool failWrites = false;
  bool failDeletes = false;
  bool refreshPending = false;

  @override
  Future<String?> readRefreshToken() async => refreshToken;

  @override
  Future<void> saveRefreshToken(String refreshToken) async {
    if (failWrites) {
      throw StateError('Secure storage failed.');
    }

    this.refreshToken = refreshToken;
  }

  @override
  Future<void> deleteRefreshToken() async {
    if (failDeletes) {
      throw StateError('Secure storage deletion failed.');
    }

    refreshToken = null;
  }

  @override
  Future<bool> isRefreshPending() async => refreshPending;

  @override
  Future<void> markRefreshPending() async {
    refreshPending = true;
  }

  @override
  Future<void> clearRefreshPending() async {
    refreshPending = false;
  }
}

/// Creates a session with an access token using a simulated refresh response.
Future<SessionService> createSessionWithAccess(
  Dio dio,
  FakeTokenStorage storage,
) async {
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        handler.resolve(
          Response<dynamic>(
            requestOptions: options,
            statusCode: 200,
            data: {
              'success': true,
              'data': {
                'accessToken': 'test-access-token',
                'refreshToken': 'rotated-refresh-token',
              },
            },
          ),
        );
      },
    ),
  );

  final api = AuthApi(dio);
  final session = SessionService(LoginFlow(api), storage, api);

  await session.refreshSession();

  return session;
}

void main() {
  test(
    'concurrent refreshes share one request and store rotated token',
    () async {
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost'));
      addTearDown(() => dio.close());

      final storage = FakeTokenStorage('old-refresh-token');

      var requestCount = 0;
      final requestStarted = Completer<void>();
      final releaseResponse = Completer<void>();

      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) async {
            expect(options.path, '/api/v1/auth/refresh');
            expect(options.data, {'refreshToken': 'old-refresh-token'});

            requestCount++;
            requestStarted.complete();

            await releaseResponse.future;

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
      final session = SessionService(LoginFlow(api), storage, api);

      final first = session.refreshSession();

      await requestStarted.future;

      final second = session.refreshSession();
      releaseResponse.complete();

      await Future.wait([first, second]);

      expect(requestCount, 1);
      expect(session.accessToken, 'new-access-token');
      expect(storage.refreshToken, 'new-refresh-token');
    },
  );

  test('clears access token if rotated token storage fails', () async {
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost'));
    addTearDown(() => dio.close());

    final storage = FakeTokenStorage('initial-refresh-token');
    var requestCount = 0;

    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          expect(options.path, '/api/v1/auth/refresh');

          requestCount++;

          handler.resolve(
            Response<dynamic>(
              requestOptions: options,
              statusCode: 200,
              data: {
                'success': true,
                'data': {
                  'accessToken': 'access-$requestCount',
                  'refreshToken': 'refresh-$requestCount',
                },
              },
            ),
          );
        },
      ),
    );

    final api = AuthApi(dio);
    final session = SessionService(LoginFlow(api), storage, api);

    await session.refreshSession();

    expect(session.accessToken, 'access-1');
    expect(storage.refreshToken, 'refresh-1');

    storage.failWrites = true;

    await expectLater(session.refreshSession(), throwsStateError);

    expect(requestCount, 2);
    expect(session.accessToken, isNull);
    expect(storage.refreshToken, 'refresh-1');
  });

  test('logout waits for an ongoing refresh before clearing tokens', () async {
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost'));
    addTearDown(() => dio.close());

    final storage = FakeTokenStorage('old-refresh-token');

    final requestStarted = Completer<void>();
    final releaseResponse = Completer<void>();

    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          expect(options.path, '/api/v1/auth/refresh');

          requestStarted.complete();
          await releaseResponse.future;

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
    final session = SessionService(LoginFlow(api), storage, api);

    final refresh = session.refreshSession();
    await requestStarted.future;

    String? tokenUsedForRevocation;

    final logout = session.logout(
      revokeRemote: () async {
        tokenUsedForRevocation = session.accessToken;
      },
    );

    releaseResponse.complete();

    await refresh;
    final result = await logout;

    expect(tokenUsedForRevocation, 'new-access-token');
    expect(result.remoteRevoked, isTrue);
    expect(result.localTokenDeleted, isTrue);
    expect(session.accessToken, isNull);
    expect(storage.refreshToken, isNull);
  });

  test('clears local tokens when backend logout fails', () async {
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost'));
    addTearDown(() => dio.close());

    final storage = FakeTokenStorage('old-refresh-token');
    final session = await createSessionWithAccess(dio, storage);

    final result = await session.logout(
      revokeRemote: () async {
        throw StateError('Backend unavailable');
      },
    );

    expect(result.remoteRevoked, isFalse);
    expect(result.localTokenDeleted, isTrue);
    expect(session.accessToken, isNull);
    expect(storage.refreshToken, isNull);
  });

  test('reports when local token deletion fails', () async {
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost'));
    addTearDown(() => dio.close());

    final storage = FakeTokenStorage('old-refresh-token');
    final session = await createSessionWithAccess(dio, storage);

    storage.failDeletes = true;

    final result = await session.logout(revokeRemote: () async {});

    expect(result.remoteRevoked, isTrue);
    expect(result.localTokenDeleted, isFalse);
    expect(session.accessToken, isNull);
    expect(storage.refreshToken, 'rotated-refresh-token');
  });
  test('restoreSession returns false when no token is stored', () async {
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost'));
    addTearDown(() => dio.close());

    final storage = FakeTokenStorage(null);
    final api = AuthApi(dio);
    final session = SessionService(LoginFlow(api), storage, api);

    final restored = await session.restoreSession();

    expect(restored, isFalse);
    expect(session.accessToken, isNull);
  });

  test('restoreSession refreshes a stored token', () async {
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost'));
    addTearDown(() => dio.close());

    final storage = FakeTokenStorage('stored-refresh-token');

    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          expect(options.path, '/api/v1/auth/refresh');
          expect(options.data, {'refreshToken': 'stored-refresh-token'});

          handler.resolve(
            Response<dynamic>(
              requestOptions: options,
              statusCode: 200,
              data: {
                'success': true,
                'data': {
                  'accessToken': 'restored-access-token',
                  'refreshToken': 'rotated-refresh-token',
                },
              },
            ),
          );
        },
      ),
    );

    final api = AuthApi(dio);
    final session = SessionService(LoginFlow(api), storage, api);

    final restored = await session.restoreSession();

    expect(restored, isTrue);
    expect(session.accessToken, 'restored-access-token');
    expect(storage.refreshToken, 'rotated-refresh-token');
  });

  test('restoreSession reports a refresh failure', () async {
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost'));
    addTearDown(() => dio.close());

    final storage = FakeTokenStorage('stored-refresh-token');

    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          handler.reject(
            DioException(
              requestOptions: options,
              type: DioExceptionType.connectionError,
              error: 'Simulated connection failure',
            ),
          );
        },
      ),
    );

    final api = AuthApi(dio);
    final session = SessionService(LoginFlow(api), storage, api);

    await expectLater(
      session.restoreSession(),
      throwsA(isA<AuthApiException>()),
    );

    expect(session.accessToken, isNull);

    // A network failure should not automatically delete the stored token.
    expect(storage.refreshToken, 'stored-refresh-token');
  });
  test(
    'a rejected refresh clears the access token and requires login',
    () async {
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost'));
      addTearDown(() => dio.close());

      final storage = FakeTokenStorage('initial-refresh-token');
      var requestCount = 0;

      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            expect(options.path, '/api/v1/auth/refresh');
            requestCount++;

            if (requestCount == 1) {
              // First refresh succeeds and creates an active session.
              handler.resolve(
                Response<dynamic>(
                  requestOptions: options,
                  statusCode: 200,
                  data: {
                    'success': true,
                    'data': {
                      'accessToken': 'test-access-token',
                      'refreshToken': 'rotated-refresh-token',
                    },
                  },
                ),
              );
              return;
            }

            // Second refresh is rejected by the backend.
            handler.reject(
              DioException(
                requestOptions: options,
                type: DioExceptionType.badResponse,
                response: Response<dynamic>(
                  requestOptions: options,
                  statusCode: 401,
                  data: {'message': 'Refresh token rejected.'},
                ),
              ),
            );
          },
        ),
      );

      final api = AuthApi(dio);
      final session = SessionService(LoginFlow(api), storage, api);

      await session.refreshSession();

      expect(session.accessToken, 'test-access-token');
      expect(storage.refreshToken, 'rotated-refresh-token');

      await expectLater(
        session.refreshSession(),
        throwsA(isA<RefreshRejectedException>()),
      );

      expect(requestCount, 2);
      expect(session.accessToken, isNull);

      // The current policy reports rejection but doesn't delete this token.
      expect(storage.refreshToken, 'rotated-refresh-token');
    },
  );
  test('two rejected requests share the refreshed token', () async {
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost'));
    addTearDown(() => dio.close());

    final storage = FakeTokenStorage('initial-refresh-token');

    var requestCount = 0;
    final secondRequestStarted = Completer<void>();
    final releaseSecondResponse = Completer<void>();

    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          expect(options.path, '/api/v1/auth/refresh');
          requestCount++;

          if (requestCount == 2) {
            secondRequestStarted.complete();
            await releaseSecondResponse.future;
          }

          handler.resolve(
            Response<dynamic>(
              requestOptions: options,
              statusCode: 200,
              data: {
                'success': true,
                'data': {
                  'accessToken': 'access-$requestCount',
                  'refreshToken': 'refresh-$requestCount',
                },
              },
            ),
          );
        },
      ),
    );

    final api = AuthApi(dio);
    final session = SessionService(LoginFlow(api), storage, api);

    // Establish a session first.
    await session.refreshSession();
    final rejectedSnapshot = session.captureSession()!;

    final first = session.refreshAfterUnauthorized(rejectedSnapshot);
    await secondRequestStarted.future;

    final second = session.refreshAfterUnauthorized(rejectedSnapshot);
    releaseSecondResponse.complete();

    final results = await Future.wait([first, second]);

    // One request established the session; one refreshed the rejected token.
    expect(requestCount, 2);
    expect(results[0].accessToken, 'access-2');
    expect(results[1].accessToken, 'access-2');
    expect(results[0].tokenVersion, results[1].tokenVersion);
    expect(storage.refreshToken, 'refresh-2');
  });
  test('rejects an old snapshot after logout', () async {
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost'));
    addTearDown(() => dio.close());

    final storage = FakeTokenStorage('old-refresh-token');
    final session = await createSessionWithAccess(dio, storage);

    final oldSnapshot = session.captureSession()!;

    await session.logout(revokeRemote: () async {});

    expect(session.isCurrentSession(oldSnapshot), isFalse);

    await expectLater(
      session.refreshAfterUnauthorized(oldSnapshot),
      throwsA(isA<SessionChangedException>()),
    );

    expect(session.accessToken, isNull);
    expect(storage.refreshToken, isNull);
  });
  test('a new service blocks an interrupted refresh', () async {
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost'));
    addTearDown(() => dio.close());

    final storage = FakeTokenStorage('old-refresh-token');
    var requestCount = 0;

    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          requestCount++;

          handler.reject(
            DioException(
              requestOptions: options,
              type: DioExceptionType.connectionError,
              error: 'Simulated lost response',
            ),
          );
        },
      ),
    );

    final api = AuthApi(dio);
    final firstSession = SessionService(LoginFlow(api), storage, api);

    await expectLater(
      firstSession.refreshSession(),
      throwsA(isA<AuthApiException>()),
    );

    expect(storage.refreshPending, isTrue);
    expect(requestCount, 1);

    // Simulate a restart using the same stored values.
    final restartedSession = SessionService(LoginFlow(api), storage, api);

    await expectLater(
      restartedSession.restoreSession(),
      throwsA(isA<RefreshBlockedException>()),
    );

    expect(requestCount, 1);
    expect(restartedSession.accessToken, isNull);
  });
}
