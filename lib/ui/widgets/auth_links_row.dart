import 'package:flutter/material.dart';

import 'package:om_cryfio/ui/theme/app_theme.dart';

/// The line under the main button of the sign-in screens: a question with a
/// colored action ("Don't have an account? Sign up") and, at the far end, an
/// optional quieter link ("Forgot password?"). It wraps onto two lines when
/// there is not enough room.
class AuthLinksRow extends StatelessWidget {
  const AuthLinksRow({
    super.key,
    required this.prompt,
    required this.action,
    required this.onAction,
    this.trailing,
    this.onTrailing,
    this.alignment = WrapAlignment.spaceBetween,
  });

  final String prompt;
  final String action;
  final VoidCallback? onAction;

  /// The quieter link at the far end. Needs [onTrailing] too.
  final String? trailing;
  final VoidCallback? onTrailing;

  /// Where the pieces sit on the line; centered for a line pinned to the
  /// bottom of a screen.
  final WrapAlignment alignment;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final small = theme.textTheme.bodySmall;

    return Wrap(
      alignment: alignment,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpacing.sm,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                prompt,
                style: small?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            AuthLink(label: action, onPressed: onAction),
          ],
        ),
        if (trailing != null)
          AuthLink(label: trailing!, onPressed: onTrailing, quiet: true),
      ],
    );
  }
}

/// A text link of the sign-in screens, such as "Sign up" or "Forgot
/// password?": small bold text, in the accent color or, when [quiet], in the
/// softer text color. Its touch area is 48 high whatever the text size.
class AuthLink extends StatelessWidget {
  const AuthLink({
    super.key,
    required this.label,
    required this.onPressed,
    this.quiet = false,
  });

  final String label;

  /// Null draws it disabled.
  final VoidCallback? onPressed;

  /// For a secondary link next to the main one.
  final bool quiet;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: quiet ? scheme.onSurfaceVariant : scheme.primary,
        textStyle: theme.textTheme.bodySmall?.copyWith(
          fontWeight: FontWeight.w600,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 2),
        minimumSize: const Size(0, 48),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      child: Text(label),
    );
  }
}
