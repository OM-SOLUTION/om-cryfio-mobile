import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:om_cryfio/features/auth/application/login_flow.dart';
import 'package:om_cryfio/features/auth/application/session_service.dart';
import 'package:om_cryfio/features/auth/data/datasources/auth_api.dart';
import 'package:om_cryfio/features/auth/data/services/token_storage.dart';

final class FakeLifecycleStore implements RefreshTokenStore {
  FakeLifecycleStore(this.refreshToken);

  String? refreshToken;
  bool pending = false;
  bool failTokenDeletion = false;
  bool failMarkerClear = false;

  @override
  Future<String?> readRefreshToken() async => refreshToken;

  @override
  Future<void> saveRefreshToken(String token) async {
    refreshToken = token;
  }

  @override
  Future<void> deleteRefreshToken() async {
    if (failTokenDeletion) {
      throw StateError('Token deletion failed.');
    }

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
    if (failMarkerClear) {
      throw StateError('Marker cleanup failed.');
    }

    pending = false;
  }
}

final class LifecycleFixture {
  LifecycleFixture({String? refreshToken})
    : storage = FakeLifecycleStore(refreshToken) {
    dio = Dio(BaseOptions(baseUrl: 'http://localhost:8080'));

    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          refreshCount++;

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

          if (failConnection) {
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

    api = AuthApi(dio);
    session = SessionService(LoginFlow(api), storage, api);
  }

  final FakeLifecycleStore storage;

  late final Dio dio;
  late final AuthApi api;
  late final SessionService session;

  int refreshCount = 0;
  bool rejectRefresh = false;
  bool failConnection = false;

  void close() {
    session.dispose();
    dio.close();
  }
}

void main() {
  test('publishes state while restoring an empty session', () async {
    final fixture = LifecycleFixture();
    final phases = <SessionPhase>[];

    final subscription = fixture.session.watchState().listen((state) {
      phases.add(state.phase);
    });

    addTearDown(() async {
      await subscription.cancel();
      fixture.close();
    });

    // Allow the listener to receive the initial state.
    await Future<void>.delayed(Duration.zero);

    final restored = await fixture.session.restoreSession();

    // Allow the listener to receive the final state.
    await Future<void>.delayed(Duration.zero);

    expect(restored, isFalse);
    expect(
      phases,
      containsAllInOrder([
        SessionPhase.uninitialized,
        SessionPhase.restoring,
        SessionPhase.signedOut,
      ]),
    );
  });

  test('publishes authenticated after restoring a session', () async {
    final fixture = LifecycleFixture(refreshToken: 'stored-refresh-token');
    addTearDown(fixture.close);

    final restored = await fixture.session.restoreSession();

    expect(restored, isTrue);
    expect(fixture.session.state.phase, SessionPhase.authenticated);
    expect(fixture.session.accessToken, 'access-1');
    expect(fixture.storage.refreshToken, 'refresh-1');
    expect(fixture.storage.pending, isFalse);
  });

  test(
    'publishes reauthentication required when refresh is rejected',
    () async {
      final fixture = LifecycleFixture(refreshToken: 'stored-refresh-token');
      addTearDown(fixture.close);

      fixture.rejectRefresh = true;

      await expectLater(
        fixture.session.restoreSession(),
        throwsA(isA<RefreshRejectedException>()),
      );

      expect(
        fixture.session.state.phase,
        SessionPhase.reauthenticationRequired,
      );
      expect(fixture.session.state.issue, SessionIssue.refreshRejected);
      expect(fixture.storage.pending, isTrue);
    },
  );

  test('publishes an uncertain refresh after connection failure', () async {
    final fixture = LifecycleFixture(refreshToken: 'stored-refresh-token');
    addTearDown(fixture.close);

    fixture.failConnection = true;

    await expectLater(
      fixture.session.restoreSession(),
      throwsA(isA<AuthApiException>()),
    );

    expect(fixture.session.state.phase, SessionPhase.reauthenticationRequired);
    expect(fixture.session.state.issue, SessionIssue.refreshUncertain);
    expect(fixture.storage.pending, isTrue);
  });

  test('logout refreshes first when only a stored token exists', () async {
    final fixture = LifecycleFixture(refreshToken: 'stored-refresh-token');
    addTearDown(fixture.close);

    String? tokenUsedForLogout;

    final result = await fixture.session.logout(
      revokeRemote: () async {
        tokenUsedForLogout = fixture.session.accessToken;
      },
    );

    expect(tokenUsedForLogout, 'access-1');
    expect(result.remoteAttempted, isTrue);
    expect(result.remoteRevoked, isTrue);
    expect(result.localTokenDeleted, isTrue);
    expect(result.markerCleared, isTrue);

    expect(fixture.storage.refreshToken, isNull);
    expect(fixture.storage.pending, isFalse);
    expect(fixture.session.accessToken, isNull);
    expect(fixture.session.state.phase, SessionPhase.signedOut);
  });

  test('reports an unconfirmed backend logout but clears locally', () async {
    final fixture = LifecycleFixture(refreshToken: 'stored-refresh-token');
    addTearDown(fixture.close);

    final result = await fixture.session.logout(
      revokeRemote: () async {
        throw StateError('Backend unavailable');
      },
    );

    expect(result.remoteAttempted, isTrue);
    expect(result.remoteRevoked, isFalse);
    expect(result.localTokenDeleted, isTrue);
    expect(result.markerCleared, isTrue);

    expect(fixture.storage.refreshToken, isNull);
    expect(fixture.session.state.phase, SessionPhase.signedOut);
    expect(fixture.session.state.issue, SessionIssue.remoteLogoutUnconfirmed);
  });

  test(
    'failed token deletion leaves a marker and blocks restoration',
    () async {
      final fixture = LifecycleFixture(refreshToken: 'stored-refresh-token');
      addTearDown(fixture.close);

      fixture.storage.failTokenDeletion = true;

      final result = await fixture.session.logout(revokeRemote: () async {});

      expect(result.remoteRevoked, isTrue);
      expect(result.localTokenDeleted, isFalse);
      expect(result.markerRecorded, isTrue);
      expect(result.markerCleared, isFalse);
      expect(fixture.storage.pending, isTrue);
      expect(fixture.session.state.phase, SessionPhase.logoutIncomplete);

      // Simulate a restart with the same fake stored values.
      final restarted = SessionService(
        LoginFlow(fixture.api),
        fixture.storage,
        fixture.api,
      );
      addTearDown(restarted.dispose);

      await expectLater(
        restarted.restoreSession(),
        throwsA(isA<RefreshBlockedException>()),
      );

      // Only the refresh performed before logout was sent.
      expect(fixture.refreshCount, 1);
    },
  );

  test('reports marker cleanup failure after deleting the token', () async {
    final fixture = LifecycleFixture(refreshToken: 'stored-refresh-token');
    addTearDown(fixture.close);

    await fixture.session.restoreSession();
    fixture.storage.failMarkerClear = true;

    final result = await fixture.session.logout(revokeRemote: () async {});

    expect(result.remoteRevoked, isTrue);
    expect(result.localTokenDeleted, isTrue);
    expect(result.markerCleared, isFalse);
    expect(fixture.storage.refreshToken, isNull);
    expect(fixture.session.state.phase, SessionPhase.logoutIncomplete);
  });
}
