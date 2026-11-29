import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:om_cryfio/features/auth/data/datasources/sessions_api.dart';

void main() {
  test('lists active sessions', () async {
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost:8080'));

    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          expect(options.method, 'GET');
          expect(options.path, '/api/v1/account/sessions');

          handler.resolve(
            Response<dynamic>(
              requestOptions: options,
              statusCode: 200,
              data: {
                'success': true,
                'data': [
                  {
                    'sessionId': 'current-session-id',
                    'deviceName': 'My phone',
                    'createdAt': '2026-11-29T10:00:00Z',
                    'lastActivityAt': '2026-11-29T11:00:00Z',
                    'expiresAt': '2026-12-29T10:00:00Z',
                    'isCurrent': true,
                  },
                  {
                    'sessionId': 'other-session-id',
                    'deviceName': 'Other device',
                    'isCurrent': false,
                  },
                ],
              },
            ),
          );
        },
      ),
    );

    final sessions = await SessionsApi(dio).listSessions();

    expect(sessions, hasLength(2));

    expect(sessions[0].sessionId, 'current-session-id');
    expect(sessions[0].deviceName, 'My phone');
    expect(sessions[0].isCurrent, isTrue);
    expect(sessions[0].lastActivityAt, '2026-11-29T11:00:00Z');

    expect(sessions[1].sessionId, 'other-session-id');
    expect(sessions[1].isCurrent, isFalse);
    expect(sessions[1].createdAt, isNull);

    dio.close();
  });

  test('returns an error when session listing is rejected', () async {
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost:8080'));

    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          handler.resolve(
            Response<dynamic>(
              requestOptions: options,
              statusCode: 200,
              data: {'success': false, 'message': 'Could not list sessions.'},
            ),
          );
        },
      ),
    );

    await expectLater(
      SessionsApi(dio).listSessions(),
      throwsA(
        isA<SessionsApiException>().having(
          (error) => error.message,
          'message',
          'Could not list sessions.',
        ),
      ),
    );

    dio.close();
  });
  test('sends a request to revoke a session', () async {
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost:8080'));

    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          expect(options.method, 'DELETE');
          expect(options.path, '/api/v1/account/sessions/other-session-id');

          handler.resolve(
            Response<dynamic>(
              requestOptions: options,
              statusCode: 200,
              data: {'success': true, 'data': null},
            ),
          );
        },
      ),
    );

    await SessionsApi(dio).revokeSession('other-session-id');

    dio.close();
  });

  test('returns an error when session revocation is rejected', () async {
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost:8080'));

    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          handler.resolve(
            Response<dynamic>(
              requestOptions: options,
              statusCode: 200,
              data: {'success': false, 'message': 'Could not revoke session.'},
            ),
          );
        },
      ),
    );

    await expectLater(
      SessionsApi(dio).revokeSession('other-session-id'),
      throwsA(
        isA<SessionsApiException>().having(
          (error) => error.message,
          'message',
          'Could not revoke session.',
        ),
      ),
    );

    dio.close();
  });
  test('requests logout of the current session', () async {
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost:8080'));

    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          expect(options.method, 'DELETE');
          expect(options.path, '/api/v1/account/sessions/current');

          handler.resolve(
            Response<dynamic>(
              requestOptions: options,
              statusCode: 200,
              data: {'success': true, 'data': null},
            ),
          );
        },
      ),
    );

    await SessionsApi(dio).logoutCurrentSession();

    dio.close();
  });

  test('returns an error if backend logout is rejected', () async {
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost:8080'));

    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          handler.resolve(
            Response<dynamic>(
              requestOptions: options,
              statusCode: 200,
              data: {'success': false, 'message': 'Could not log out.'},
            ),
          );
        },
      ),
    );

    await expectLater(
      SessionsApi(dio).logoutCurrentSession(),
      throwsA(
        isA<SessionsApiException>().having(
          (error) => error.message,
          'message',
          'Could not log out.',
        ),
      ),
    );

    dio.close();
  });
}
