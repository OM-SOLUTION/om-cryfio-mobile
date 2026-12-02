import 'package:flutter/material.dart';

/// A thin horizontal line made of small dots, as the divider inside a card.
class DottedDivider extends StatelessWidget {
  const DottedDivider({super.key, this.color, this.gap = 4});

  /// The dots' color. Left out, the theme's soft outline color.
  final Color? color;

  /// The space between two dots.
  final double gap;

  static const _dot = 1.5;

  /// How tall the line is.
  static const height = _dot;

  @override
  Widget build(BuildContext context) {
    final color = this.color ?? Theme.of(context).colorScheme.outlineVariant;

    return ExcludeSemantics(
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: CustomPaint(painter: _DotsPainter(color, gap)),
      ),
    );
  }
}

class _DotsPainter extends CustomPainter {
  const _DotsPainter(this.color, this.gap);

  final Color color;
  final double gap;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    const radius = DottedDivider._dot / 2;
    for (var x = radius; x < size.width; x += DottedDivider._dot + gap) {
      canvas.drawCircle(Offset(x, size.height / 2), radius, paint);
    }
  }

  @override
  bool shouldRepaint(_DotsPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.gap != gap;
}
