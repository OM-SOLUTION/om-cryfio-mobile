import 'package:flutter/material.dart';

/// The rounded white bar the search field and the view toggle sit on: no
/// border, a very soft shadow so it still shows on a near-white background.
class PillSurface extends StatelessWidget {
  const PillSurface({super.key, required this.child});

  /// The bar's height. The text inside is kept to a size that fits it.
  static const height = 44.0;

  /// The bar's corner radius: half its height, so the ends are round.
  static const radius = height / 2;

  /// A button inside the bar has the same gap to the bar's edge on every side,
  /// and its radius is the bar's radius minus that gap (outer radius = inner
  /// radius + gap), so the gap looks even all the way round the corner.
  static const innerGap = 5.0;

  /// The space between two things inside the bar, such as the divider and the
  /// button after it, or two buttons side by side, so their backgrounds never
  /// touch.
  static const innerSpacing = 6.0;
  static const innerSize = height - 2 * innerGap;
  static const innerRadius = radius - innerGap;

  /// The style of an icon button that sits in the bar, a circle of
  /// [innerSize]. Without extra invisible touch area, which would make the
  /// gap at the sides bigger than at the top and bottom.
  static ButtonStyle innerButtonStyle({
    Color? foregroundColor,
    Color? backgroundColor,
  }) => IconButton.styleFrom(
    fixedSize: const Size.square(innerSize),
    minimumSize: const Size.square(innerSize),
    padding: EdgeInsets.zero,
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    foregroundColor: foregroundColor,
    backgroundColor: backgroundColor,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(innerRadius),
    ),
  );

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: dark
            ? scheme.surfaceContainerHigh
            : scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(radius),
        boxShadow: dark
            ? null
            : [
                BoxShadow(
                  color: scheme.shadow.withValues(alpha: 0.06),
                  blurRadius: 12,
                  offset: const Offset(0, 2),
                ),
              ],
      ),
      child: SizedBox(height: height, child: child),
    );
  }
}
