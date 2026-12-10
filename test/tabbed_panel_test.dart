import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:om_cryfio/ui/theme/app_theme.dart';
import 'package:om_cryfio/ui/widgets/pill_surface.dart';
import 'package:om_cryfio/ui/widgets/tabbed_panel.dart';

void main() {
  // A small phone, so large text makes the tabs wider than the screen.
  Future<void> pumpTabs(WidgetTester tester, {double textScale = 1}) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.reset);
    return tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: const DefaultTabController(
          length: 3,
          child: Scaffold(
            body: TabbedPanel(
              labels: ['All', 'Mentions', 'Archived'],
              children: [
                Text('page one'),
                Text('page two'),
                Text('page three'),
              ],
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('tapping a tab shows its page', (tester) async {
    await pumpTabs(tester);
    expect(find.text('page one'), findsOneWidget);

    await tester.tap(find.widgetWithText(Tab, 'Mentions'));
    await tester.pumpAndSettle();

    expect(find.text('page two'), findsOneWidget);
    expect(find.text('page one'), findsNothing);
  });

  testWidgets('hovering and holding a tab shade it without errors', (
    tester,
  ) async {
    await pumpTabs(tester);
    final tab = tester.getCenter(find.widgetWithText(Tab, 'Mentions'));

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tab);
    await tester.pump();
    await mouse.down(tab);
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.takeException(), isNull);

    await mouse.up();
    await tester.pumpAndSettle();
    expect(find.text('page two'), findsOneWidget);
  });

  testWidgets('there is no Material tab bar and so no underline', (
    tester,
  ) async {
    await pumpTabs(tester);
    expect(find.byType(TabBar), findsNothing);
  });

  testWidgets('the chosen tab is marked selected for screen readers', (
    tester,
  ) async {
    await pumpTabs(tester);
    final handle = tester.ensureSemantics();

    expect(
      tester.getSemantics(find.widgetWithText(Tab, 'All')),
      matchesSemantics(
        label: 'All',
        isSelected: true,
        hasSelectedState: true,
        isButton: true,
        hasTapAction: true,
        isFocusable: true,
        hasFocusAction: true,
      ),
    );
    handle.dispose();
  });

  testWidgets('large text scrolls the tabs instead of overflowing', (
    tester,
  ) async {
    await pumpTabs(tester, textScale: 2);
    expect(tester.takeException(), isNull);

    // The last tab is off screen; choosing it brings it into view.
    await tester.tap(find.widgetWithText(Tab, 'Mentions'));
    await tester.pumpAndSettle();
    final controller = DefaultTabController.of(
      tester.element(find.text('page two')),
    );
    controller.animateTo(2);
    await tester.pumpAndSettle();

    final first = tester.getRect(find.widgetWithText(Tab, 'All'));
    final last = tester.getRect(find.widgetWithText(Tab, 'Archived'));
    // Before choosing it the last tab was cut off; now it is in view.
    expect(first.left, lessThan(0));
    expect(last.right, lessThanOrEqualTo(320));
    expect(find.text('page three'), findsOneWidget);
  });

  test('the panel corner follows the corner rule around the search bar', () {
    expect(TabbedPanel.panelRadius, PillSurface.radius + AppSpacing.md);
  });
}
