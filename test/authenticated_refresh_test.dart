import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:om_cryfio/core/network/authenticated_api_client.dart';
import 'package:om_cryfio/features/auth/application/access_token.dart';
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

/// A JWT-shaped access token issued at [issuedAt] (`iat`) that lasts
/// [lifetime] (`exp`), as the backend makes them. Only the payload matters to
/// the app: it never checks the signature.
String makeAccessToken(
  DateTime issuedAt, {
  Duration lifetime = const Duration(minutes: 15),
  String id = 'a',
}) {
  String part(Map<String, dynamic> json) =>
      base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');
  int seconds(DateTime time) => time.millisecondsSinceEpoch ~/ 1000;
  final claims = {
    'sub': id,
    'iat': seconds(issuedAt),
    'exp': seconds(issuedAt.add(lifetime)),
  };
  return '${part({'alg': 'HS256'})}.${part(claims)}.sig';
}

/// Creates a session service with simulated refresh responses.
final class SessionFixture {
  /// The refresh number `n` (1 for the one that starts the session) hands out
  /// the access token [accessToken] gives, `access-n` by default.
  SessionFixture(
    this.adapter, {
    String Function(int n)? accessToken,
    DateTime Function()? clock,
  }) : _accessToken = accessToken ?? ((n) => 'access-$n') {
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
                  'accessToken': _accessToken(refreshCount),
                  'refreshToken': 'refresh-$refreshCount',
                },
              },
            ),
          );
        },
      ),
    );

    final api = AuthApi(authDio);
    session = SessionService(LoginFlow(api), storage, api, clock: clock);

    protectedDio = createAuthenticatedApiClient(
      baseUrl: 'http://localhost:8080',
      getAccessToken: () => session.accessToken,
      session: session,
      clock: clock,
    );

    protectedDio.httpClientAdapter = adapter;
  }

  final FakeProtectedAdapter adapter;
  final String Function(int n) _accessToken;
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

  for (final status in [401, 403]) {
    test('does not resend a POST after $status, but refreshes for the next '
        'one', () async {
      final adapter = FakeProtectedAdapter(
        (request) async => request.authorization == 'Bearer access-1'
            ? fakeResponse(status)
            : fakeResponse(200),
      );

      final fixture = SessionFixture(adapter);
      addTearDown(fixture.close);

      await fixture.startSession();

      Future<Response<dynamic>> createFolder() => fixture.protectedDio
          .post<dynamic>('/api/v1/folders', data: {'name': 'Documents'});

      await expectLater(
        createFolder(),
        throwsA(
          isA<DioException>().having(
            (error) => error.response?.statusCode,
            'statusCode',
            status,
          ),
        ),
      );

      // The POST was sent once and not replayed, but the token was renewed.
      expect(adapter.requests, hasLength(1));
      expect(adapter.requests.single.method, 'POST');
      expect(fixture.refreshCount, 2);

      // So trying again works.
      expect((await createFolder()).statusCode, 200);
      expect(adapter.requests.last.authorization, 'Bearer access-2');
      expect(fixture.refreshCount, 2);
    });
  }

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

  // The backend answers 403, not 401, to a missing or expired token.
  test('refreshes after 403 and retries with the new token', () async {
    final adapter = FakeProtectedAdapter(
      (request) async => request.authorization == 'Bearer access-1'
          ? fakeResponse(403)
          : fakeResponse(200),
    );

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
    expect(fixture.refreshCount, 2);
  });

  test('stops after one retry when the backend still returns 403', () async {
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

    expect(adapter.requests, hasLength(2));
    expect(fixture.refreshCount, 2);
  });

  test('does not refresh for other errors', () async {
    final adapter = FakeProtectedAdapter((request) async => fakeResponse(404));

    final fixture = SessionFixture(adapter);
    addTearDown(fixture.close);

    await fixture.startSession();

    await expectLater(
      fixture.protectedDio.get<dynamic>('/api/v1/resources'),
      throwsA(isA<DioException>()),
    );

    expect(adapter.requests, hasLength(1));
    expect(fixture.refreshCount, 1);
  });

  group('an access token that has expired or is about to', () {
    // The server's time when the session starts. The phone's clock is [now].
    final start = DateTime.utc(2026, 12, 7, 12);
    late DateTime now;
    setUp(() => now = start);

    // Every refresh hands out a 15-minute token issued at the server's time:
    // the session start for the first one, [now] for the later ones.
    SessionFixture fixtureWith(FakeProtectedAdapter adapter) {
      final fixture = SessionFixture(
        adapter,
        clock: () => now,
        accessToken: (n) => makeAccessToken(n == 1 ? start : now, id: 't$n'),
      );
      addTearDown(fixture.close);
      return fixture;
    }

    final firstToken = 'Bearer ${makeAccessToken(start, id: 't1')}';

    for (final (name, wait) in [
      ('expired', const Duration(minutes: 16)),
      ('expiring in 15 s', const Duration(minutes: 14, seconds: 45)),
    ]) {
      test('is refreshed before a POST is sent ($name)', () async {
        final adapter = FakeProtectedAdapter(
          (request) async => request.authorization == firstToken
              ? fakeResponse(403)
              : fakeResponse(200),
        );
        final fixture = fixtureWith(adapter);
        await fixture.startSession();
        now = now.add(wait);

        final response = await fixture.protectedDio.post<dynamic>(
          '/api/v1/folders',
          data: {'name': 'Documents'},
        );

        expect(response.statusCode, 200);
        expect(adapter.requests, hasLength(1));
        expect(adapter.requests.single.authorization, isNot(firstToken));
        expect(fixture.refreshCount, 2);
      });
    }

    test('a token that is still valid is sent as it is', () async {
      final adapter = FakeProtectedAdapter(
        (request) async => fakeResponse(200),
      );
      final fixture = fixtureWith(adapter);
      await fixture.startSession();
      now = now.add(const Duration(minutes: 10));

      await fixture.protectedDio.post<dynamic>('/api/v1/folders', data: {});

      expect(adapter.requests.single.authorization, firstToken);
      expect(fixture.refreshCount, 1);
    });

    test('a phone clock that is off does not cause refreshes', () async {
      final adapter = FakeProtectedAdapter(
        (request) async => fakeResponse(200),
      );
      final fixture = fixtureWith(adapter);
      // The phone is an hour ahead: by its clock the token is long expired.
      now = start.add(const Duration(hours: 1));
      await fixture.startSession();

      await fixture.protectedDio.post<dynamic>('/api/v1/folders', data: {});
      now = now.add(const Duration(minutes: 5));
      await fixture.protectedDio.get<dynamic>('/api/v1/resources');

      expect(fixture.refreshCount, 1);
      expect(adapter.requests.map((request) => request.authorization).toSet(), {
        firstToken,
      });
    });

    test('requests sent together share one refresh', () async {
      final adapter = FakeProtectedAdapter(
        (request) async => fakeResponse(200),
      );
      final fixture = fixtureWith(adapter);
      await fixture.startSession();
      now = now.add(const Duration(minutes: 16));

      await Future.wait([
        fixture.protectedDio.post<dynamic>('/api/v1/folders', data: {}),
        fixture.protectedDio.get<dynamic>('/api/v1/resources'),
        fixture.protectedDio.get<dynamic>('/api/v1/account/profile'),
      ]);

      expect(fixture.refreshCount, 2);
      expect(adapter.requests, hasLength(3));
      expect(
        adapter.requests.map((request) => request.authorization).toSet(),
        hasLength(1),
      );
    });

    test('is not sent when the refresh fails', () async {
      final adapter = FakeProtectedAdapter(
        (request) async => fakeResponse(200),
      );
      final fixture = fixtureWith(adapter);
      await fixture.startSession();
      now = now.add(const Duration(minutes: 16));
      fixture.failRefresh = true;

      await expectLater(
        fixture.protectedDio.post<dynamic>('/api/v1/folders', data: {}),
        throwsA(
          isA<DioException>().having(
            (error) => error.error,
            'underlying error',
            isA<AuthApiException>(),
          ),
        ),
      );

      expect(adapter.requests, isEmpty);
    });
  });

  group('accessTokenExpiry and accessTokenIssueTime', () {
    test('read the exp and iat claims', () {
      final at = DateTime.utc(2026, 12, 7, 12, 30);
      final token = makeAccessToken(at);
      expect(accessTokenIssueTime(token), at);
      expect(accessTokenExpiry(token), at.add(const Duration(minutes: 15)));
    });

    test('give null for anything without a numeric claim', () {
      String withClaims(Map<String, dynamic> claims) =>
          'x.${base64Url.encode(utf8.encode(jsonEncode(claims)))}.y';
      for (final token in [
        'access-1',
        'a.!!!.c',
        withClaims({'sub': 'a'}),
        withClaims({'exp': '1700000000', 'iat': '1700000000'}),
      ]) {
        expect(accessTokenExpiry(token), isNull);
        expect(accessTokenIssueTime(token), isNull);
      }
    });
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
