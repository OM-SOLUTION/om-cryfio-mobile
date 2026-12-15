import 'dart:io';

import 'package:dio/dio.dart';
import 'package:om_cryfio/features/auth/application/registration_flow.dart';
import 'package:om_cryfio/features/auth/data/datasources/registration_api.dart';

/// Creates an account against a real backend, the same three steps as the
/// app's register screen, for testing the app with it afterwards.
///
/// ```powershell
/// dart run -DAPI_BASE_URL=https://api.omcryfio.online bin/backend_registration_demo.dart
/// ```
///
/// Production is invite-only: type the invite code when asked, or pass it
/// with `-DREGISTRATION_INVITE_CODE=<code>`. The email code arrives by mail
/// (production) or in the backend's log (a local `dev` backend).
const baseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'http://localhost:8080',
);
const definedInviteCode = String.fromEnvironment('REGISTRATION_INVITE_CODE');

Future<void> main() async {
  final dio = Dio(
    BaseOptions(
      baseUrl: baseUrl,
      headers: {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 30),
      sendTimeout: const Duration(seconds: 30),
    ),
  );

  final flow = RegistrationFlow(RegistrationApi(dio));

  stdout.writeln('========== REGISTRATION TEST ==========');
  stdout.writeln('Backend: $baseUrl');
  stdout.writeln('Use a disposable test account with an inbox you can read.\n');

  try {
    final email = ask('Email');
    final firstName = ask('First name');
    final lastName = ask('Last name');
    final username = ask('Username (optional)', optional: true);
    final inviteCode = definedInviteCode.isNotEmpty
        ? definedInviteCode
        : ask(
            'Invite code (empty if the server is not invite-only)',
            optional: true,
          );

    stdout.writeln('\n1. Creating pending registration...');

    final pending = await flow.startRegistration(
      email: email,
      firstName: firstName,
      lastName: lastName,
      username: username,
      inviteCode: inviteCode,
    );

    stdout.writeln('Account ID: ${pending.accountId}');
    stdout.writeln('Status: ${pending.status}');

    stdout.writeln('\n2. Check ${pending.email} for the email code.');
    final code = ask('Email verification code');

    final verified = await flow.verifyEmail(
      accountId: pending.accountId,
      code: code,
    );

    stdout.writeln('Email verified. Status: ${verified.status}');

    stdout.writeln(
      '\n3. Choose the password (at least 10 characters, not shown).',
    );
    final password = askSecret('Password');
    if (password.length < 10) {
      throw StateError('The password needs at least 10 characters.');
    }
    if (askSecret('Repeat password') != password) {
      throw StateError('The two passwords differ.');
    }

    stdout.writeln('Creating the keys (Argon2id, this takes a while)...');
    final completed = await flow.completeRegistration(
      verified: verified,
      password: password,
    );

    stdout.writeln('\n========== BACKEND RESPONSE ==========');
    stdout.writeln('Account ID: ${completed.accountId}');
    stdout.writeln('Status: ${completed.status}');
    stdout.writeln('Activated at: ${completed.activatedAt}');
    stdout.writeln(
      '\nLog in with it in the app, or run the live test on a phone:',
    );
    stdout.writeln(
      'flutter test integration_test/files_live_test.dart '
      '--dart-define=API_BASE_URL=$baseUrl '
      '--dart-define=CRYFIO_TEST_EMAIL=$email '
      '--dart-define=CRYFIO_TEST_PASSWORD=<password>',
    );
  } on RegistrationApiException catch (error) {
    stdout.writeln('\nRegistration API error: ${error.message}');
  } catch (error) {
    stdout.writeln('\nRegistration test failed: $error');
  } finally {
    dio.close();
  }
}

String ask(String label, {bool optional = false}) {
  stdout.write('$label: ');
  final value = stdin.readLineSync()?.trim() ?? '';

  if (value.isEmpty && !optional) {
    throw StateError('$label cannot be empty.');
  }
  return value;
}

/// Reads a line without showing it, where the terminal allows that.
String askSecret(String label) {
  stdout.write('$label: ');
  var hidden = false;
  try {
    if (stdin.hasTerminal) {
      stdin.echoMode = false;
      hidden = true;
    }
  } on StdinException {
    // Not a console: the text is shown.
  }
  try {
    return stdin.readLineSync() ?? '';
  } finally {
    if (hidden) {
      stdin.echoMode = true;
      stdout.writeln();
    }
  }
}
