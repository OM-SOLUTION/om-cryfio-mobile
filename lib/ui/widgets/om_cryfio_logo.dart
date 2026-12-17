import 'package:flutter/material.dart';

import 'package:om_cryfio/ui/theme/app_theme.dart';

/// The OM-Cryfio mark: a pixel "O" with a gold key pixel in its middle, and a
/// pixel "M", on an 11 x 5 grid (from the brand file `mark.svg`). Static; it is
/// as wide as its parent allows and keeps its proportions.
class OmCryfioLogo extends StatelessWidget {
  const OmCryfioLogo({super.key});

  /// Squares across and down the mark's own box.
  static const columns = 11;
  static const rows = 5;

  /// Pink cells as (column, row), counted from the top left corner.
  static const _cells = [
    // The O.
    (1, 0), (2, 0), (3, 0), (0, 1), (4, 1), (0, 2), (4, 2), //
    (0, 3), (4, 3), (1, 4), (2, 4), (3, 4),
    // The M.
    (6, 0), (10, 0), (6, 1), (7, 1), (9, 1), (10, 1), (6, 2), //
    (8, 2), (10, 2), (6, 3), (10, 3), (6, 4), (10, 4),
  ];

  /// The gold key pixel inside the O.
  static const _key = (2, 2);

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'OM-Cryfio logo',
      image: true,
      child: ExcludeSemantics(
        child: AspectRatio(
          aspectRatio: columns / rows,
          child: const CustomPaint(
            painter: _LogoPainter(AppColors.pink, AppColors.gold),
          ),
        ),
      ),
    );
  }
}

class _LogoPainter extends CustomPainter {
  const _LogoPainter(this.color, this.keyColor);

  final Color color;
  final Color keyColor;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.width / OmCryfioLogo.columns;
    final paint = Paint()..color = color;
    for (final (c, r) in OmCryfioLogo._cells) {
      canvas.drawRect(Rect.fromLTWH(c * cell, r * cell, cell, cell), paint);
    }
    final (kc, kr) = OmCryfioLogo._key;
    canvas.drawRect(
      Rect.fromLTWH(kc * cell, kr * cell, cell, cell),
      Paint()..color = keyColor,
    );
  }

  @override
  bool shouldRepaint(_LogoPainter old) =>
      old.color != color || old.keyColor != keyColor;
}