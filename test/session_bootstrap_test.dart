import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:om_cryfio/features/auth/application/login_flow.dart';
import 'package:om_cryfio/features/auth/application/session_providers.dart';
import 'package:om_cryfio/features/auth/application/session_service.dart';
import 'package:om_cryfio/features/auth/data/datasources/auth_api.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:om_cryfio/features/auth/data/services/token_storage.dart';

final class _FakeTokenStore implements RefreshTokenStore {
  _FakeTokenStore(this.refreshToken);

  String? refreshToken;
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

final class _Fixture {
  _Fixture({String? refreshToken, this.rejectRefresh = false})
    : storage = _FakeTokenStore(refreshToken) {
    dio = Dio(BaseOptions(baseUrl: 'http://localhost:8080'));

    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          refreshCalls++;

          if (rejectRefresh) {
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
            return;
          }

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

    session = SessionService(LoginFlow(api), storage, api);

    container = ProviderContainer(
      overrides: [sessionServiceProvider.overrideWith((ref) => session)],
    );
  }

  final _FakeTokenStore storage;
  final bool rejectRefresh;

  late final Dio dio;
  late final SessionService session;
  late final ProviderContainer container;

  int refreshCalls = 0;

  void dispose() {
    container.dispose();
    session.dispose();
    dio.close(force: true);
  }
}

/// Listens to the same provider that the future UI will observe.
Future<void> _waitForPhase(
  ProviderContainer container,
  SessionPhase expectedPhase,
) async {
  final completed = Completer<void>();

  final subscription = container.listen(sessionStateProvider, (previous, next) {
    final state = next.value;

    if (state?.phase == expectedPhase && !completed.isCompleted) {
      completed.complete();
    }
  }, fireImmediately: true);

  try {
    await completed.future.timeout(const Duration(seconds: 10));
  } finally {
    subscription.close();
  }
}

void main() {
  test('observing session state restores an empty session', () async {
    final fixture = _Fixture();
    addTearDown(fixture.dispose);

    await _waitForPhase(fixture.container, SessionPhase.signedOut);

    expect(
      await fixture.container.read(sessionRestoreProvider.future),
      isFalse,
    );
    expect(fixture.refreshCalls, 0);
    expect(fixture.session.accessToken, isNull);
  });

  test('restores a stored session once for multiple listeners', () async {
    final fixture = _Fixture(refreshToken: 'stored-refresh-token');
    addTearDown(fixture.dispose);

    await Future.wait([
      _waitForPhase(fixture.container, SessionPhase.authenticated),
      _waitForPhase(fixture.container, SessionPhase.authenticated),
    ]);

    expect(await fixture.container.read(sessionRestoreProvider.future), isTrue);
    expect(fixture.refreshCalls, 1);
    expect(fixture.session.accessToken, 'new-access-token');
    expect(fixture.storage.refreshToken, 'new-refresh-token');
    expect(fixture.storage.pending, isFalse);
  });

  test(
    'publishes reauthentication when the refresh token is rejected',
    () async {
      final fixture = _Fixture(
        refreshToken: 'stored-refresh-token',
        rejectRefresh: true,
      );
      addTearDown(fixture.dispose);

      await _waitForPhase(
        fixture.container,
        SessionPhase.reauthenticationRequired,
      );

      expect(fixture.session.state.issue, SessionIssue.refreshRejected);
      expect(fixture.session.accessToken, isNull);
      expect(fixture.refreshCalls, 1);

      await expectLater(
        fixture.container.read(sessionRestoreProvider.future),
        throwsA(isA<RefreshRejectedException>()),
      );
    },
  );
  test(
    'publishes reauthentication when the refresh token is rejected',
    () async {
      final fixture = _Fixture(
        refreshToken: 'stored-refresh-token',
        rejectRefresh: true,
      );
      addTearDown(fixture.dispose);

      await _waitForPhase(
        fixture.container,
        SessionPhase.reauthenticationRequired,
      );

      await expectLater(
        fixture.container
            .read(sessionRestoreProvider.future)
            .timeout(const Duration(seconds: 5)),
        throwsA(
          anyOf(
            isA<RefreshRejectedException>(),
            isA<ProviderException>().having(
              (error) => error.exception,
              'underlying exception',
              isA<RefreshRejectedException>(),
            ),
          ),
        ),
      );

      expect(
        fixture.container.read(sessionRestoreProvider).error,
        isA<RefreshRejectedException>(),
      );
      expect(fixture.session.state.issue, SessionIssue.refreshRejected);
      expect(fixture.session.accessToken, isNull);
      expect(fixture.refreshCalls, 1);
    },
  );
}
