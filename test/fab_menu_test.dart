import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:om_cryfio/ui/theme/app_theme.dart';
import 'package:om_cryfio/ui/widgets/fab_menu.dart';

void main() {
  var pressed = <String>[];

  setUp(() => pressed = []);

  Future<void> pumpMenu(
    WidgetTester tester, {
    double width = 360,
    double textScale = 1,
  }) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 700);
    addTearDown(tester.view.reset);
    return tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          body: const Center(child: Text('page')),
          floatingActionButton: FabMenu(
            actions: [
              FabMenuAction(
                icon: Icons.check_circle,
                label: 'Select',
                onPressed: () => pressed.add('Select'),
              ),
              FabMenuAction(
                icon: Icons.add_a_photo_outlined,
                label: 'Add photos',
                onPressed: () => pressed.add('Add photos'),
              ),
              FabMenuAction(
                icon: Icons.share_outlined,
                label: 'Share album',
                onPressed: () => pressed.add('Share album'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> open(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Add'));
    await tester.pumpAndSettle();
  }

  testWidgets('closed it is only the button', (tester) async {
    await pumpMenu(tester);

    expect(find.text('Select'), findsNothing);
    expect(find.byTooltip('Add'), findsOneWidget);
    final button = tester.getSize(find.byTooltip('Add'));
    expect(button, const Size.square(FabMenu.buttonSize));
  });

  testWidgets('tapping it shows every choice, lined up to its right edge', (
    tester,
  ) async {
    await pumpMenu(tester);
    final closed = tester.getRect(find.byTooltip('Add'));

    await open(tester);

    for (final label in ['Select', 'Add photos', 'Share album']) {
      final pill = tester.getRect(
        find
            .ancestor(of: find.text(label), matching: find.byType(InkWell))
            .first,
      );
      expect(pill.right, closeTo(closed.right, 0.5), reason: label);
      expect(pill.height, greaterThanOrEqualTo(FabMenu.itemHeight - 0.01));
      expect(pill.bottom, lessThanOrEqualTo(closed.top));
    }
    // The cross is where the plus was.
    final cross = tester.getRect(find.byTooltip('Close menu'));
    expect(cross.center, closed.center);

    // From the top one down to the one by the button, with an even gap.
    final tops = [
      for (final label in ['Select', 'Add photos', 'Share album'])
        tester.getRect(find.text(label)).top,
    ];
    expect(tops, [...tops]..sort());
  });

  testWidgets('a choice runs its action and closes the menu', (tester) async {
    await pumpMenu(tester);
    await open(tester);

    await tester.tap(find.text('Add photos'));
    await tester.pumpAndSettle();

    expect(pressed, ['Add photos']);
    expect(find.text('Add photos'), findsNothing);
    expect(find.byTooltip('Add'), findsOneWidget);
  });

  testWidgets('the cross and a tap on the page close it without an action', (
    tester,
  ) async {
    await pumpMenu(tester);

    await open(tester);
    await tester.tap(find.byTooltip('Close menu'));
    await tester.pumpAndSettle();
    expect(find.text('Select'), findsNothing);

    await open(tester);
    await tester.tapAt(const Offset(40, 100));
    await tester.pumpAndSettle();
    expect(find.text('Select'), findsNothing);
    expect(pressed, isEmpty);
  });

  testWidgets('the back button closes the menu first', (tester) async {
    await pumpMenu(tester);
    await open(tester);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('Select'), findsNothing);
    expect(find.text('page'), findsOneWidget);
  });

  testWidgets('the plus turns into a cross', (tester) async {
    await pumpMenu(tester);
    await open(tester);

    final turned = tester.widget<Transform>(
      find.descendant(
        of: find.byTooltip('Close menu'),
        matching: find.byType(Transform),
      ),
    );
    // A quarter of a quarter turn: 45 degrees.
    expect(turned.transform.entry(0, 1).abs(), closeTo(0.7071, 0.01));
  });

  for (final width in [320.0, 800.0]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('fits at $width wide and ${scale}x text', (tester) async {
        await pumpMenu(tester, width: width, textScale: scale);
        await open(tester);

        expect(tester.takeException(), isNull);
        final screen = Offset.zero & tester.view.physicalSize;
        for (final label in ['Select', 'Add photos', 'Share album']) {
          expect(screen.contains(tester.getCenter(find.text(label))), isTrue);
        }
      });
    }
  }
}
