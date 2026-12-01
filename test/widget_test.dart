import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:om_cryfio/features/files/application/files_providers.dart';
import 'package:om_cryfio/features/files/presentation/sample_file_items.dart';
import 'package:om_cryfio/app/app.dart';
import 'package:om_cryfio/features/auth/application/auth_gate.dart';
import 'package:om_cryfio/features/auth/application/logout_flow_providers.dart';
import 'package:om_cryfio/features/auth/application/session_service.dart';
import 'package:om_cryfio/ui/widgets/marquee_text.dart';

void main() {
  // The scrolling text never stops, which would keep the screen from settling.
  setUpAll(() => MarqueeText.enabled = false);

  var logoutCalls = 0;

  setUp(() => logoutCalls = 0);

  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authGateProvider.overrideWithValue(AuthGate.signedIn),
          filesRepositoryProvider.overrideWithValue(SampleFilesRepository()),
          logoutFlowProvider.overrideWithValue(() async {
            logoutCalls++;
            return const LogoutResult(
              remoteAttempted: true,
              remoteRevoked: true,
              localTokenDeleted: true,
              markerRecorded: true,
              markerCleared: true,
            );
          }),
        ],
        child: const OmCryfioApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  // Tab icons also appear inside screens, so look only in the navigation bar.
  Finder navIcon(IconData icon) => find.descendant(
    of: find.byType(NavigationBar),
    matching: find.byIcon(icon),
  );

  Future<void> openTab(WidgetTester tester, IconData icon) async {
    await tester.tap(navIcon(icon));
    await tester.pumpAndSettle();
  }

  testWidgets('app starts on the file browser', (tester) async {
    await pumpApp(tester);

    expect(find.widgetWithText(AppBar, 'My files'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets('bottom navigation switches between tabs', (tester) async {
    await pumpApp(tester);

    await openTab(tester, Icons.people_outline);
    expect(find.widgetWithText(AppBar, 'Shared'), findsOneWidget);
    expect(find.text('With me'), findsOneWidget);

    await openTab(tester, Icons.notifications_outlined);
    expect(find.widgetWithText(AppBar, 'Notifications'), findsOneWidget);

    await openTab(tester, Icons.settings_outlined);
    expect(find.widgetWithText(AppBar, 'Settings'), findsOneWidget);

    await openTab(tester, Icons.folder_outlined);
    expect(find.widgetWithText(AppBar, 'My files'), findsOneWidget);
  });

  Future<void> tapLogOut(WidgetTester tester) async {
    await openTab(tester, Icons.settings_outlined);
    await tester.scrollUntilVisible(find.text('Log out'), 200);
    await tester.tap(find.text('Log out'));
    await tester.pumpAndSettle();
  }

  testWidgets('log out asks first and does nothing on cancel', (tester) async {
    await pumpApp(tester);
    await tapLogOut(tester);

    expect(find.text('Log out?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(logoutCalls, 0);
    expect(find.text('Log out?'), findsNothing);
  });

  testWidgets('log out runs the logout flow once when confirmed', (
    tester,
  ) async {
    await pumpApp(tester);
    await tapLogOut(tester);

    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, 'Log out'),
      ),
    );
    await tester.pumpAndSettle();

    expect(logoutCalls, 1);
  });
}
