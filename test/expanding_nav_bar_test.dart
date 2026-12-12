import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:om_cryfio/ui/theme/app_theme.dart';
import 'package:om_cryfio/ui/widgets/expanding_nav_bar.dart';

void main() {
  const items = [
    NavBarItem(
      icon: Icons.folder_outlined,
      selectedIcon: Icons.folder,
      label: 'Files',
    ),
    NavBarItem(
      icon: Icons.people_outline,
      selectedIcon: Icons.people,
      label: 'Shared',
    ),
    NavBarItem(
      icon: Icons.notifications_outlined,
      selectedIcon: Icons.notifications,
      label: 'Notifications',
      badgeCount: 3,
    ),
    NavBarItem(
      icon: Icons.settings_outlined,
      selectedIcon: Icons.settings,
      label: 'Settings',
    ),
  ];

  Future<ValueNotifier<int>> pumpBar(
    WidgetTester tester, {
    double width = 360,
    double textScale = 1,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 640);
    addTearDown(tester.view.reset);
    final selected = ValueNotifier(0);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          bottomNavigationBar: ValueListenableBuilder<int>(
            valueListenable: selected,
            builder: (context, index, _) => ExpandingNavBar(
              items: items,
              selectedIndex: index,
              onSelected: (i) => selected.value = i,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return selected;
  }

  // How much of the label shows: a closed place's label is cut to nothing.
  double labelWidth(WidgetTester tester, String label) => tester
      .getSize(
        find
            .ancestor(of: find.text(label), matching: find.byType(ClipRect))
            .first,
      )
      .width;

  testWidgets('only the chosen place shows its name', (tester) async {
    await pumpBar(tester);

    expect(labelWidth(tester, 'Files'), greaterThan(20));
    for (final other in ['Shared', 'Notifications', 'Settings']) {
      expect(labelWidth(tester, other), lessThan(1), reason: other);
    }
    // The chosen place shows its filled icon, the others the outlined ones.
    expect(find.byIcon(Icons.folder), findsOneWidget);
    expect(find.byIcon(Icons.people_outline), findsOneWidget);
  });

  testWidgets('tapping a place opens it and closes the old one', (
    tester,
  ) async {
    final selected = await pumpBar(tester);

    await tester.tap(find.byIcon(Icons.notifications_outlined));
    await tester.pumpAndSettle();

    expect(selected.value, 2);
    expect(labelWidth(tester, 'Notifications'), greaterThan(20));
    expect(labelWidth(tester, 'Files'), lessThan(1));
    expect(find.byIcon(Icons.folder_outlined), findsOneWidget);
  });

  testWidgets('the open pill is the same distance from every edge', (
    tester,
  ) async {
    await pumpBar(tester);
    final bar = tester.getRect(find.byType(ExpandingNavBar));
    final pill = tester.getRect(
      find
          .ancestor(
            of: find.byIcon(Icons.folder),
            matching: find.byType(Container),
          )
          .first,
    );

    // The container floats [margin] from the screen's side and bottom, and the
    // pill is [gap] inside it on every side; the bar's top is the container's.
    expect(pill.left - bar.left, ExpandingNavBar.margin + ExpandingNavBar.gap);
    expect(pill.top - bar.top, ExpandingNavBar.gap);
    expect(
      bar.bottom - pill.bottom,
      ExpandingNavBar.gap + ExpandingNavBar.margin,
    );
    expect(pill.height, ExpandingNavBar.itemHeight);
    expect(bar.height, ExpandingNavBar.height);
    expect(bar.bottom, tester.view.physicalSize.height);
  });

  testWidgets('the fade goes from the page color to the same color clear', (
    tester,
  ) async {
    await pumpBar(tester);
    final scheme = Theme.of(tester.element(find.byType(ExpandingNavBar)))
        .colorScheme;
    final box = tester.widget<DecoratedBox>(
      find
          .descendant(
            of: find.byType(ExpandingNavBar),
            matching: find.byType(DecoratedBox),
          )
          .first,
    );
    final gradient =
        (box.decoration as BoxDecoration).gradient! as LinearGradient;

    // Starts at the bottom edge, solid, and ends at the top, clear but still
    // the page's own color (not transparent black, which would look grey).
    expect(gradient.begin, Alignment.bottomCenter);
    expect(gradient.end, Alignment.topCenter);
    expect(gradient.colors.first, scheme.surface);
    expect(gradient.colors.last.a, 0);
    expect(gradient.colors.last.r, scheme.surface.r);
    expect(gradient.colors.last.g, scheme.surface.g);
    expect(gradient.colors.last.b, scheme.surface.b);
  });

  testWidgets('the pill has the same padding left and right of its content', (
    tester,
  ) async {
    await pumpBar(tester);
    final pill = tester.getRect(
      find
          .ancestor(
            of: find.byIcon(Icons.folder),
            matching: find.byType(Container),
          )
          .first,
    );
    final icon = tester.getRect(find.byIcon(Icons.folder));
    final text = tester.getRect(find.text('Files'));

    // Every open pill is as wide as the longest label needs, so a shorter one
    // is centered in it, with at least [pillPadding] on each side.
    expect(icon.left - pill.left, closeTo(pill.right - text.right, 0.5));
    expect(
      icon.left - pill.left,
      greaterThanOrEqualTo(ExpandingNavBar.pillPadding - 0.5),
    );
  });

  testWidgets('the closed icons are spread evenly in the room left', (
    tester,
  ) async {
    await pumpBar(tester);
    final centers = [
      for (final icon in [
        Icons.people_outline,
        Icons.notifications_outlined,
        Icons.settings_outlined,
      ])
        tester.getCenter(find.byIcon(icon)).dx,
    ];

    expect(centers[1] - centers[0], closeTo(centers[2] - centers[1], 0.5));
  });

  for (final width in [320.0, 360.0, 800.0]) {
    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('every place fits at $width wide and ${scale}x text', (
        tester,
      ) async {
        final selected = await pumpBar(tester, width: width, textScale: scale);
        for (var i = 0; i < items.length; i++) {
          selected.value = i;
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          for (final item in items) {
            final icon = find.byIcon(
              item == items[i] ? item.selectedIcon : item.icon,
            );
            expect(
              tester.getCenter(icon).dx,
              inInclusiveRange(0, width),
              reason: item.label,
            );
          }
        }
      });
    }
  }

  testWidgets('quick taps one after another do not break the bar', (
    tester,
  ) async {
    final selected = await pumpBar(tester);

    selected.value = 2;
    await tester.pump(const Duration(milliseconds: 100));
    selected.value = 3;
    await tester.pump(const Duration(milliseconds: 60));
    selected.value = 1;
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(labelWidth(tester, 'Shared'), greaterThan(20));
    expect(labelWidth(tester, 'Settings'), lessThan(1));
  });
}
