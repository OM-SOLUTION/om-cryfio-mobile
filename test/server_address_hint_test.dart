import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:om_cryfio/core/network/api_client.dart';
import 'package:om_cryfio/core/network/api_providers.dart';
import 'package:om_cryfio/features/auth/application/login_error_message.dart';
import 'package:om_cryfio/features/auth/data/datasources/auth_api.dart';
import 'package:om_cryfio/features/auth/presentation/server_address_hint.dart';
import 'package:om_cryfio/features/auth/presentation/session_status_screens.dart';
import 'package:om_cryfio/ui/theme/app_theme.dart';

void main() {
  const address = 'http://192.168.1.20:8080';

  Future<void> pump(WidgetTester tester, Widget child) => tester.pumpWidget(
    ProviderScope(
      overrides: [
        apiClientProvider.overrideWithValue(
          ApiClient(dio: Dio(BaseOptions(baseUrl: address))),
        ),
      ],
      child: MaterialApp(theme: AppTheme.light(), home: child),
    ),
  );

  testWidgets('in a debug build it says which server the app tried', (
    tester,
  ) async {
    await pump(tester, const Scaffold(body: ServerAddressHint()));

    expect(find.text('Debug: the app tried $address'), findsOneWidget);
  });

  testWidgets('in a release build it shows nothing', (tester) async {
    await pump(tester, const Scaffold(body: ServerAddressHint(show: false)));

    expect(find.textContaining(address), findsNothing);
  });

  testWidgets('the "cannot reach the server" screen shows it', (tester) async {
    await pump(tester, const ServerUnavailableScreen());

    expect(find.text('Cannot reach the server'), findsOneWidget);
    expect(find.textContaining(address), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });

  test('only a request nothing answered counts as unreachable', () {
    expect(
      isServerUnreachable(const AuthApiException('no answer')),
      isTrue,
    );
    expect(
      isServerUnreachable(
        const AuthApiException('refused', statusCode: 401),
      ),
      isFalse,
    );
    expect(isServerUnreachable(StateError('other')), isFalse);
  });
}
