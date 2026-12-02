import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:om_cryfio/ui/theme/app_theme.dart';
import 'package:om_cryfio/ui/theme/status_tones.dart';
import 'package:om_cryfio/ui/widgets/middle_ellipsis_text.dart';
import 'package:om_cryfio/ui/widgets/status_banner.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final lighter = la > lb ? la : lb;
  final darker = la > lb ? lb : la;
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  Future<void> pump(
    WidgetTester tester,
    Widget banner, {
    bool dark = false,
    double width = 400,
    double textScale = 1,
  }) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 800);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    return tester.pumpWidget(
      MaterialApp(
        theme: dark ? AppTheme.dark() : AppTheme.light(),
        home: Scaffold(
          // A scroll view gives the banner unbounded height, as in a form or
          // a list; a bounded height would stretch it or make long text
          // overflow.
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: banner,
          ),
        ),
      ),
    );
  }

  Finder tile() => find.byWidgetPredicate(
    (w) =>
        w is SizedBox &&
        w.width == StatusBanner.tileSize &&
        w.height == StatusBanner.tileSize,
  );

  group('the five kinds', () {
    const icons = {
      StatusKind.neutral: Icons.info_outline,
      StatusKind.info: Icons.notifications_off_outlined,
      StatusKind.success: Icons.done_all,
      StatusKind.warning: Icons.warning_amber_rounded,
      StatusKind.error: Icons.block,
    };

    for (final dark in [false, true]) {
      for (final kind in StatusKind.values) {
        testWidgets(
          '${kind.name} in the ${dark ? 'dark' : 'light'} theme has its icon '
          'and its own colors',
          (tester) async {
            await pump(
              tester,
              StatusBanner(kind: kind, title: 'A title', message: 'Some words'),
              dark: dark,
            );

            expect(find.byIcon(icons[kind]!), findsOneWidget);
            expect(find.text('A title'), findsOneWidget);
            expect(find.text('Some words'), findsOneWidget);

            final theme = dark ? AppTheme.dark() : AppTheme.light();
            final tone = StatusBanner.toneIn(theme, kind);
            final background =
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
            expect(background.color, tone.background);
            final icon = tester.widget<Icon>(find.byIcon(icons[kind]!));
            expect(icon.color, tone.accent);
          },
        );
      }
    }

    test('every kind has a different color from the others, per theme', () {
      for (final tones in [StatusTones.light, StatusTones.dark]) {
        final backgrounds = {
          tones.neutral.background,
          tones.info.background,
          tones.success.background,
          tones.warning.background,
          tones.error.background,
        };
        expect(backgrounds, hasLength(5));
        final accents = {
          tones.neutral.accent,
          tones.info.accent,
          tones.success.accent,
          tones.warning.accent,
          tones.error.accent,
        };
        expect(accents, hasLength(5));
      }
    });

    test('dark backgrounds are dark and light ones are light', () {
      for (final tone in [
        StatusTones.light.neutral,
        StatusTones.light.info,
        StatusTones.light.success,
        StatusTones.light.warning,
        StatusTones.light.error,
      ]) {
        expect(tone.background.computeLuminance(), greaterThan(0.7));
      }
      for (final tone in [
        StatusTones.dark.neutral,
        StatusTones.dark.info,
        StatusTones.dark.success,
        StatusTones.dark.warning,
        StatusTones.dark.error,
      ]) {
        expect(tone.background.computeLuminance(), lessThan(0.05));
      }
    });
  });

  group('contrast', () {
    for (final dark in [false, true]) {
      final theme = dark ? AppTheme.dark() : AppTheme.light();
      final strong = theme.colorScheme.onSurface;
      for (final kind in StatusKind.values) {
        test('${kind.name}, ${dark ? 'dark' : 'light'}: text reads (4.5:1), '
            'icon and cross show (3:1)', () {
          final tone = StatusBanner.toneIn(theme, kind);
          expect(_contrast(strong, tone.background), greaterThanOrEqualTo(4.5));
          expect(
            _contrast(tone.description, tone.background),
            greaterThanOrEqualTo(4.5),
          );
          expect(_contrast(tone.accent, tone.tile), greaterThanOrEqualTo(3));
          expect(
            _contrast(tone.accent, tone.background),
            greaterThanOrEqualTo(3),
          );
          expect(
            _contrast(tone.close, tone.background),
            greaterThanOrEqualTo(3),
          );
        });
      }
    }
  });

  group('text', () {
    testWidgets('with a title, the message is the quieter second line', (
      tester,
    ) async {
      await pump(
        tester,
        const StatusBanner(
          kind: StatusKind.success,
          title: 'Saved',
          message: 'All changes are saved.',
        ),
      );

      final tone = StatusBanner.toneIn(AppTheme.light(), StatusKind.success);
      final title = tester.widget<Text>(find.text('Saved'));
      final message = tester.widget<Text>(find.text('All changes are saved.'));
      expect(title.style?.fontWeight, FontWeight.w700);
      expect(message.style?.color, tone.description);
      // The title is above the message.
      expect(
        tester.getRect(find.text('Saved')).bottom,
        lessThanOrEqualTo(
          tester.getRect(find.text('All changes are saved.')).top,
        ),
      );
    });

    testWidgets('with no title, the message is the strong text', (
      tester,
    ) async {
      await pump(tester, const StatusBanner(message: 'Only a message.'));

      final message = tester.widget<Text>(find.text('Only a message.'));
      expect(message.style?.color, AppTheme.light().colorScheme.onSurface);
    });

    testWidgets('a long message wraps and the icon stays centered beside it', (
      tester,
    ) async {
      await pump(
        tester,
        StatusBanner(
          kind: StatusKind.error,
          title: 'Could not send',
          message:
              'The connection was lost while the file was being sent. ' * 3,
        ),
        width: 320,
      );

      expect(tester.takeException(), isNull);
      final banner = tester.getRect(find.byType(StatusBanner));
      expect(banner.height, greaterThan(100));
      final tileBox = tester.getRect(tile());
      expect(
        tileBox.top - banner.top,
        closeTo(banner.bottom - tileBox.bottom, 0.5),
      );
    });
  });

  group('icon, footer and file-name title', () {
    testWidgets('another icon replaces the kind\'s own', (tester) async {
      await pump(
        tester,
        const StatusBanner(
          kind: StatusKind.info,
          message: 'Encrypting…',
          icon: Icons.lock_outline,
        ),
      );

      expect(find.byIcon(Icons.lock_outline), findsOneWidget);
      expect(find.byIcon(StatusBanner.iconFor(StatusKind.info)), findsNothing);
    });

    testWidgets('a footer goes under the message', (tester) async {
      await pump(
        tester,
        const StatusBanner(
          title: 'Title',
          message: 'Message',
          footer: SizedBox(key: Key('footer'), height: 4),
        ),
      );

      expect(
        tester.getRect(find.byKey(const Key('footer'))).top,
        greaterThanOrEqualTo(tester.getRect(find.text('Message')).bottom),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('a file-name title is shortened in the middle', (tester) async {
      await pump(
        tester,
        StatusBanner(
          title: 'A very long file name for the holiday pictures ' * 3 + '.jpg',
          titleIsFileName: true,
          message: 'Message',
        ),
        width: 320,
      );

      expect(find.byType(MiddleEllipsisText), findsOneWidget);
      expect(find.textContaining('…'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('an ordinary title is not shortened that way', (tester) async {
      await pump(
        tester,
        const StatusBanner(title: 'Ordinary title', message: 'Message'),
      );

      expect(find.byType(MiddleEllipsisText), findsNothing);
    });
  });

  group('the close button', () {
    testWidgets('is only there when onDismiss is given', (tester) async {
      await pump(tester, const StatusBanner(message: 'Hello'));
      expect(find.byType(IconButton), findsNothing);

      await pump(tester, StatusBanner(message: 'Hello', onDismiss: () {}));
      expect(find.byType(IconButton), findsOneWidget);
      expect(find.byTooltip('Dismiss'), findsOneWidget);
    });

    testWidgets('calls onDismiss and is a 48 touch target', (tester) async {
      var dismissed = 0;
      await pump(
        tester,
        StatusBanner(message: 'Hello', onDismiss: () => dismissed++),
      );

      expect(tester.getSize(find.byType(IconButton)), const Size(48, 48));
      await tester.tap(find.byTooltip('Dismiss'));
      expect(dismissed, 1);
    });

    testWidgets('pressing it lights the tile in the kind\'s color', (
      tester,
    ) async {
      await pump(
        tester,
        StatusBanner(kind: StatusKind.info, message: 'Hello', onDismiss: () {}),
      );

      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(IconButton)),
      );
      await tester.pump(const Duration(milliseconds: 100));
      final button = tester.widget<IconButton>(find.byType(IconButton));
      final overlay = button.style!.overlayColor!.resolve({
        WidgetState.pressed,
      });
      final tone = StatusBanner.toneIn(AppTheme.light(), StatusKind.info);
      expect(overlay, tone.accent.withValues(alpha: 0.2));
      expect(button.style!.overlayColor!.resolve({}), isNull);
      await gesture.up();
    });
  });

  group('spacing: the same padding on every side, and the height fits the '
      'content', () {
    const gap = StatusBanner.tileGap;
    const leading = StatusBanner.textLeading;
    final longMessage =
        'A long message that needs several lines to be said. ' * 2;

    test('the radius is the tile radius plus the gap, and the close tile has '
        'the same radius', () {
      expect(StatusBanner.radius, StatusBanner.tileRadius + gap);
      expect(StatusBanner.closeRadius, StatusBanner.tileRadius);
      expect(StatusBanner.closeSize, StatusBanner.tileSize);
    });

    test('the icon and its tile are smaller than they were', () {
      expect(StatusBanner.tileSize, lessThan(44));
      expect(StatusBanner.iconSize, lessThan(24));
      expect(StatusBanner.iconSize, lessThan(StatusBanner.tileSize));
    });

    for (final withClose in [false, true]) {
      testWidgets('one line, ${withClose ? 'with' : 'without'} the close '
          'button: the tile is $gap from the edge on all four sides', (
        tester,
      ) async {
        await pump(
          tester,
          StatusBanner(
            message: 'One line.',
            onDismiss: withClose ? () {} : null,
          ),
        );

        final banner = tester.getRect(find.byType(StatusBanner));
        final tileBox = tester.getRect(tile());
        expect(tileBox.size, const Size.square(StatusBanner.tileSize));
        expect(tileBox.left - banner.left, gap);
        expect(tileBox.top - banner.top, gap);
        expect(banner.bottom - tileBox.bottom, gap);
        // The banner is just the tile and its gap.
        expect(banner.height, StatusBanner.tileSize + 2 * gap);

        if (withClose) {
          // The button is a 48 touch target; the tile it lights is 36 in its
          // middle, and that tile is [gap] from the edge too.
          final target = tester.getRect(find.byType(IconButton));
          expect(target.size, const Size.square(StatusBanner.touchTarget));
          final visible = target.deflate(
            (StatusBanner.touchTarget - StatusBanner.closeSize) / 2,
          );
          expect(banner.right - visible.right, gap);
          expect(visible.top - banner.top, gap);
          expect(banner.bottom - visible.bottom, gap);
        } else {
          // Without it the text runs to [gap] from the right edge.
          final text = tester.getRect(find.text('One line.'));
          expect(banner.right - text.right, greaterThanOrEqualTo(gap));
        }
      });
    }

    for (final withClose in [false, true]) {
      testWidgets('many lines, ${withClose ? 'with' : 'without'} the close '
          'button: the banner is only as tall as the text needs', (
        tester,
      ) async {
        await pump(
          tester,
          StatusBanner(
            title: 'Title',
            message: longMessage,
            onDismiss: withClose ? () {} : null,
          ),
          width: 320,
        );

        final banner = tester.getRect(find.byType(StatusBanner));
        final title = tester.getRect(find.text('Title'));
        final message = tester.getRect(find.textContaining('A long message'));
        // Padding above the first line and below the last: [gap] minus the
        // empty space a line already has, so the letters are [gap] away.
        expect(title.top - banner.top, gap - leading);
        expect(banner.bottom - message.bottom, gap - leading);
        // Taller than a one-line banner, but nothing more than the text.
        expect(banner.height, greaterThan(StatusBanner.tileSize + 2 * gap));
        expect(
          banner.height,
          closeTo(message.bottom - title.top + 2 * (gap - leading), 0.5),
        );
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('the tile is centered beside tall text', (tester) async {
      await pump(
        tester,
        StatusBanner(title: 'Title', message: longMessage),
        width: 320,
      );

      final banner = tester.getRect(find.byType(StatusBanner));
      final tileBox = tester.getRect(tile());
      expect(
        tileBox.top - banner.top,
        closeTo(banner.bottom - tileBox.bottom, 0.5),
      );
      expect(tileBox.left - banner.left, gap);
    });

    testWidgets('with a close button on tall text, the text stops before it '
        'and the button\'s tile is $gap from the right', (tester) async {
      await pump(
        tester,
        StatusBanner(title: 'Title', message: longMessage, onDismiss: () {}),
        width: 320,
      );

      final banner = tester.getRect(find.byType(StatusBanner));
      final message = tester.getRect(find.textContaining('A long message'));
      final target = tester.getRect(find.byType(IconButton));
      final visible = target.deflate(
        (StatusBanner.touchTarget - StatusBanner.closeSize) / 2,
      );
      expect(message.right, lessThanOrEqualTo(visible.left));
      expect(banner.right - visible.right, gap);
      // Centered in the banner's height.
      expect(
        visible.top - banner.top,
        closeTo(banner.bottom - visible.bottom, 0.5),
      );
    });

    testWidgets('a bar under the text is $gap from the bottom edge', (
      tester,
    ) async {
      await pump(
        tester,
        const StatusBanner(
          title: 'Title',
          message: 'Message',
          footer: SizedBox(key: Key('bar'), height: 4),
        ),
      );

      final banner = tester.getRect(find.byType(StatusBanner));
      final bar = tester.getRect(find.byKey(const Key('bar')));
      expect(banner.bottom - bar.bottom, gap);
      expect(
        bar.top,
        greaterThanOrEqualTo(tester.getRect(find.text('Message')).bottom),
      );
    });

    testWidgets('the height follows the text size, with nothing fixed', (
      tester,
    ) async {
      await pump(tester, StatusBanner(message: longMessage));
      final normal = tester.getSize(find.byType(StatusBanner)).height;

      await pump(tester, StatusBanner(message: longMessage), textScale: 2);
      final large = tester.getSize(find.byType(StatusBanner)).height;

      expect(large, greaterThan(normal));
    });

    testWidgets('the corners are drawn with that radius', (tester) async {
      await pump(tester, const StatusBanner(message: 'One.'));

      final shape =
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
        (shape.borderRadius! as BorderRadius).topLeft.x,
        StatusBanner.radius,
      );
    });
  });

  group('layout limits', () {
    for (final width in [320.0, 360.0, 800.0]) {
      for (final scale in [1.0, 1.3, 2.0]) {
        for (final withClose in [false, true]) {
          testWidgets('fits at ${width.toInt()} wide, ${scale}x text, '
              '${withClose ? 'with' : 'without'} the close button', (
            tester,
          ) async {
            await pump(
              tester,
              StatusBanner(
                kind: StatusKind.warning,
                title: 'A fairly long title that may need to wrap around',
                message:
                    'A long message that goes on and on over several lines '
                        'to see what the banner does with it. ' *
                    2,
                onDismiss: withClose ? () {} : null,
              ),
              width: width,
              textScale: scale,
            );

            expect(tester.takeException(), isNull);
          });
        }
      }
    }

    testWidgets('an unbreakable word does not overflow', (tester) async {
      await pump(
        tester,
        StatusBanner(message: 'x' * 200, onDismiss: () {}),
        width: 320,
      );

      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('it is announced as a live region', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, const StatusBanner(message: 'Heads up'));

    expect(tester.getSemantics(find.text('Heads up')).label, 'Heads up');
    final banner = find.ancestor(
      of: find.text('Heads up'),
      matching: find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.liveRegion == true,
      ),
    );
    expect(banner, findsOneWidget);
    semantics.dispose();
  });
}
