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
  });

  final String prompt;
  final String action;
  final VoidCallback? onAction;

  /// The quieter link at the far end. Needs [onTrailing] too.
  final String? trailing;
  final VoidCallback? onTrailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final small = theme.textTheme.bodySmall;

    ButtonStyle linkStyle(Color color) => TextButton.styleFrom(
      foregroundColor: color,
      textStyle: small?.copyWith(fontWeight: FontWeight.w600),
      padding: const EdgeInsets.symmetric(horizontal: 2),
      minimumSize: const Size(0, 48),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );

    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpacing.sm,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                prompt,
                style: small?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ),
            TextButton(
              onPressed: onAction,
              style: linkStyle(scheme.primary),
              child: Text(action),
            ),
          ],
        ),
        if (trailing != null)
          TextButton(
            onPressed: onTrailing,
            style: linkStyle(scheme.onSurfaceVariant),
            child: Text(trailing!),
          ),
      ],
    );
  }
}
