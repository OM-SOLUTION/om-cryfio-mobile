import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:om_cryfio/ui/widgets/middle_ellipsis_text.dart';

void main() {
  const style = TextStyle(fontSize: 14);

  String? fit(String text, double width, {TextScaler? scaler}) =>
      MiddleEllipsisText.fit(
        text,
        width,
        style,
        scaler ?? TextScaler.noScaling,
        TextDirection.ltr,
      );

  group('split', () {
    test('separates a short extension', () {
      expect(MiddleEllipsisText.split('Report.final.pdf'), (
        'Report.final',
        '.pdf',
      ));
      expect(MiddleEllipsisText.split('photo.JPEG'), ('photo', '.JPEG'));
    });

    test('a name with no extension keeps everything', () {
      expect(MiddleEllipsisText.split('Documents'), ('Documents', ''));
      expect(MiddleEllipsisText.split('.gitignore'), ('.gitignore', ''));
      expect(MiddleEllipsisText.split('ends with a dot.'), (
        'ends with a dot.',
        '',
      ));
    });

    test('a long or odd tail is not an extension', () {
      final odd = 'a.${'x' * 20}';
      expect(MiddleEllipsisText.split(odd), (odd, ''));
      expect(MiddleEllipsisText.split('Dr. Smith'), ('Dr. Smith', ''));
    });
  });

  group('fit', () {
    const long = 'Everything we ever kept for the project and the past.pdf';

    test('a name that fits is left alone', () {
      expect(fit('Contract.pdf', 400), 'Contract.pdf');
    });

    test('a long name keeps its start, its end and its extension', () {
      final shown = fit(long, 420)!;

      expect(shown, contains('…'));
      expect(shown.endsWith('.pdf'), isTrue);
      expect(shown.startsWith('Everything'), isTrue);
      // What is kept at the end really is the end of the name.
      final tail = shown.substring(shown.indexOf('…') + 1);
      expect(long.endsWith(tail), isTrue);
      // And the start is the start.
      expect(long.startsWith(shown.substring(0, shown.indexOf('…'))), isTrue);
    });

    test('it fills the width: one more character would not fit', () {
      final shown = fit(long, 420)!;
      final painter = TextPainter(
        text: TextSpan(text: shown, style: style),
        textDirection: TextDirection.ltr,
      )..layout();
      expect(painter.width, lessThanOrEqualTo(420));
      // Something longer than what is shown does not fit.
      final longer = fit(long, 420 + 14)!;
      expect(longer.length, greaterThan(shown.length));
    });

    test('a folder name with no extension keeps its start and end', () {
      const name = 'Everything we ever kept for the project and the past';
      final shown = fit(name, 380)!;

      expect(shown, contains('…'));
      expect(shown.startsWith('Everything'), isTrue);
      expect(shown.endsWith('past'), isTrue);
    });

    test('the narrower, the less is kept, but the extension always is', () {
      var previous = long.length;
      for (final width in [600.0, 420.0, 300.0, 220.0, 160.0]) {
        final shown = fit(long, width);
        if (shown == null) break;
        expect(shown.endsWith('.pdf'), isTrue, reason: 'width $width');
        expect(shown.length, lessThanOrEqualTo(previous));
        previous = shown.length;
      }
    });

    test('too narrow even for "…" and the extension gives null', () {
      expect(fit(long, 10), isNull);
    });

    test('larger system text keeps fewer characters', () {
      final normal = fit(long, 420)!;
      final large = fit(long, 420, scaler: const TextScaler.linear(2))!;
      expect(large.length, lessThan(normal.length));
    });

    test('emoji and accents are not split in half', () {
      const name =
          'Été à la plage 🏖️🏖️🏖️ avec tous les amis de la famille.png';
      final shown = fit(name, 190)!;
      // A split pair would leave a lone surrogate, which is not valid text.
      expect(shown.runes.every((r) => r != 0xFFFD), isTrue);
      expect(shown.endsWith('.png'), isTrue);
    });
  });

  group('the widget', () {
    Future<void> pump(WidgetTester tester, String name, double width) {
      return tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: width,
                child: MiddleEllipsisText(name, style: style),
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('shows a short name as it is', (tester) async {
      await pump(tester, 'Contract.pdf', 300);

      expect(find.text('Contract.pdf'), findsOneWidget);
    });

    testWidgets('shortens a long one in the middle on one line', (
      tester,
    ) async {
      const name = 'A very long file name that cannot possibly fit here.docx';
      await pump(tester, name, 200);

      expect(find.text(name), findsNothing);
      final shown = tester.widget<Text>(find.byType(Text)).data!;
      expect(shown, contains('…'));
      expect(shown.endsWith('.docx'), isTrue);
      expect(tester.getSize(find.byType(Text)).width, lessThanOrEqualTo(200));
      expect(tester.takeException(), isNull);
    });

    testWidgets('screen readers get the whole name', (tester) async {
      final semantics = tester.ensureSemantics();
      const name = 'A very long file name that cannot possibly fit here.docx';
      await pump(tester, name, 200);

      expect(find.bySemanticsLabel(name), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('does not break in a very narrow space', (tester) async {
      await pump(tester, 'A very long file name.docx', 20);

      expect(tester.takeException(), isNull);
    });
  });
}
