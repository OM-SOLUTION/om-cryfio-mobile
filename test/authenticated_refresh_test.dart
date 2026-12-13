import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:om_cryfio/core/network/authenticated_api_client.dart';
import 'package:om_cryfio/features/auth/application/login_flow.dart';
import 'package:om_cryfio/features/auth/application/session_service.dart';
import 'package:om_cryfio/features/auth/data/datasources/auth_api.dart';
import 'package:om_cryfio/features/auth/data/services/token_storage.dart';

final class FakeRefreshTokenStore implements RefreshTokenStore {
  String? refreshToken = 'initial-refresh-token';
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

final class RecordedRequest {
  const RecordedRequest({
    required this.method,
    required this.path,
    required this.authorization,
  });

  final String method;
  final String path;
  final String? authorization;
}

/// Simulates the protected backend without making a network request.
final class FakeProtectedAdapter implements HttpClientAdapter {
  FakeProtectedAdapter(this.respond);

  final Future<ResponseBody> Function(RecordedRequest request) respond;
  final requests = <RecordedRequest>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final request = RecordedRequest(
      method: options.method,
      path: options.path,
      authorization: options.headers['Authorization'] as String?,
    );

    requests.add(request);

    return respond(request);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody fakeResponse(int statusCode) {
  return ResponseBody.fromString(
    '{"message": "simulated response"}',
    statusCode,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

/// Creates a session service with simulated refresh responses.
final class SessionFixture {
  SessionFixture(this.adapter) {
    authDio = Dio(BaseOptions(baseUrl: 'http://localhost:8080'));

    authDio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          refreshCount++;

          if (failRefresh) {
            handler.reject(
              DioException(
                requestOptions: options,
                type: DioExceptionType.connectionError,
                error: 'Simulated connection failure',
              ),
            );
            return;
          }

          handler.resolve(
            Response<dynamic>(
              requestOptions: options,
              statusCode: 200,
              data: {
                'success': true,
                'data': {
                  'accessToken': 'access-$refreshCount',
                  'refreshToken': 'refresh-$refreshCount',
                },
              },
            ),
          );
        },
      ),
    );

    final api = AuthApi(authDio);
    session = SessionService(LoginFlow(api), storage, api);

    protectedDio = createAuthenticatedApiClient(
      baseUrl: 'http://localhost:8080',
      getAccessToken: () => session.accessToken,
      session: session,
    );

    protectedDio.httpClientAdapter = adapter;
  }

  final FakeProtectedAdapter adapter;
  final storage = FakeRefreshTokenStore();

  late final Dio authDio;
  late final Dio protectedDio;
  late final SessionService session;

  int refreshCount = 0;
  bool failRefresh = false;

  /// Creates an initial session with access-1 and refresh-1.
  Future<void> startSession() => session.refreshSession();

  void close() {
    protectedDio.close(force: true);
    authDio.close(force: true);
  }
}

void main() {
  test('refreshes after 401 and retries with the new token', () async {
    final adapter = FakeProtectedAdapter((request) async {
      if (request.authorization == 'Bearer access-1') {
        return fakeResponse(401);
      }

      if (request.authorization == 'Bearer access-2') {
        return fakeResponse(200);
      }

      return fakeResponse(500);
    });

    final fixture = SessionFixture(adapter);
    addTearDown(fixture.close);

    await fixture.startSession();

    final response = await fixture.protectedDio.get<dynamic>(
      '/api/v1/resources',
    );

    expect(response.statusCode, 200);
    expect(adapter.requests.map((request) => request.authorization).toList(), [
      'Bearer access-1',
      'Bearer access-2',
    ]);

    // One refresh started the session; one followed the 401.
    expect(fixture.refreshCount, 2);
    expect(fixture.storage.refreshToken, 'refresh-2');
    expect(fixture.storage.pending, isFalse);
  });

  test('stops after one retry when the backend still returns 401', () async {
    final adapter = FakeProtectedAdapter((request) async => fakeResponse(401));

    final fixture = SessionFixture(adapter);
    addTearDown(fixture.close);

    await fixture.startSession();

    await expectLater(
      fixture.protectedDio.get<dynamic>('/api/v1/resources'),
      throwsA(
        isA<DioException>().having(
          (error) => error.response?.statusCode,
          'statusCode',
          401,
        ),
      ),
    );

    expect(adapter.requests, hasLength(2));
    expect(adapter.requests.map((request) => request.authorization).toList(), [
      'Bearer access-1',
      'Bearer access-2',
    ]);
    expect(fixture.refreshCount, 2);
  });

  test('refreshes after 401 and retries a POST once', () async {
    final adapter = FakeProtectedAdapter((request) async {
      if (request.authorization == 'Bearer access-2') {
        return fakeResponse(201);
      }
      return fakeResponse(401);
    });

    final fixture = SessionFixture(adapter);
    addTearDown(fixture.close);

    await fixture.startSession();

    final response = await fixture.protectedDio.post<dynamic>(
      '/api/v1/folders',
      data: {'name': 'Documents'},
    );

    expect(response.statusCode, 201);
    expect(adapter.requests.map((r) => '${r.method} ${r.authorization}'), [
      'POST Bearer access-1',
      'POST Bearer access-2',
    ]);
    expect(fixture.refreshCount, 2);
  });

  test('does not retry a request whose body is a stream', () async {
    final adapter = FakeProtectedAdapter((request) async => fakeResponse(401));

    final fixture = SessionFixture(adapter);
    addTearDown(fixture.close);

    await fixture.startSession();

    await expectLater(
      fixture.protectedDio.post<dynamic>(
        '/api/v1/folders',
        data: Stream<List<int>>.value([1, 2, 3]),
        options: Options(headers: {Headers.contentLengthHeader: 3}),
      ),
      throwsA(
        isA<DioException>().having(
              (error) => error.response?.statusCode,
          'statusCode',
          401,
        ),
      ),
    );

    expect(adapter.requests, hasLength(1));
    expect(fixture.refreshCount, 1);
  });

  test('concurrent 401 responses trigger one refresh', () async {
    final bothOldRequestsArrived = Completer<void>();
    var oldRequestCount = 0;

    final adapter = FakeProtectedAdapter((request) async {
      if (request.authorization == 'Bearer access-1') {
        oldRequestCount++;

        if (oldRequestCount == 2) {
          bothOldRequestsArrived.complete();
        }

        await bothOldRequestsArrived.future.timeout(
          const Duration(seconds: 10),
        );

        return fakeResponse(401);
      }

      if (request.authorization == 'Bearer access-2') {
        return fakeResponse(200);
      }

      return fakeResponse(500);
    });

    final fixture = SessionFixture(adapter);
    addTearDown(fixture.close);

    await fixture.startSession();

    final responses = await Future.wait([
      fixture.protectedDio.get<dynamic>('/api/v1/resources'),
      fixture.protectedDio.get<dynamic>('/api/v1/account/sessions'),
    ]).timeout(const Duration(seconds: 15));

    expect(responses[0].statusCode, 200);
    expect(responses[1].statusCode, 200);

    // One initial refresh and one refresh for both rejected requests.
    expect(fixture.refreshCount, 2);

    expect(
      adapter.requests
          .where((request) => request.authorization == 'Bearer access-1')
          .length,
      2,
    );

    expect(
      adapter.requests
          .where((request) => request.authorization == 'Bearer access-2')
          .length,
      2,
    );
  });

  test('does not retry an old request after logout', () async {
    final requestStarted = Completer<void>();
    final releaseResponse = Completer<void>();

    addTearDown(() {
      if (!releaseResponse.isCompleted) {
        releaseResponse.complete();
      }
    });

    final adapter = FakeProtectedAdapter((request) async {
      if (!requestStarted.isCompleted) {
        requestStarted.complete();
      }

      await releaseResponse.future;
      return fakeResponse(401);
    });

    final fixture = SessionFixture(adapter);
    addTearDown(fixture.close);

    await fixture.startSession();

    // Attach the expectation before releasing the delayed response.
    final requestResult = expectLater(
      fixture.protectedDio.get<dynamic>('/api/v1/resources'),
      throwsA(
        isA<DioException>().having(
          (error) => error.error,
          'underlying error',
          isA<SessionChangedException>(),
        ),
      ),
    );

    await requestStarted.future.timeout(const Duration(seconds: 10));

    final logout = await fixture.session.logout(revokeRemote: () async {});

    releaseResponse.complete();
    await requestResult;

    expect(logout.localTokenDeleted, isTrue);
    expect(fixture.session.accessToken, isNull);
    expect(fixture.storage.refreshToken, isNull);

    // The delayed request was not retried and no refresh was attempted.
    expect(adapter.requests, hasLength(1));
    expect(fixture.refreshCount, 1);
  });

  test('does not retry the protected request when refresh fails', () async {
    final adapter = FakeProtectedAdapter((request) async => fakeResponse(401));

    final fixture = SessionFixture(adapter);
    addTearDown(fixture.close);

    await fixture.startSession();
    fixture.failRefresh = true;

    await expectLater(
      fixture.protectedDio.get<dynamic>('/api/v1/resources'),
      throwsA(
        isA<DioException>().having(
          (error) => error.error,
          'underlying error',
          isA<AuthApiException>(),
        ),
      ),
    );

    expect(adapter.requests, hasLength(1));
    expect(fixture.refreshCount, 2);
    expect(fixture.session.accessToken, isNull);

    // The failed rotation remains marked as uncertain.
    expect(fixture.storage.pending, isTrue);
    expect(fixture.storage.refreshToken, 'refresh-1');
  });

  test('does not refresh for a 403 response', () async {
    final adapter = FakeProtectedAdapter((request) async => fakeResponse(403));

    final fixture = SessionFixture(adapter);
    addTearDown(fixture.close);

    await fixture.startSession();

    await expectLater(
      fixture.protectedDio.get<dynamic>('/api/v1/resources'),
      throwsA(
        isA<DioException>().having(
          (error) => error.response?.statusCode,
          'statusCode',
          403,
        ),
      ),
    );

    expect(adapter.requests, hasLength(1));
    expect(fixture.refreshCount, 1);
  });

  test('does not send a request without an access token', () async {
    final adapter = FakeProtectedAdapter((request) async => fakeResponse(200));

    final fixture = SessionFixture(adapter);
    addTearDown(fixture.close);

    // Do not start a session.
    await expectLater(
      fixture.protectedDio.get<dynamic>('/api/v1/resources'),
      throwsA(isA<DioException>()),
    );

    expect(adapter.requests, isEmpty);
    expect(fixture.refreshCount, 0);
  });

  test('does not send the token to another origin', () async {
    final adapter = FakeProtectedAdapter((request) async => fakeResponse(200));

    final fixture = SessionFixture(adapter);
    addTearDown(fixture.close);

    await fixture.startSession();

    await expectLater(
      fixture.protectedDio.get<dynamic>('https://other.example/api'),
      throwsA(isA<DioException>()),
    );

    expect(adapter.requests, isEmpty);
    expect(fixture.refreshCount, 1);
  });
}
