import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:om_cryfio/features/files/application/files_providers.dart';
import 'package:om_cryfio/features/files/presentation/sample_file_items.dart';
import 'package:om_cryfio/app/app.dart';
import 'package:om_cryfio/features/auth/application/auth_gate.dart';
import 'package:om_cryfio/features/settings/application/account_profile_providers.dart';
import 'package:om_cryfio/features/settings/domain/account_profile.dart';
import 'package:om_cryfio/features/settings/presentation/profile_screen.dart';
import 'package:om_cryfio/ui/storage_size.dart';
import 'package:om_cryfio/ui/theme/app_theme.dart';
import 'package:om_cryfio/ui/widgets/marquee_text.dart';
import 'package:om_cryfio/ui/widgets/expanding_nav_bar.dart';

void main() {
  setUpAll(() => MarqueeText.enabled = false);

  const withUsername = AccountProfile(
    firstName: 'Amina',
    lastName: 'Rahal',
    username: 'amina_r',
    email: 'amina@example.com',
    usedBytes: 1000000000,
    quotaBytes: 4000000000,
  );
  const withoutUsername = AccountProfile(
    firstName: 'Amina',
    lastName: 'Rahal',
    email: 'amina@example.com',
    usedBytes: 0,
    quotaBytes: 5000000000,
  );

  group('formatStorageSize', () {
    test('uses decimal units and one decimal under 10', () {
      expect(formatStorageSize(0), '0 B');
      expect(formatStorageSize(999), '999 B');
      expect(formatStorageSize(1000), '1.0 KB');
      expect(formatStorageSize(350000), '350 KB');
      expect(formatStorageSize(9900000), '9.9 MB');
      expect(formatStorageSize(12000000), '12 MB');
      expect(formatStorageSize(2400000000), '2.4 GB');
      expect(formatStorageSize(5000000000), '5.0 GB');
    });

    test('never says 1000 of a unit', () {
      expect(formatStorageSize(999600), '1.0 MB');
    });

    test('a negative amount is zero', () {
      expect(formatStorageSize(-5), '0 B');
    });
  });

  group('AccountProfile', () {
    test('writes the full name and the used fraction', () {
      expect(withUsername.fullName, 'Amina Rahal');
      expect(withUsername.usedFraction, 0.25);
    });

    test('the fraction stays between 0 and 1', () {
      const over = AccountProfile(
        firstName: 'A',
        lastName: 'B',
        email: 'a@b.co',
        usedBytes: 9,
        quotaBytes: 4,
      );
      const none = AccountProfile(
        firstName: 'A',
        lastName: 'B',
        email: 'a@b.co',
        usedBytes: 9,
        quotaBytes: 0,
      );
      expect(over.usedFraction, 1);
      expect(none.usedFraction, 0);
    });
  });

  Future<void> pumpProfile(
    WidgetTester tester,
    AccountProfile profile, {
    Size size = const Size(800, 1600),
  }) {
    // Tall, so the whole list is built (a list builds only what is on screen).
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    return tester.pumpWidget(
      ProviderScope(
        overrides: [accountProfileProvider.overrideWithValue(profile)],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const ProfileScreen(),
        ),
      ),
    );
  }

  testWidgets('the profile shows the name, username, email and storage', (
    tester,
  ) async {
    await pumpProfile(tester, withUsername);

    expect(find.text('Amina Rahal'), findsWidgets);
    expect(find.text('@amina_r'), findsOneWidget);
    expect(find.text('amina_r'), findsOneWidget);
    expect(find.text('amina@example.com'), findsOneWidget);
    expect(find.text('1.0 GB of 4.0 GB used'), findsOneWidget);
  });

  testWidgets('no username says "Not set" and shows no @name', (tester) async {
    await pumpProfile(tester, withoutUsername);

    expect(find.text('Not set'), findsOneWidget);
    expect(find.textContaining('@'), findsOneWidget); // only the email
    expect(find.text('amina@example.com'), findsOneWidget);
  });

  testWidgets('the email cannot be edited, the name and username show Coming '
      'soon', (tester) async {
    await pumpProfile(tester, withUsername);

    // Two edit icons: name and username, not the email.
    expect(find.byIcon(Icons.edit_outlined), findsNWidgets(2));
    await tester.tap(find.text('Name'));
    await tester.pump();
    expect(find.textContaining('Coming soon'), findsOneWidget);
  });

  testWidgets('fits a narrow screen with large text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await pumpProfile(
      tester,
      const AccountProfile(
        firstName: 'A very long first name indeed',
        lastName: 'and an even longer last name than that',
        username: 'a_very_long_username_of_thirty_c',
        email: 'a.very.long.email.address@a-long-domain.example.com',
        usedBytes: 3,
        quotaBytes: 4,
      ),
      size: const Size(320, 1600),
    );

    expect(tester.takeException(), isNull);
  });

  testWidgets('Settings opens the profile from its header', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 1600);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authGateProvider.overrideWithValue(AuthGate.signedIn),
          filesRepositoryProvider.overrideWithValue(SampleFilesRepository()),
          accountProfileProvider.overrideWithValue(withUsername),
        ],
        child: const OmCryfioApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.descendant(
        of: find.byType(ExpandingNavBar),
        matching: find.byIcon(Icons.settings_outlined),
      ),
    );
    await tester.pumpAndSettle();

    // The header shows who is signed in, and the storage line is the same.
    expect(find.text('Amina Rahal'), findsOneWidget);
    expect(find.text('amina@example.com'), findsOneWidget);
    expect(find.text('1.0 GB of 4.0 GB used'), findsOneWidget);

    await tester.tap(find.text('Amina Rahal'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(AppBar, 'Profile'), findsOneWidget);
    expect(find.text('@amina_r'), findsOneWidget);
  });
}
