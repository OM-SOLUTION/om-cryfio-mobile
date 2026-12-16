import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:om_cryfio/features/auth/presentation/register_screen.dart';
import 'package:om_cryfio/ui/theme/app_theme.dart';
import 'package:om_cryfio/ui/widgets/consent_checkbox.dart';

void main() {
  Future<void> pumpBox(
    WidgetTester tester, {
    bool value = false,
    ValueChanged<bool>? onChanged,
    VoidCallback? onTerms,
    VoidCallback? onPrivacy,
  }) {
    return tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: ConsentCheckbox(
            value: value,
            onChanged: onChanged,
            onTerms: onTerms ?? () {},
            onPrivacy: onPrivacy ?? () {},
          ),
        ),
      ),
    );
  }

  testWidgets('the box and the words toggle it, the links do not', (
    tester,
  ) async {
    final changes = <bool>[];
    await pumpBox(tester, onChanged: changes.add);

    await tester.tap(find.byType(Checkbox));
    await tester.tap(find.text('I agree to the '));
    expect(changes, [true, true]);

    var terms = 0;
    var privacy = 0;
    await pumpBox(
      tester,
      onChanged: changes.add,
      onTerms: () => terms++,
      onPrivacy: () => privacy++,
    );
    await tester.tap(find.text('Terms of Service'));
    await tester.tap(find.text('Privacy Policy'));
    expect(terms, 1);
    expect(privacy, 1);
    expect(changes.length, 2);
  });

  testWidgets('a screen reader hears a checkbox with its name and state', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpBox(tester, value: true, onChanged: (_) {});

    final node = tester.getSemantics(find.byType(Checkbox));
    expect(node.label, contains(ConsentCheckbox.semanticLabel));
    expect(node.flagsCollection.isChecked, ui.CheckedState.isTrue);
    handle.dispose();
  });

  testWidgets('disabled, nothing toggles', (tester) async {
    await pumpBox(tester);

    final box = tester.widget<Checkbox>(find.byType(Checkbox));
    expect(box.onChanged, isNull);
  });

  testWidgets('the register button waits for the tick', (tester) async {
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = const Size(1080, 2400);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.light(),
          home: RegisterScreen(onBackToLogin: () {}),
        ),
      ),
    );
    final button = find.widgetWithText(FilledButton, 'Continue');
    FilledButton current() => tester.widget<FilledButton>(button);

    expect(current().onPressed, isNull);

    await tester.ensureVisible(find.byType(Checkbox));
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    expect(current().onPressed, isNotNull);

    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    expect(current().onPressed, isNull);
  });

  testWidgets('a link says coming soon until the texts exist', (tester) async {
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = const Size(1080, 2400);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.light(),
          home: RegisterScreen(onBackToLogin: () {}),
        ),
      ),
    );

    await tester.ensureVisible(find.text('Terms of Service'));
    await tester.tap(find.text('Terms of Service'));
    await tester.pump();

    expect(find.text('Coming soon'), findsOneWidget);
  });
}
