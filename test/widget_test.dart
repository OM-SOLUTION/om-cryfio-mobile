import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:om_cryfio/ui/widgets/search_field.dart';
import 'package:om_cryfio/ui/widgets/breadcrumb_bar.dart';
import 'package:om_cryfio/features/files/application/files_providers.dart';
import 'package:om_cryfio/features/files/presentation/sample_file_items.dart';
import 'package:om_cryfio/app/app.dart';
import 'package:om_cryfio/features/auth/application/auth_gate.dart';
import 'package:om_cryfio/features/auth/application/logout_flow_providers.dart';
import 'package:om_cryfio/features/auth/application/session_service.dart';
import 'package:om_cryfio/features/settings/application/account_profile_providers.dart';
import 'package:om_cryfio/features/settings/domain/account_profile.dart';
import 'package:om_cryfio/ui/widgets/marquee_text.dart';
import 'package:om_cryfio/ui/widgets/expanding_nav_bar.dart';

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
          // Settings shows the profile; no backend here.
          accountProfileProvider.overrideWithValue(
            const AsyncData(
              AccountProfile(
                firstName: 'Sara',
                lastName: 'Idrissi',
                email: 'sara@example.com',
                usedBytes: 1000,
                quotaBytes: 5000,
              ),
            ),
          ),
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
    of: find.byType(ExpandingNavBar),
    matching: find.byIcon(icon),
  );

  Future<void> openTab(WidgetTester tester, IconData icon) async {
    await tester.tap(navIcon(icon));
    await tester.pumpAndSettle();
  }

  testWidgets('app starts on the file browser', (tester) async {
    await pumpApp(tester);

    // The top level has no trail, just the search bar.
    expect(find.byType(SearchField), findsOneWidget);
    expect(find.byType(BreadcrumbBar), findsNothing);
    expect(find.byType(ExpandingNavBar), findsOneWidget);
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
    // The top level has no trail, just the search bar.
    expect(find.byType(SearchField), findsOneWidget);
    expect(find.byType(BreadcrumbBar), findsNothing);
  });

  testWidgets('the Add button and the end of the list clear the bottom bar', (
    tester,
  ) async {
    await pumpApp(tester);
    final barTop = tester.getTopLeft(find.byType(ExpandingNavBar)).dy;
    final bar = tester.getRect(find.byType(ExpandingNavBar));
    // The bar's top is the floating container's top.
    final pillsTop = bar.top;

    // The button floats above the bar, not behind it.
    expect(
      tester.getBottomLeft(find.byTooltip('Add')).dy,
      lessThanOrEqualTo(pillsTop),
    );
    expect(barTop, lessThan(tester.view.physicalSize.height));

    // At the end of the list, the last row is above the bar too.
    await tester.drag(find.byType(ListView).first, const Offset(0, -20000));
    await tester.pumpAndSettle();
    final lastRow = find.byType(Card).last;
    expect(tester.getBottomLeft(lastRow).dy, lessThanOrEqualTo(bar.top));
  });

  Future<void> tapLogOut(WidgetTester tester) async {
    await openTab(tester, Icons.settings_outlined);
    await tester.scrollUntilVisible(find.text('Log out'), 200);
    // The list runs under the bottom bar: scroll to its end so the row is
    // clear of it.
    await tester.drag(find.byType(ListView).last, const Offset(0, -600));
    await tester.pumpAndSettle();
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
