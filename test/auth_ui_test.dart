import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:om_cryfio/ui/widgets/search_field.dart';
import 'package:om_cryfio/features/files/application/files_providers.dart';
import 'package:om_cryfio/features/files/presentation/sample_file_items.dart';
import 'package:om_cryfio/app/app.dart';
import 'package:om_cryfio/app/router.dart';
import 'package:om_cryfio/features/auth/application/auth_gate.dart';
import 'package:om_cryfio/features/auth/application/login_error_message.dart';
import 'package:om_cryfio/features/auth/application/login_flow.dart';
import 'package:om_cryfio/features/auth/application/session_providers.dart';
import 'package:om_cryfio/features/auth/application/session_service.dart';
import 'package:om_cryfio/features/auth/data/datasources/auth_api.dart';
import 'package:om_cryfio/features/auth/presentation/login_screen.dart';
import 'package:om_cryfio/features/auth/presentation/welcome_screen.dart';
import 'package:om_cryfio/ui/theme/app_theme.dart';
import 'package:om_cryfio/ui/widgets/marquee_text.dart';
import 'package:om_cryfio/ui/widgets/expanding_nav_bar.dart';

import 'session_service_test.dart' show FakeTokenStorage;

void main() {
  setUpAll(() => MarqueeText.enabled = false);

  group('authGateFor', () {
    test('every session phase maps to a gate', () {
      expect(authGateFor(SessionPhase.uninitialized), AuthGate.loading);
      expect(authGateFor(SessionPhase.restoring), AuthGate.loading);
      expect(
        authGateFor(SessionPhase.temporarilyUnavailable),
        AuthGate.unavailable,
      );
      for (final phase in [
        SessionPhase.signedOut,
        SessionPhase.signingIn,
        SessionPhase.reauthenticationRequired,
        SessionPhase.logoutIncomplete,
      ]) {
        expect(authGateFor(phase), AuthGate.signedOut, reason: '$phase');
      }
      for (final phase in [
        SessionPhase.authenticated,
        SessionPhase.refreshing,
        SessionPhase.signingOut,
      ]) {
        expect(authGateFor(phase), AuthGate.signedIn, reason: '$phase');
      }
      expect(
        SessionPhase.values.map(authGateFor),
        hasLength(SessionPhase.values.length),
      );
    });
  });

  group('authRedirect', () {
    test('signed-out users only get the login and register screens', () {
      expect(authRedirect(AuthGate.signedOut, '/files'), AppRoutes.welcome);
      expect(authRedirect(AuthGate.signedOut, '/settings'), AppRoutes.welcome);
      expect(authRedirect(AuthGate.signedOut, AppRoutes.welcome), isNull);
      expect(authRedirect(AuthGate.signedOut, AppRoutes.login), isNull);
      expect(authRedirect(AuthGate.signedOut, AppRoutes.register), isNull);
    });

    test(
      'signed-in users leave the login, startup and unavailable screens',
      () {
        expect(
          authRedirect(AuthGate.signedIn, AppRoutes.login),
          AppRoutes.files,
        );
        expect(
          authRedirect(AuthGate.signedIn, AppRoutes.starting),
          AppRoutes.files,
        );
        expect(
          authRedirect(AuthGate.signedIn, AppRoutes.unavailable),
          AppRoutes.files,
        );
        expect(
          authRedirect(AuthGate.signedIn, AppRoutes.register),
          AppRoutes.files,
        );
        expect(authRedirect(AuthGate.signedIn, '/shared'), isNull);
      },
    );

    test('loading and unavailable stay on their own screen', () {
      expect(authRedirect(AuthGate.loading, '/files'), AppRoutes.starting);
      expect(authRedirect(AuthGate.loading, AppRoutes.starting), isNull);
      expect(
        authRedirect(AuthGate.unavailable, '/files'),
        AppRoutes.unavailable,
      );
      expect(authRedirect(AuthGate.unavailable, AppRoutes.unavailable), isNull);
    });
  });

  group('loginErrorMessage', () {
    test('wrong email and wrong password read the same', () {
      expect(
        loginErrorMessage(const AuthApiException('x', statusCode: 401)),
        loginErrorMessage(const AuthApiException('y', statusCode: 404)),
      );
    });

    test('never shows backend or exception text', () {
      const secret = 'stack trace and internal detail';
      for (final status in [null, 400, 401, 429, 500]) {
        expect(
          loginErrorMessage(AuthApiException(secret, statusCode: status)),
          isNot(contains(secret)),
        );
      }
      expect(
        loginErrorMessage(const LoginFlowException(secret)),
        isNot(contains(secret)),
      );
      expect(loginErrorMessage(StateError(secret)), isNot(contains(secret)));
    });

    test('tells a network problem from a rejected login', () {
      expect(
        loginErrorMessage(const AuthApiException('x')),
        contains('reach the server'),
      );
      expect(
        loginErrorMessage(const AuthApiException('x', statusCode: 429)),
        contains('Too many'),
      );
      expect(
        loginErrorMessage(const AuthApiException('x', statusCode: 503)),
        contains('server had a problem'),
      );
    });
  });

  group('app routing', () {
    testWidgets('follows the session through sign-in and logout', (
      tester,
    ) async {
      final states = StreamController<SessionState>.broadcast(sync: true);
      addTearDown(states.close);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            filesRepositoryProvider.overrideWithValue(SampleFilesRepository()),
            sessionStateProvider.overrideWith((ref) async* {
              yield const SessionState(phase: SessionPhase.restoring);
              yield* states.stream;
            }),
          ],
          child: const OmCryfioApp(),
        ),
      );
      await tester.pump();

      // Checking for a saved session.
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byType(ExpandingNavBar), findsNothing);

      states.add(const SessionState(phase: SessionPhase.signedOut));
      // Let the route change finish.
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(find.byType(ExpandingNavBar), findsNothing);

      await tester.tap(find.text('Log in'));
      // Let the route change finish.
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(LoginScreen), findsOneWidget);

      states.add(const SessionState(phase: SessionPhase.authenticated));
      // Let the route change finish.
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(LoginScreen), findsNothing);
      expect(find.byType(SearchField), findsOneWidget);

      states.add(const SessionState(phase: SessionPhase.signedOut));
      // Let the route change finish.
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(find.byType(ExpandingNavBar), findsNothing);
    });

    testWidgets('an unreachable server shows a retry screen', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [authGateProvider.overrideWithValue(AuthGate.unavailable)],
          child: const OmCryfioApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Cannot reach the server'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
    });
  });

  group('login screen', () {
    /// A real session whose server answers every request with [status].
    SessionService sessionRejectingWith(int status, {String? code}) {
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost'));
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) => handler.reject(
            DioException(
              requestOptions: options,
              response: Response<dynamic>(
                requestOptions: options,
                statusCode: status,
                data: {
                  'success': false,
                  'code': ?code,
                  'message': 'backend detail',
                },
              ),
              type: DioExceptionType.badResponse,
            ),
          ),
        ),
      );
      final api = AuthApi(dio);
      final service = SessionService(
        LoginFlow(api),
        FakeTokenStorage(null),
        api,
      );
      addTearDown(service.dispose);
      return service;
    }

    Future<void> pumpLogin(
      WidgetTester tester,
      SessionService service, {
      VoidCallback? onCreateAccount,
    }) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [sessionServiceProvider.overrideWithValue(service)],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: LoginScreen(onCreateAccount: onCreateAccount),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('has a headline, and no header, skip or Google login', (
      tester,
    ) async {
      await pumpLogin(tester, sessionRejectingWith(401));

      expect(find.text('OM-Cryfio'), findsNothing);
      expect(find.byIcon(Icons.lock_outline_rounded), findsNothing);
      expect(find.textContaining('Welcome'), findsOneWidget);
      expect(find.byTooltip('Back'), findsNothing);
      expect(find.text('Safe & Private'), findsNothing);
      expect(find.text('Skip'), findsNothing);
      expect(find.textContaining('Google'), findsNothing);
      expect(find.text('Or'), findsNothing);
      // No page step numbers.
      expect(find.textContaining(RegExp(r'\d+\s*/\s*\d+')), findsNothing);
    });

    testWidgets('Sign up opens the registration, Forgot password is soon', (
      tester,
    ) async {
      var signUps = 0;
      await pumpLogin(
        tester,
        sessionRejectingWith(401),
        onCreateAccount: () => signUps++,
      );

      await tester.ensureVisible(find.text('Sign up'));
      await tester.tap(find.text('Sign up'));
      expect(signUps, 1);

      await tester.tap(find.text('Forgot password?'));
      await tester.pump();
      expect(find.text('Coming soon'), findsOneWidget);
    });

    // Tests draw text with a wide stand-in font, so line breaks cannot be
    // checked here. These check what decides them on a real phone instead.
    for (final width in [360.0, 412.0]) {
      testWidgets('at ${width.toInt()} wide the headline gets the full width '
          'and the links are small', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 800);
        addTearDown(tester.view.reset);

        await pumpLogin(tester, sessionRejectingWith(401));

        // The headline can use the whole content width (the screen minus 24
        // padding on each side).
        final room = tester
            .renderObject<RenderBox>(find.textContaining('Welcome'))
            .constraints
            .maxWidth;
        expect(room, width - 48);

        // The two links are small enough to share one line.
        for (final link in ['Sign up', 'Forgot password?']) {
          final style = DefaultTextStyle.of(tester.element(find.text(link)))
              .style;
          expect(style.fontSize, lessThanOrEqualTo(13), reason: link);
        }
      });
    }

    for (final width in [320.0, 360.0, 800.0]) {
      for (final scale in [1.0, 1.3, 2.0]) {
        testWidgets('fits at ${width.toInt()} wide and ${scale}x text', (
          tester,
        ) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = Size(width, 700);
          addTearDown(tester.view.reset);
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

          await pumpLogin(tester, sessionRejectingWith(401));
          // An overflow would be reported as a test failure.
          await tester.ensureVisible(find.text('Sign up'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('asks for both fields before it calls the server', (
      tester,
    ) async {
      await pumpLogin(tester, sessionRejectingWith(401));

      await tester.tap(find.widgetWithText(FilledButton, 'Log in'));
      await tester.pumpAndSettle();

      expect(find.text('Enter your email.'), findsOneWidget);
      expect(find.text('Enter your password.'), findsOneWidget);
    });

    testWidgets(
      'a rejected login shows a plain message and clears the password',
      (tester) async {
        await pumpLogin(tester, sessionRejectingWith(401));

        await tester.enterText(find.byType(TextFormField).at(0), 'a@b.c');
        await tester.enterText(find.byType(TextFormField).at(1), 'secret');
        await tester.tap(find.widgetWithText(FilledButton, 'Log in'));
        await tester.pumpAndSettle();

        expect(
          find.text('The email or password is not correct.'),
          findsOneWidget,
        );
        expect(find.textContaining('backend detail'), findsNothing);
        final password = tester.widget<TextField>(find.byType(TextField).at(1));
        expect(password.controller!.text, isEmpty);
        // The button works again.
        expect(find.widgetWithText(FilledButton, 'Log in'), findsOneWidget);
      },
    );

    testWidgets('a suspended account is told so, not "wrong password"', (
      tester,
    ) async {
      await pumpLogin(
        tester,
        sessionRejectingWith(403, code: 'ACCOUNT_SUSPENDED'),
      );

      await tester.enterText(find.byType(TextFormField).at(0), 'a@b.c');
      await tester.enterText(find.byType(TextFormField).at(1), 'secret');
      await tester.tap(find.widgetWithText(FilledButton, 'Log in'));
      await tester.pumpAndSettle();

      expect(
        find.text('Your account is suspended. Contact support.'),
        findsOneWidget,
      );
      expect(find.text('The email or password is not correct.'), findsNothing);
    });

    testWidgets('the password can be shown and hidden', (tester) async {
      await pumpLogin(tester, sessionRejectingWith(401));

      TextField password() =>
          tester.widget<TextField>(find.byType(TextField).at(1));
      expect(password().obscureText, isTrue);

      await tester.tap(find.byTooltip('Show password'));
      await tester.pump();
      expect(password().obscureText, isFalse);
      expect(find.byTooltip('Hide password'), findsOneWidget);
    });
  });
}
