import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:om_cryfio/core/network/api_response.dart';
import 'package:om_cryfio/features/account_deletion/application/account_deletion.dart';
import 'package:om_cryfio/features/account_deletion/data/account_deletion_api.dart';
import 'package:om_cryfio/features/account_deletion/presentation/delete_account_screen.dart';
import 'package:om_cryfio/features/auth/application/auth_gate.dart';
import 'package:om_cryfio/features/settings/application/account_profile_providers.dart';
import 'package:om_cryfio/features/settings/domain/account_profile.dart';
import 'package:om_cryfio/ui/theme/app_theme.dart';

const _profile = AccountProfile(
  firstName: 'Sara',
  lastName: 'Idrissi',
  email: 'sara@example.com',
  usedBytes: 0,
  quotaBytes: 1,
);

/// A backend that accepts the code `123456` and refuses any other.
Dio _backend(List<String> sent) {
  final dio = Dio(BaseOptions(baseUrl: 'https://api.test'));
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        sent.add('${options.path} ${options.data}');
        if (options.path == AccountDeletionApi.requestPath) {
          handler.resolve(
            Response(
              requestOptions: options,
              statusCode: 202,
              data: {'success': true, 'code': 'ACCOUNT_DELETION_CODE_SENT'},
            ),
          );
        } else if ((options.data as Map)['code'] == '123456') {
          handler.resolve(
            Response(
              requestOptions: options,
              statusCode: 200,
              data: {
                'success': true,
                'data': {'purgeScheduledAt': '2027-01-15T10:00:00Z'},
              },
            ),
          );
        } else {
          final response = Response(
            requestOptions: options,
            statusCode: 400,
            data: {
              'success': false,
              'status': 400,
              'code': ApiErrorCode.verificationCodeInvalid,
              'message': 'backend text',
            },
          );
          handler.reject(
            DioException.badResponse(
              statusCode: 400,
              requestOptions: options,
              response: response,
            ),
          );
        }
      },
    ),
  );
  return dio;
}

/// Lets the fake backend answer, then redraws.
Future<void> _answered(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

void main() {
  late List<String> sent;
  late int signOuts;

  Future<void> pumpScreen(
    WidgetTester tester, {
    Size size = const Size(400, 800),
    double textScale = 1,
  }) async {
    sent = [];
    signOuts = 0;
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authGateProvider.overrideWithValue(AuthGate.signedIn),
          accountProfileProvider.overrideWithValue(const AsyncData(_profile)),
          accountDeletionApiProvider.overrideWithValue(
            AccountDeletionApi(_backend(sent)),
          ),
          signOutThisPhoneProvider.overrideWithValue(() async => signOuts++),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: const DeleteAccountScreen(),
        ),
      ),
    );
  }

  testWidgets(
    'explains the rules and names the email before sending anything',
    (tester) async {
      await pumpScreen(tester);

      expect(find.text('Delete your account?'), findsOneWidget);
      expect(find.textContaining('30 days'), findsWidgets);
      expect(find.textContaining('sara@example.com'), findsOneWidget);
      expect(find.textContaining('nobody, OM-Cryfio included'), findsOneWidget);
      expect(sent, isEmpty);
    },
  );

  testWidgets('Send the code asks the backend, then shows the code step', (
    tester,
  ) async {
    await pumpScreen(tester);

    await tester.ensureVisible(find.text('Send the code'));
    await tester.pump();
    await tester.tap(find.text('Send the code'));
    await _answered(tester);

    expect(sent.single, contains(AccountDeletionApi.requestPath));
    expect(sent.single, contains('sara@example.com'));
    expect(find.text('Enter the code'), findsOneWidget);
    // The link is locked while the one-minute wait runs.
    expect(find.textContaining('Resend in'), findsOneWidget);
    // Leave without waiting for the countdown timer.
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('a wrong code shows the reason and stays on the code step', (
    tester,
  ) async {
    await pumpScreen(tester);
    await tester.ensureVisible(find.text('Send the code'));
    await tester.pump();
    await tester.tap(find.text('Send the code'));
    await _answered(tester);

    await tester.enterText(find.byType(EditableText), '000000');
    await tester.ensureVisible(find.text('Delete my account'));
    await tester.pump();
    await tester.tap(find.text('Delete my account'));
    await _answered(tester);

    expect(find.textContaining('not right'), findsOneWidget);
    expect(find.text('Enter the code'), findsOneWidget);
    expect(signOuts, 0);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets(
    'the right code schedules the deletion and signs this phone out',
    (tester) async {
      await pumpScreen(tester);
      await tester.ensureVisible(find.text('Send the code'));
      await tester.pump();
      await tester.tap(find.text('Send the code'));
      await _answered(tester);

      await tester.enterText(find.byType(EditableText), '123456');
      await tester.ensureVisible(find.text('Delete my account'));
      await tester.pump();
      await tester.tap(find.text('Delete my account'));
      await _answered(tester);

      expect(sent.last, contains(AccountDeletionApi.confirmPath));
      expect(signOuts, 1);
      expect(find.bySemanticsLabel('Signing you out'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    },
  );

  for (final (name, size, scale) in [
    ('a small phone', const Size(320, 568), 1.0),
    ('large text', const Size(360, 800), 2.0),
  ]) {
    testWidgets('both steps fit on $name without overflow', (tester) async {
      await pumpScreen(tester, size: size, textScale: scale);
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(find.text('Send the code'));
      await tester.pump();
      await tester.tap(find.text('Send the code'));
      await _answered(tester);
      expect(find.text('Enter the code'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    });
  }
}
