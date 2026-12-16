import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:om_cryfio/ui/theme/app_theme.dart';
import 'package:om_cryfio/ui/widgets/app_toast.dart';
import 'package:om_cryfio/ui/widgets/status_banner.dart';

void main() {
  tearDown(AppToast.reset);

  Future<void> pumpHost(WidgetTester tester, {double inset = 0}) {
    return tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        builder: (context, child) => ToastHost(child: child!),
        home: ToastInset(
          inset: inset,
          child: const Scaffold(body: Text('page')),
        ),
      ),
    );
  }

  testWidgets('slides up above the inset, and leaves by itself', (
    tester,
  ) async {
    await pumpHost(tester, inset: 150);
    var closed = 0;
    AppToast.show('Saved', onClosed: () => closed++);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final rect = tester.getRect(find.byType(StatusBanner));
    final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
    expect(screen.height - rect.bottom, ToastLayout.margin + 150);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('Saved'), findsNothing);
    expect(closed, 1);
  });

  testWidgets('a swipe throws it away', (tester) async {
    await pumpHost(tester);
    var closed = 0;
    AppToast.show(
      'Wrong password',
      kind: StatusKind.error,
      onClosed: () => closed++,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await tester.fling(find.text('Wrong password'), const Offset(600, 0), 2000);
    await tester.pumpAndSettle();

    expect(find.text('Wrong password'), findsNothing);
    expect(closed, 1);
  });

  testWidgets('a new toast replaces the old one', (tester) async {
    await pumpHost(tester);
    AppToast.show('first');
    await tester.pump(const Duration(milliseconds: 400));
    AppToast.show('second');
    await tester.pumpAndSettle(const Duration(milliseconds: 100));

    expect(find.text('first'), findsNothing);
    expect(find.text('second'), findsOneWidget);
  });
}
