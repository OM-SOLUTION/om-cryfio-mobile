import 'package:flutter/material.dart';

import 'package:om_cryfio/ui/theme/app_theme.dart';

/// The two small answer buttons at the bottom right of a message card: a
/// quiet one (Decline, Reject) and the main one (Accept, Approve).
///
/// They are 32 high, smaller than the app's usual 48, with a softly rounded
/// corner of [radius] rather than a full pill. That keeps the card's own
/// corner small: the card's radius is [radius] plus its padding (outer radius
/// = inner radius + gap).
class CardActionButtons extends StatelessWidget {
  const CardActionButtons({
    super.key,
    required this.secondaryLabel,
    required this.primaryLabel,
    this.onSecondary,
    this.onPrimary,
  });

  final String secondaryLabel;
  final String primaryLabel;
  final VoidCallback? onSecondary;
  final VoidCallback? onPrimary;

  static const height = 32.0;
  static const radius = 10.0;

  @override
  Widget build(BuildContext context) {
    final label = Theme.of(context).textTheme.labelLarge
        ?.copyWith(fontSize: 13);
    const size = Size(0, height);
    // Little padding, so the time left and both buttons fit on one line on a
    // 360 wide phone.
    const padding = EdgeInsets.symmetric(horizontal: 10);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
    );

    return Wrap(
      alignment: WrapAlignment.end,
      spacing: AppSpacing.xs,
      runSpacing: AppSpacing.xs,
      children: [
        TextButton(
          onPressed: onSecondary,
          style: TextButton.styleFrom(
            minimumSize: size,
            padding: padding,
            textStyle: label,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            shape: shape,
          ),
          child: Text(secondaryLabel),
        ),
        FilledButton(
          onPressed: onPrimary,
          style: FilledButton.styleFrom(
            minimumSize: size,
            padding: padding,
            textStyle: label,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            shape: shape,
          ),
          child: Text(primaryLabel),
        ),
      ],
    );
  }
}
