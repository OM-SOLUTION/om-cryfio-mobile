import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'package:om_cryfio/ui/theme/app_theme.dart';

/// Soft blurred circles in the brand colors, behind a screen. It fills its
/// parent and uses only the pink and the cream of [AppColors].
///
/// The default look (the welcome screen) is big shapes that melt into the page
/// color toward the bottom. [BlurredShapesBackdrop.corners] is a lighter one
/// for forms: a few small, faint circles in the corners and, fainter still, a big one
/// in the middle with a smaller one next to it, off to a diagonal. [variant] picks one of several arrangements, so
/// two screens do not look the same.
class BlurredShapesBackdrop extends StatelessWidget {
  const BlurredShapesBackdrop({super.key}) : corners = false, variant = 0;

  const BlurredShapesBackdrop.corners({super.key, this.variant = 0})
    : corners = true;

  final bool corners;
  final int variant;

  /// How far down the shapes reach, as a share of the height. Below it the
  /// page color is solid.
  static const reach = 0.72;

  static const blurSigma = 42.0;

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;

    // Its own layer: the blur is costly, and the fields and spinners drawn over
    // it must not make it paint again.
    return RepaintBoundary(
      child: ExcludeSemantics(
        child: IgnorePointer(
          child: Stack(
            fit: StackFit.expand,
            children: [
              ClipRect(
                child: ImageFiltered(
                  imageFilter: ui.ImageFilter.blur(
                    sigmaX: blurSigma,
                    sigmaY: blurSigma,
                    tileMode: TileMode.mirror,
                  ),
                  child: CustomPaint(
                    painter: _ShapesPainter(corners: corners, variant: variant),
                  ),
                ),
              ),
              if (!corners)
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: const [0, 0.35, reach],
                      colors: [
                        surface.withValues(alpha: 0),
                        surface.withValues(alpha: 0.15),
                        surface,
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ShapesPainter extends CustomPainter {
  const _ShapesPainter({required this.corners, required this.variant});

  final bool corners;
  final int variant;

  /// Circles of the corner look as (x, y, radius, mixed?, opacity). x and y
  /// are shares of the size, the radius a share of the width; `mixed` uses the
  /// pink-cream mix instead of the pink. The middle ones are the faintest.
  static const _layouts = [
    [
      (1.0, 0.0, 0.26, false, 0.34),
      (0.72, 0.02, 0.13, true, 0.3),
      (0.0, 1.0, 0.24, false, 0.3),
      (0.28, 1.02, 0.12, true, 0.26),
      (0.2, 0.8, 0.3, false, 0.17),
      (0.5, 0.9, 0.15, true, 0.2),
    ],
    [
      (0.92, -0.02, 0.2, true, 0.34),
      (1.0, 0.16, 0.1, false, 0.3),
      (0.1, 1.02, 0.18, true, 0.3),
      (0.0, 0.84, 0.1, false, 0.26),
      (0.56, 0.52, 0.32, true, 0.2),
      (0.3, 0.38, 0.15, false, 0.15),
    ],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    // Two brand colors and the mix between them: light shapes behind, the
    // strong one in front.
    const light = AppColors.cream;
    const strong = AppColors.pink;
    final mid = Color.lerp(strong, light, 0.5)!;

    if (corners) {
      final h = size.height;
      for (final (x, y, r, mixed, alpha)
          in _layouts[variant % _layouts.length]) {
        canvas.drawCircle(
          Offset(w * x, h * y),
          w * r,
          Paint()..color = (mixed ? mid : strong).withValues(alpha: alpha),
        );
      }
      return;
    }

    final h = size.height * BlurredShapesBackdrop.reach;
    void circle(double x, double y, double r, Color color) {
      canvas.drawCircle(Offset(w * x, h * y), w * r, Paint()..color = color);
    }

    circle(0.15, 0.1, 0.42, light);
    circle(0.95, 0.35, 0.5, light);
    circle(0.1, 0.6, 0.55, strong);
    circle(0.9, 0.05, 0.3, strong);
    circle(0.75, 0.75, 0.4, mid);
  }

  @override
  bool shouldRepaint(_ShapesPainter old) =>
      old.corners != corners || old.variant != variant;
}
