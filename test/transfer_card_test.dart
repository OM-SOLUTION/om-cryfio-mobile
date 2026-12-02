import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:om_cryfio/features/files/presentation/transfer_banner.dart';
import 'package:om_cryfio/ui/theme/app_theme.dart';
import 'package:om_cryfio/ui/widgets/middle_ellipsis_text.dart';
import 'package:om_cryfio/ui/widgets/status_banner.dart';

void main() {
  Future<void> pump(
    WidgetTester tester,
    Widget card, {
    bool dark = false,
    double width = 400,
  }) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 800);
    addTearDown(tester.view.reset);
    return tester.pumpWidget(
      MaterialApp(
        theme: dark ? AppTheme.dark() : AppTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: card,
          ),
        ),
      ),
    );
  }

  Color backgroundOf(WidgetTester tester) =>
      (tester
                  .widget<DecoratedBox>(
                    find
                        .descendant(
                          of: find.byType(StatusBanner),
                          matching: find.byType(DecoratedBox),
                        )
                        .first,
                  )
                  .decoration
              as BoxDecoration)
          .color!;

  TransferCard working({double? progress = 0.4, VoidCallback? onDismiss}) =>
      TransferCard(
        name: 'Report.pdf',
        icon: Icons.cloud_upload_outlined,
        text: 'Sending 40%',
        working: true,
        progress: progress,
        failed: false,
        onDismiss: onDismiss,
      );

  for (final dark in [false, true]) {
    final label = dark ? 'dark' : 'light';
    final theme = dark ? AppTheme.dark() : AppTheme.light();

    group('in the $label theme', () {
      testWidgets('while working it is the blue banner with the phase icon and '
          'a bar in its accent color', (tester) async {
        await pump(tester, working(), dark: dark);

        final tone = StatusBanner.toneIn(theme, StatusKind.info);
        expect(backgroundOf(tester), tone.background);
        expect(find.byType(StatusBanner), findsOneWidget);
        expect(find.byIcon(Icons.cloud_upload_outlined), findsOneWidget);
        expect(find.text('Report.pdf'), findsOneWidget);
        expect(find.text('Sending 40%'), findsOneWidget);

        final bar = tester.widget<LinearProgressIndicator>(
          find.byType(LinearProgressIndicator),
        );
        expect(bar.value, 0.4);
        expect(bar.color, tone.accent);
        expect(bar.backgroundColor, tone.accent.withValues(alpha: 0.2));
        // No close button while it is going on.
        expect(find.byType(IconButton), findsNothing);
      });

      testWidgets('when done it is the green banner with a double check and '
          'a close button', (tester) async {
        var dismissed = 0;
        await pump(
          tester,
          TransferCard(
            name: 'Report.pdf',
            icon: Icons.cloud_upload_outlined,
            text: 'Uploaded',
            working: false,
            progress: null,
            failed: false,
            onDismiss: () => dismissed++,
          ),
          dark: dark,
        );

        expect(
          backgroundOf(tester),
          StatusBanner.toneIn(theme, StatusKind.success).background,
        );
        expect(find.byIcon(Icons.done_all), findsOneWidget);
        expect(find.byIcon(Icons.cloud_upload_outlined), findsNothing);
        expect(find.byType(LinearProgressIndicator), findsNothing);

        await tester.tap(find.byTooltip('Dismiss'));
        expect(dismissed, 1);
      });

      testWidgets('when it failed it is the red banner with the reason', (
        tester,
      ) async {
        await pump(
          tester,
          TransferCard(
            name: 'Report.pdf',
            icon: Icons.cloud_upload_outlined,
            text: 'Your storage is full. Free some space and try again.',
            working: false,
            progress: null,
            failed: true,
            onDismiss: () {},
          ),
          dark: dark,
        );

        expect(
          backgroundOf(tester),
          StatusBanner.toneIn(theme, StatusKind.error).background,
        );
        expect(find.byIcon(Icons.block), findsOneWidget);
        expect(find.textContaining('storage is full'), findsOneWidget);
        expect(find.byType(LinearProgressIndicator), findsNothing);
      });
    });
  }

  testWidgets('a bar with no known end moves instead of filling', (
    tester,
  ) async {
    await pump(tester, working(progress: null));

    expect(
      tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value,
      isNull,
    );
  });

  testWidgets('a long file name is shortened in the middle, keeping its '
      'extension, and nothing overflows', (tester) async {
    await pump(
      tester,
      TransferCard(
        name: 'A very long file name for the holiday pictures ' * 3 + '.jpg',
        icon: Icons.cloud_download_outlined,
        text: 'Downloading 10%',
        working: true,
        progress: 0.1,
        failed: false,
        onDismiss: null,
      ),
      width: 320,
    );

    expect(tester.takeException(), isNull);
    final title = tester.widget<MiddleEllipsisText>(
      find.byType(MiddleEllipsisText),
    );
    expect(title.text.endsWith('.jpg'), isTrue);
    expect(find.textContaining('…'), findsOneWidget);
  });

  testWidgets('it has the same shape as the other banners', (tester) async {
    await pump(tester, working());

    final box = tester.getRect(find.byType(StatusBanner));
    // A banner with a title, a message and a bar under them.
    expect(box.height, greaterThan(StatusBanner.tileSize + 20));
    final decoration =
        tester
                .widget<DecoratedBox>(
                  find
                      .descendant(
                        of: find.byType(StatusBanner),
                        matching: find.byType(DecoratedBox),
                      )
                      .first,
                )
                .decoration
            as BoxDecoration;
    expect(
      (decoration.borderRadius! as BorderRadius).topLeft.x,
      StatusBanner.radius,
    );
  });
}
