import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:om_cryfio/core/network/api_response.dart';
import 'package:om_cryfio/features/account_deletion/application/account_deletion.dart';
import 'package:om_cryfio/features/account_deletion/data/account_deletion_api.dart';
import 'package:om_cryfio/features/auth/application/auth_gate.dart';
import 'package:om_cryfio/features/settings/application/account_profile_providers.dart';
import 'package:om_cryfio/features/settings/domain/account_profile.dart';

/// A Dio whose every request is answered by [answer], keeping what was sent.
Dio _backend(
  List<RequestOptions> sent,
  Response<dynamic> Function(RequestOptions options) answer,
) {
  final dio = Dio(BaseOptions(baseUrl: 'https://api.test'));
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        sent.add(options);
        final response = answer(options);
        if ((response.statusCode ?? 500) >= 400) {
          handler.reject(
            DioException.badResponse(
              statusCode: response.statusCode!,
              requestOptions: options,
              response: response,
            ),
          );
        } else {
          handler.resolve(response);
        }
      },
    ),
  );
  return dio;
}

Response<dynamic> _json(
  RequestOptions o,
  int status,
  Map<String, Object?> body,
) => Response(requestOptions: o, statusCode: status, data: body);

Response<dynamic> _ok(RequestOptions o, [Object? data]) => _json(
  o,
  o.path.endsWith('request') ? 202 : 200,
  {'success': true, 'data': data},
);

Response<dynamic> _error(RequestOptions o, int status, String code) => _json(
  o,
  status,
  {'success': false, 'status': status, 'code': code, 'message': 'backend text'},
);

const _profile = AccountProfile(
  firstName: 'Sara',
  lastName: 'Idrissi',
  email: 'sara@example.com',
  usedBytes: 0,
  quotaBytes: 1,
);

void main() {
  group('the deletion API', () {
    test('asks for a code, then confirms it', () async {
      final sent = <RequestOptions>[];
      final api = AccountDeletionApi(
        _backend(
          sent,
          (o) => o.path == AccountDeletionApi.confirmPath
              ? _ok(o, {'purgeScheduledAt': '2027-01-15T10:00:00Z'})
              : _ok(o),
        ),
      );

      await api.requestCode(' sara@example.com ');
      final at = await api.confirm(email: 'sara@example.com', code: '123456');

      expect(sent.map((o) => o.path), [
        '/api/v1/account-deletion/request',
        '/api/v1/account-deletion/confirm',
      ]);
      expect(sent[0].data, {'email': 'sara@example.com'});
      expect(sent[1].data, {'email': 'sara@example.com', 'code': '123456'});
      expect(at, DateTime.utc(2027, 1, 15, 10));
    });
  });

  group('the error messages', () {
    String messageFor(int status, String code) => accountDeletionErrorMessage(
      ApiException(message: 'backend text', statusCode: status, code: code),
    );

    test('explain the code errors', () {
      expect(
        messageFor(400, ApiErrorCode.verificationCodeInvalid),
        contains('not right'),
      );
      expect(
        messageFor(400, ApiErrorCode.verificationCodeExpired),
        contains('expired'),
      );
      expect(
        messageFor(429, ApiErrorCode.verificationAttemptsExceeded),
        contains('Too many wrong codes'),
      );
    });

    test('a server without the endpoints says it is not available yet', () {
      for (final status in [401, 403, 404, 405]) {
        expect(messageFor(status, 'X'), contains('not available yet'));
      }
      expect(messageFor(409, ApiErrorCode.conflict), 'backend text');
    });

    test('no answer asks to check the connection', () {
      expect(
        accountDeletionErrorMessage(const ApiException(message: 'x')),
        contains('connection'),
      );
    });
  });

  group('the controller', () {
    late List<RequestOptions> sent;
    late int signOuts;

    ProviderContainer containerFor(
      Response<dynamic> Function(RequestOptions o) answer,
    ) {
      sent = [];
      signOuts = 0;
      final container = ProviderContainer(
        overrides: [
          authGateProvider.overrideWithValue(AuthGate.signedIn),
          accountProfileProvider.overrideWithValue(const AsyncData(_profile)),
          accountDeletionApiProvider.overrideWithValue(
            AccountDeletionApi(_backend(sent, answer)),
          ),
          signOutThisPhoneProvider.overrideWithValue(() async => signOuts++),
        ],
      );
      addTearDown(container.dispose);
      return container;
    }

    test(
      'sends the code to the account, then schedules and signs out',
      () async {
        final container = containerFor(
          (o) => o.path == AccountDeletionApi.confirmPath
              ? _ok(o, {'purgeScheduledAt': '2027-01-15T10:00:00Z'})
              : _ok(o),
        );
        final controller = container.read(
          accountDeletionControllerProvider.notifier,
        );

        await controller.sendCode();
        var state = container.read(accountDeletionControllerProvider);
        expect(state.step, AccountDeletionStep.codeSent);
        expect(state.email, 'sara@example.com');
        expect(state.resendSecondsLeft(DateTime.now()), greaterThan(0));

        await controller.confirm('123456');
        state = container.read(accountDeletionControllerProvider);
        expect(state.step, AccountDeletionStep.scheduled);
        expect(state.deleteAt, DateTime.utc(2027, 1, 15, 10).toLocal());
        expect(
          container.read(accountDeletionNoticeProvider),
          DateTime.utc(2027, 1, 15, 10).toLocal(),
        );
        expect(signOuts, 1);
      },
    );

    test(
      'a wrong code keeps the step, says why and signs nobody out',
      () async {
        final container = containerFor(
          (o) => o.path == AccountDeletionApi.confirmPath
              ? _error(o, 400, ApiErrorCode.verificationCodeInvalid)
              : _ok(o),
        );
        final controller = container.read(
          accountDeletionControllerProvider.notifier,
        );

        await controller.sendCode();
        await controller.confirm('000000');

        final state = container.read(accountDeletionControllerProvider);
        expect(state.step, AccountDeletionStep.codeSent);
        expect(state.error, contains('not right'));
        expect(state.busy, isFalse);
        expect(signOuts, 0);
        expect(container.read(accountDeletionNoticeProvider), isNull);
      },
    );

    test(
      'a code that is not six digits is refused before any request',
      () async {
        final container = containerFor((o) => _ok(o));
        final controller = container.read(
          accountDeletionControllerProvider.notifier,
        );
        await controller.sendCode();

        await controller.confirm('12a');

        expect(sent, hasLength(1));
        expect(
          container.read(accountDeletionControllerProvider).error,
          contains('6-digit'),
        );
      },
    );

    test('a server without the endpoints stays on the first step', () async {
      final container = containerFor(
        (o) => _error(o, 403, ApiErrorCode.forbidden),
      );

      await container
          .read(accountDeletionControllerProvider.notifier)
          .sendCode();

      final state = container.read(accountDeletionControllerProvider);
      expect(state.step, AccountDeletionStep.start);
      expect(state.error, contains('not available yet'));
    });
  });
}
