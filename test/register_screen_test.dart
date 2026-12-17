import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:om_cryfio/features/auth/application/registration_error_message.dart';
import 'package:om_cryfio/features/auth/application/registration_flow.dart';
import 'package:om_cryfio/features/auth/application/registration_flow_providers.dart';
import 'package:om_cryfio/features/auth/application/registration_rules.dart';
import 'package:om_cryfio/features/auth/data/datasources/registration_api.dart';
import 'package:om_cryfio/features/auth/presentation/register_screen.dart';
import 'package:om_cryfio/ui/theme/app_theme.dart';
import 'package:om_cryfio/ui/widgets/code_input.dart';
import 'package:om_cryfio/ui/widgets/pill_text_field.dart';

/// Answers the three registration requests and remembers what was sent.
final class _FakeServer {
  final requests = <RequestOptions>[];
  String? rejectCodeWith;
  String? rejectStartWith;

  Dio get dio {
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost'));
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          requests.add(options);
          final reject = options.path.endsWith('/registrations')
              ? rejectStartWith
              : options.path.endsWith('/email-verification')
              ? rejectCodeWith
              : null;
          if (reject != null) {
            handler.reject(
              DioException(
                requestOptions: options,
                type: DioExceptionType.badResponse,
                response: Response<dynamic>(
                  requestOptions: options,
                  statusCode: 409,
                  data: {'success': false, 'message': reject},
                ),
              ),
            );
            return;
          }
          final data = switch (options.path) {
            '/api/v1/registrations' => {
              'accountId': 'acc-1',
              'email': 'ana@example.com',
              'status': 'PENDING_REGISTRATION',
            },
            '/api/v1/registrations/acc-1/email-verification' => {
              'accountId': 'acc-1',
              'email': 'ana@example.com',
              'status': 'EMAIL_VERIFIED',
              'registrationToken': 'reg-token',
            },
            _ => {
              'accountId': 'acc-1',
              'status': 'ACTIVE',
              'activatedAt': '2026-11-30T00:00:00Z',
            },
          };
          handler.resolve(
            Response<dynamic>(
              requestOptions: options,
              statusCode: 200,
              data: {'success': true, 'data': data},
            ),
          );
        },
      ),
    );
    addTearDown(dio.close);
    return dio;
  }
}

void main() {
  group('RegistrationRules', () {
    test('email', () {
      expect(RegistrationRules.email(''), isNotNull);
      expect(RegistrationRules.email('not-an-email'), isNotNull);
      expect(RegistrationRules.email('a b@c.d'), isNotNull);
      expect(RegistrationRules.email(' ana@example.com '), isNull);
    });

    test('username is optional but strict when given', () {
      expect(RegistrationRules.username(''), isNull);
      expect(RegistrationRules.username('ab'), isNotNull);
      expect(RegistrationRules.username('has space'), isNotNull);
      expect(RegistrationRules.username('a' * 31), isNotNull);
      expect(RegistrationRules.username('ana_99'), isNull);
    });

    test('names', () {
      expect(RegistrationRules.name(' ', label: 'first name'), isNotNull);
      expect(RegistrationRules.name('a' * 101, label: 'first name'), isNotNull);
      expect(RegistrationRules.name('Ana', label: 'first name'), isNull);
    });

    test('code needs exactly six digits', () {
      expect(RegistrationRules.code('12345'), isNotNull);
      expect(RegistrationRules.code('12345a'), isNotNull);
      expect(RegistrationRules.code('123456'), isNull);
    });

    test('password length and confirmation', () {
      expect(RegistrationRules.password('short'), isNotNull);
      expect(RegistrationRules.password('long enough pass'), isNull);
      expect(RegistrationRules.confirmation('x', 'y'), isNotNull);
      expect(RegistrationRules.confirmation('same one', 'same one'), isNull);
    });
  });

  group('registrationErrorMessage', () {
    test('keeps the backend message', () {
      expect(
        registrationErrorMessage(
          const RegistrationApiException('Email already registered'),
        ),
        'Email already registered',
      );
    });

    test('hides network and parsing text', () {
      for (final text in [
        'Could not reach backend: DioException [connection error]',
        'Backend returned an invalid response.',
        'Backend response does not contain data.',
      ]) {
        final message = registrationErrorMessage(
          RegistrationApiException(text),
        );
        expect(message, isNot(contains('Dio')));
        expect(message, isNot(contains('Backend')));
      }
      expect(
        registrationErrorMessage(StateError('internal')),
        isNot(contains('internal')),
      );
    });
  });

  group('register screen', () {
    late _FakeServer server;
    var backToLogin = 0;
    String? finishedWith;

    setUp(() {
      server = _FakeServer();
      backToLogin = 0;
      finishedWith = null;
    });

    Future<void> pumpRegister(WidgetTester tester) async {
      tester.view.devicePixelRatio = 3;
      tester.view.physicalSize = const Size(1080, 2400);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            registrationFlowProvider.overrideWithValue(
              RegistrationFlow(RegistrationApi(server.dio)),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: RegisterScreen(
              onBackToLogin: () => backToLogin++,
              onFinished: (email) => finishedWith = email,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    // The label is a text above the field, not part of it.
    Finder field(String label) => find.descendant(
      of: find.widgetWithText(PillTextField, label),
      matching: find.byType(TextFormField),
    );

    Future<void> fillDetails(WidgetTester tester) async {
      await tester.enterText(field('Email'), ' ana@example.com ');
      await tester.enterText(field('First name'), 'Ana');
      await tester.enterText(field('Last name'), 'Lopez');
      await tester.enterText(field('Username (optional)'), 'ana_99');
    }

    final codeField = find.descendant(
      of: find.byType(CodeInput),
      matching: find.byType(TextField),
    );

    Future<void> tick(WidgetTester tester) async {
      await tester.ensureVisible(find.byType(Checkbox));
      await tester.tap(find.byType(Checkbox));
      await tester.pump();
    }

    Future<void> goToCodeStep(WidgetTester tester) async {
      await fillDetails(tester);
      await tick(tester);
      await tester.ensureVisible(find.widgetWithText(FilledButton, 'Continue'));
      await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
      await tester.pumpAndSettle();
    }

    Future<void> goToPasswordStep(WidgetTester tester) async {
      await goToCodeStep(tester);
      await tester.enterText(codeField, '123456');
      await tester.ensureVisible(
        find.widgetWithText(FilledButton, 'Verify email'),
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Verify email'));
      await tester.pumpAndSettle();
    }

    testWidgets('no step numbers are shown', (tester) async {
      await pumpRegister(tester);

      expect(find.textContaining('Step'), findsNothing);
      expect(find.textContaining(' of 3'), findsNothing);
    });

    testWidgets('step one checks the fields before it calls the server', (
      tester,
    ) async {
      await pumpRegister(tester);
      await tick(tester);

      await tester.ensureVisible(find.widgetWithText(FilledButton, 'Continue'));
      await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
      await tester.pumpAndSettle();

      expect(find.text('Enter your email.'), findsOneWidget);
      expect(find.text('Enter your first name.'), findsOneWidget);
      expect(find.text('Enter your last name.'), findsOneWidget);
      expect(server.requests, isEmpty);
    });

    testWidgets('step one sends trimmed details and moves to the code', (
      tester,
    ) async {
      await pumpRegister(tester);
      await goToCodeStep(tester);

      expect(server.requests.single.data, {
        'email': 'ana@example.com',
        'firstName': 'Ana',
        'lastName': 'Lopez',
        'username': 'ana_99',
      });
      expect(find.textContaining('Check Your'), findsOneWidget);
      expect(find.textContaining('ana@example.com'), findsOneWidget);
    });

    testWidgets('the backend message shows and the form stays', (tester) async {
      server.rejectStartWith = 'Email already registered';
      await pumpRegister(tester);
      await goToCodeStep(tester);

      expect(find.text('Email already registered'), findsOneWidget);
      expect(find.textContaining('Create Your'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Continue'), findsOneWidget);
    });

    testWidgets('a wrong code shows the message and stays on the step', (
      tester,
    ) async {
      server.rejectCodeWith = 'Verification code is invalid';
      await pumpRegister(tester);
      await goToPasswordStep(tester);

      expect(find.text('Verification code is invalid'), findsOneWidget);
      expect(find.textContaining('Check Your'), findsOneWidget);
    });

    testWidgets('the code field only takes six digits', (tester) async {
      await pumpRegister(tester);
      await goToCodeStep(tester);

      await tester.enterText(codeField, '12ab3456789');
      await tester.pump();

      final code = tester.widget<TextField>(codeField);
      expect(code.controller!.text, '123456');
    });

    testWidgets('the password step rejects short and mismatched passwords', (
      tester,
    ) async {
      await pumpRegister(tester);
      await goToPasswordStep(tester);
      expect(find.textContaining('Choose Your'), findsOneWidget);

      await tester.enterText(field('Password'), 'short');
      await tester.enterText(field('Repeat password'), 'other');
      await tester.ensureVisible(
        find.widgetWithText(FilledButton, 'Create account'),
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
      await tester.pumpAndSettle();
      expect(find.text('Use at least 10 characters.'), findsOneWidget);
      expect(find.text('The passwords do not match.'), findsOneWidget);

      await tester.enterText(field('Password'), 'a long enough one');
      await tester.enterText(field('Repeat password'), 'a long enough two');
      await tester.ensureVisible(
        find.widgetWithText(FilledButton, 'Create account'),
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
      await tester.pumpAndSettle();
      expect(find.text('The passwords do not match.'), findsOneWidget);
      // Nothing was uploaded.
      expect(server.requests.where((r) => r.method == 'PUT'), isEmpty);
    });

    testWidgets('all three steps create the account and hand over the email', (
      tester,
    ) async {
      await pumpRegister(tester);
      await goToPasswordStep(tester);

      await tester.enterText(field('Password'), 'a long enough pass');
      await tester.enterText(field('Repeat password'), 'a long enough pass');
      await tester.ensureVisible(
        find.widgetWithText(FilledButton, 'Create account'),
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
      // The keys are made with real Argon2id, which needs real time.
      for (var i = 0; i < 300; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump(const Duration(milliseconds: 100));
        if (find.textContaining('Created').evaluate().isNotEmpty) break;
      }
      await tester.pumpAndSettle();

      final upload = server.requests.singleWhere((r) => r.method == 'PUT');
      expect(upload.headers['Authorization'], 'Bearer reg-token');
      final body = upload.data as Map<String, dynamic>;
      expect(body['encryptionIdentity'], isNotNull);
      expect(body['privateKeyBackup'], isNotNull);
      // The password itself is never sent.
      expect(body.toString(), isNot(contains('a long enough pass')));

      expect(find.textContaining('Created'), findsOneWidget);
      await tester.ensureVisible(find.widgetWithText(FilledButton, 'Log in'));
      await tester.tap(find.widgetWithText(FilledButton, 'Log in'));
      expect(finishedWith, 'ana@example.com');
    });

    testWidgets('Log in and the system back button leave without creating '
        'anything', (tester) async {
      await pumpRegister(tester);

      // The link is under the form, so scroll to it first.
      final logIn = find.widgetWithText(TextButton, 'Log in');
      await tester.ensureVisible(logIn);
      await tester.pumpAndSettle();
      await tester.tap(logIn);
      expect(backToLogin, 1);

      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(backToLogin, 2);
      expect(server.requests, isEmpty);
    });
  });
}
