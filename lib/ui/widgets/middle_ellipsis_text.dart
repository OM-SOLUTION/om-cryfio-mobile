import 'package:flutter/material.dart';

/// A file or folder name on one line. A name that does not fit keeps its
/// first characters, then "…", then its last characters and its extension:
/// "Everything we ev…the past.pdf". The extension is never cut, so the type
/// of a file can always be read, and the end of a name is often what tells two
/// files apart.
///
/// A name that fits is drawn as it is. The full name is what screen readers get.
class MiddleEllipsisText extends StatelessWidget {
  const MiddleEllipsisText(this.text, {super.key, this.style});

  final String text;
  final TextStyle? style;

  /// The name split into what comes before its extension and the extension with
  /// its dot. A dot at the start (".gitignore"), at the end, or followed by
  /// anything but a short run of letters and digits is not an extension.
  @visibleForTesting
  static (String base, String extension) split(String name) {
    final dot = name.lastIndexOf('.');
    if (dot <= 0 || dot == name.length - 1) return (name, '');
    final extension = name.substring(dot);
    if (extension.length > 13 || !RegExp(r'^\.\w+$').hasMatch(extension)) {
      return (name, '');
    }
    return (name.substring(0, dot), extension);
  }

  /// [text] shortened to fit [maxWidth] on one line, drawn in [style]: as many
  /// characters of the name as fit, split between its start and its end (a bit
  /// more of the start), with the extension kept. Null when not even "…" and
  /// the extension fit; the caller then cuts the end instead.
  @visibleForTesting
  static String? fit(
    String text,
    double maxWidth,
    TextStyle? style,
    TextScaler scaler,
    TextDirection direction,
  ) {
    bool fits(String candidate) {
      final painter = TextPainter(
        text: TextSpan(text: candidate, style: style),
        textDirection: direction,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      return painter.width <= maxWidth;
    }

    if (fits(text)) return text;

    final (base, extension) = split(text);
    final characters = base.characters;
    String build(int kept) {
      // A bit more of the start than of the end.
      final head = (kept * 0.6).ceil();
      final tail = kept - head;
      return '${characters.take(head)}…${characters.takeLast(tail)}$extension';
    }

    // The most characters that fit: binary search, since a longer one is never
    // narrower.
    var low = 0;
    var high = characters.length - 1;
    if (high < 0 || !fits(build(0))) return null;
    while (low < high) {
      final middle = (low + high + 1) ~/ 2;
      if (fits(build(middle))) {
        low = middle;
      } else {
        high = middle - 1;
      }
    }
    return build(low);
  }

  @override
  Widget build(BuildContext context) {
    final effective = DefaultTextStyle.of(context).style.merge(style);
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final shown = constraints.maxWidth.isFinite
            ? MiddleEllipsisText.fit(
                text,
                constraints.maxWidth,
                effective,
                scaler,
                direction,
              )
            : text;

        final line = Text(
          shown ?? text,
          style: style,
          maxLines: 1,
          softWrap: false,
          // Only when not even "…" and the extension fit.
          overflow: TextOverflow.ellipsis,
          semanticsLabel: text,
        );

        // A shortened name takes all the room it was given, so what is around
        // it (a chip, a button) ends where the room does, not up to a letter
        // before.
        return shown == text || !constraints.maxWidth.isFinite
            ? line
            : SizedBox(width: constraints.maxWidth, child: line);
      },
    );
  }
}
