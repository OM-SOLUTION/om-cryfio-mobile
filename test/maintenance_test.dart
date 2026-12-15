import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:om_cryfio/core/network/api_providers.dart';
import 'package:om_cryfio/features/auth/application/auth_gate.dart';
import 'package:om_cryfio/features/auth/application/login_flow.dart';
import 'package:om_cryfio/features/auth/application/session_providers.dart';
import 'package:om_cryfio/features/auth/application/session_service.dart';
import 'package:om_cryfio/features/auth/data/datasources/auth_api.dart';
import 'package:om_cryfio/features/maintenance/application/maintenance_provider.dart';
import 'package:om_cryfio/features/maintenance/data/datasources/maintenance_api.dart';
import 'package:om_cryfio/features/maintenance/data/service/maintenance_service.dart';

import 'session_service_test.dart' show FakeTokenStorage;

final class _Answer implements HttpClientAdapter {
  _Answer(this.status, this.body);

  int status;
  Map<String, Object?> body;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(
    jsonEncode(body),
    status,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );

  @override
  void close({bool force = false}) {}
}

Map<String, Object?> _status(bool maintenance, [String? message]) => {
  'success': true,
  'data': {'maintenance': maintenance, 'message': message},
};

const _tokens = <String, Object?>{
  'success': true,
  'data': {'accessToken': 'access', 'refreshToken': 'rotated'},
};
const _refused = <String, Object?>{
  'success': false,
  'code': 'MAINTENANCE',
  'message': 'Down for work.',
};

SessionService _session(_Answer answer, FakeTokenStorage storage) {
  final dio = Dio(BaseOptions(baseUrl: 'http://localhost'))
    ..httpClientAdapter = answer;
  final api = AuthApi(dio);
  return SessionService(LoginFlow(api), storage, api);
}

void main() {
  ProviderContainer containerFor(_Answer answer) {
    final dio = Dio()..httpClientAdapter = answer;
    final container = ProviderContainer(
      overrides: [
        maintenanceServiceProvider.overrideWithValue(
          MaintenanceService(api: MaintenanceApi(dio)),
        ),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  test('starts off and follows the status endpoint', () async {
    final answer = _Answer(200, _status(true, 'Back soon.'));
    final container = containerFor(answer);
    expect(container.read(maintenanceProvider).active, isFalse);

    await container.read(maintenanceProvider.notifier).check();
    expect(container.read(maintenanceProvider).active, isTrue);
    expect(container.read(maintenanceProvider).message, 'Back soon.');

    answer.body = _status(false);
    await container.read(maintenanceProvider.notifier).check();
    expect(container.read(maintenanceProvider).active, isFalse);
  });

  test('a 503 on a shared client request starts maintenance', () async {
    final container = containerFor(_Answer(200, _status(false)));
    final dio = container.read(apiClientProvider).dio
      ..httpClientAdapter = _Answer(503, {
        'success': false,
        'data': {'message': 'Down for work.'},
      });

    await expectLater(dio.get<dynamic>('/x'), throwsA(isA<DioException>()));

    expect(container.read(maintenanceProvider).active, isTrue);
    expect(container.read(maintenanceProvider).message, 'Down for work.');
  });

  test('a refresh refused for maintenance keeps the saved login', () async {
    final answer = _Answer(503, _refused);
    final storage = FakeTokenStorage('saved');
    final session = _session(answer, storage);

    await expectLater(
      session.restoreSession(),
      throwsA(isA<AuthApiException>()),
    );
    expect(session.state.phase, SessionPhase.temporarilyUnavailable);
    expect(storage.refreshToken, 'saved');
    expect(storage.refreshPending, isFalse);

    answer
      ..status = 200
      ..body = _tokens;
    expect(await session.restoreSession(), isTrue);
    expect(session.state.phase, SessionPhase.authenticated);
  });

  test('maintenance during a session does not sign the user out', () async {
    final answer = _Answer(200, _tokens);
    final storage = FakeTokenStorage('saved');
    final session = _session(answer, storage);
    await session.refreshSession();

    answer
      ..status = 503
      ..body = _refused;
    await expectLater(
      session.refreshSession(),
      throwsA(isA<AuthApiException>()),
    );

    expect(session.state.phase, SessionPhase.authenticated);
    expect(session.accessToken, 'access');
    expect(storage.refreshToken, 'rotated');
    expect(storage.refreshPending, isFalse);
  });

  test('any other 503 still blocks the refresh token', () async {
    final storage = FakeTokenStorage('saved');
    final session = _session(_Answer(503, {'success': false}), storage);

    await expectLater(
      session.restoreSession(),
      throwsA(isA<AuthApiException>()),
    );

    expect(session.state.phase, SessionPhase.reauthenticationRequired);
    expect(storage.refreshPending, isTrue);
  });

  test('the saved session is checked again when maintenance ends', () async {
    final answer = _Answer(503, _refused);
    final container = ProviderContainer(
      overrides: [
        sessionServiceProvider.overrideWithValue(
          _session(answer, FakeTokenStorage('saved')),
        ),
        maintenanceServiceProvider.overrideWithValue(
          MaintenanceService(
            api: MaintenanceApi(
              Dio()..httpClientAdapter = _Answer(200, _status(false)),
            ),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    container.listen(authGateProvider, (_, _) {});
    container.read(maintenanceProvider.notifier).enter();
    await pumpEventQueue();
    expect(container.read(authGateProvider), AuthGate.unavailable);

    answer
      ..status = 200
      ..body = _tokens;
    await container.read(maintenanceProvider.notifier).check();
    await pumpEventQueue();

    expect(container.read(authGateProvider), AuthGate.signedIn);
  });
}
