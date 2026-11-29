import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:om_cryfio/features/auth/data/datasources/auth_api.dart';

void main() {
  test('startSrpLogin sends the client public value', () async {
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost'));

    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          expect(options.method, 'POST');
          expect(options.path, '/api/v1/auth/srp/start');
          expect(options.data, {
            'email': 'test@example.com',
            'clientPublicValue': 'test-public-value',
          });

          handler.resolve(
            Response<dynamic>(
              requestOptions: options,
              statusCode: 200,
              data: {
                'success': true,
                'data': {
                  'challengeId': 'test-challenge',
                  'passwordKdfSalt': 'test-salt',
                  'passwordKdfMemoryKiB': 65536,
                  'passwordKdfIterations': 3,
                  'passwordKdfParallelism': 4,
                  'passwordKdfOutputBytes': 32,
                  'serverPublicValue': 'test-server-value',
                },
              },
            ),
          );
        },
      ),
    );

    final api = AuthApi(dio);

    final challenge = await api.startSrpLogin(
      email: 'test@example.com',
      clientPublicValue: 'test-public-value',
    );

    expect(challenge.challengeId, 'test-challenge');
    expect(challenge.passwordKdfMemoryKiB, 65536);
    expect(challenge.serverPublicValue, 'test-server-value');

    dio.close();
  });

  test('finishSrpLogin returns the proof and tokens', () async {
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost'));

    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          expect(options.method, 'POST');
          expect(options.path, '/api/v1/auth/srp/finish');
          expect(options.data, {
            'challengeId': 'test-challenge',
            'clientProof': 'test-client-proof',
            'deviceName': 'Test device',
          });

          handler.resolve(
            Response<dynamic>(
              requestOptions: options,
              statusCode: 200,
              data: {
                'success': true,
                'data': {
                  'serverProof': 'test-server-proof',
                  'accessToken': 'test-access-token',
                  'refreshToken': 'test-refresh-token',
                },
              },
            ),
          );
        },
      ),
    );

    final api = AuthApi(dio);

    final result = await api.finishSrpLogin(
      challengeId: 'test-challenge',
      clientProof: 'test-client-proof',
      deviceName: 'Test device',
    );

    expect(result.serverProof, 'test-server-proof');
    expect(result.accessToken, 'test-access-token');
    expect(result.refreshToken, 'test-refresh-token');

    dio.close();
  });
  test('refreshTokens sends the token and returns rotated tokens', () async {
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost'));

    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          expect(options.method, 'POST');
          expect(options.path, '/api/v1/auth/refresh');
          expect(options.data, {'refreshToken': 'old-test-refresh-token'});

          handler.resolve(
            Response<dynamic>(
              requestOptions: options,
              statusCode: 200,
              data: {
                'success': true,
                'data': {
                  'accessToken': 'new-test-access-token',
                  'refreshToken': 'new-test-refresh-token',
                },
              },
            ),
          );
        },
      ),
    );

    final api = AuthApi(dio);

    final tokens = await api.refreshTokens(
      refreshToken: 'old-test-refresh-token',
    );

    expect(tokens.accessToken, 'new-test-access-token');
    expect(tokens.refreshToken, 'new-test-refresh-token');

    dio.close();
  });
  test('preserves the backend status code for a rejected refresh', () async {
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost:8080'));
    addTearDown(() => dio.close());

    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          handler.reject(
            DioException(
              requestOptions: options,
              type: DioExceptionType.badResponse,
              response: Response<dynamic>(
                requestOptions: options,
                statusCode: 401,
                data: {'message': 'Refresh token is invalid.'},
              ),
            ),
          );
        },
      ),
    );

    await expectLater(
      AuthApi(dio).refreshTokens(refreshToken: 'test-token'),
      throwsA(
        isA<AuthApiException>()
            .having((error) => error.statusCode, 'statusCode', 401)
            .having(
              (error) => error.message,
              'message',
              'Refresh token is invalid.',
            ),
      ),
    );
  });

  test('has no status code when the backend cannot be reached', () async {
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost:8080'));
    addTearDown(() => dio.close());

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

    await expectLater(
      AuthApi(dio).refreshTokens(refreshToken: 'test-token'),
      throwsA(
        isA<AuthApiException>().having(
          (error) => error.statusCode,
          'statusCode',
          isNull,
        ),
      ),
    );
  });
}
