import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:om_cryfio/app/system_bar_margins.dart';

void main() {
  /// The padding a widget below [SystemBarMargins] sees, when the system
  /// reports [system].
  Future<EdgeInsets> paddingSeen(
    WidgetTester tester, {
    required EdgeInsets system,
    double top = 36,
    double bottom = 40,
  }) async {
    late EdgeInsets seen;
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(padding: system, viewPadding: system),
        child: SystemBarMargins(
          top: top,
          bottom: bottom,
          child: Builder(
            builder: (context) {
              seen = MediaQuery.paddingOf(context);
              expect(MediaQuery.viewPaddingOf(context), seen);
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    return seen;
  }

  testWidgets('with the bars hidden the margins are kept', (tester) async {
    final seen = await paddingSeen(tester, system: EdgeInsets.zero);

    expect(seen.top, 36);
    expect(seen.bottom, 40);
  });

  testWidgets('a bigger real padding wins', (tester) async {
    final seen = await paddingSeen(
      tester,
      system: const EdgeInsets.fromLTRB(5, 48, 7, 60),
    );

    expect(seen, const EdgeInsets.fromLTRB(5, 48, 7, 60));
  });

  testWidgets('the sides are left as they are', (tester) async {
    final seen = await paddingSeen(
      tester,
      system: const EdgeInsets.only(left: 12, right: 9),
    );

    expect(seen.left, 12);
    expect(seen.right, 9);
  });

  testWidgets('no margins changes nothing', (tester) async {
    final seen = await paddingSeen(
      tester,
      system: EdgeInsets.zero,
      top: 0,
      bottom: 0,
    );

    expect(seen, EdgeInsets.zero);
  });
}
