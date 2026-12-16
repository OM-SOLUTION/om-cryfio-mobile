import 'package:flutter/material.dart';

import 'package:om_cryfio/ui/theme/app_theme.dart';

/// The OM-Cryfio logo: ten pink squares on a checkerboard, taken from
/// `om-cryfio-logo-animation-01.svg` (its other squares were only an effect).
/// Static; it is as wide as its parent allows and keeps its proportions.
class OmCryfioLogo extends StatelessWidget {
  const OmCryfioLogo({super.key});

  /// Squares across and down the logo's own box.
  static const columns = 7;
  static const rows = 3;

  /// Cells as (column, row), counted from the logo's top left corner.
  static const _cells = [
    (0, 1), (1, 2), (1, 0), (2, 1), (3, 0), //
    (4, 2), (4, 1), (5, 0), (6, 1), (6, 2),
  ];

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'OM-Cryfio logo',
      image: true,
      child: ExcludeSemantics(
        child: AspectRatio(
          aspectRatio: columns / rows,
          child: const CustomPaint(painter: _LogoPainter(AppColors.pink)),
        ),
      ),
    );
  }
}

class _LogoPainter extends CustomPainter {
  const _LogoPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.width / OmCryfioLogo.columns;
    final paint = Paint()..color = color;
    for (final (c, r) in OmCryfioLogo._cells) {
      canvas.drawRect(Rect.fromLTWH(c * cell, r * cell, cell, cell), paint);
    }
  }

  @override
  bool shouldRepaint(_LogoPainter old) => old.color != color;
}
