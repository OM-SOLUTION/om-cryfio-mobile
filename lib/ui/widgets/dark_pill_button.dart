import 'package:flutter/material.dart';

import 'package:om_cryfio/ui/theme/app_theme.dart';

/// The main button of the sign-in and registration screens: a dark bar with a
/// rounded end, the label at the start and an arrow at the end. While
/// [loading] it shows a spinner instead of the arrow and ignores taps.
/// [DarkPillButton.destructive] is the same button in the error color, for a
/// step that cannot be undone ("Delete my account").
class DarkPillButton extends StatelessWidget {
  const DarkPillButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.loadingLabel,
  }) : destructive = false;

  const DarkPillButton.destructive({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.loadingLabel,
  }) : destructive = true;

  /// Height and padding, shared with the outlined pill next to it on the
  /// welcome page so the two match.
  static const height = 52.0;
  static const padding = EdgeInsets.symmetric(
    horizontal: AppSpacing.gap20,
    vertical: AppSpacing.gap12,
  );

  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final String? loadingLabel;

  /// In the error color.
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // Navy (the text color) on a light theme; the gold tertiary color on a dark
    // one, with dark text on it.
    final dark = scheme.brightness == Brightness.dark;
    final background = destructive
        ? scheme.error
        : dark
        ? scheme.tertiary
        : scheme.onSurface;
    final foreground = destructive
        ? scheme.onError
        : dark
        ? scheme.onTertiary
        : scheme.surface;

    return FilledButton(
      onPressed: loading ? null : onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: background,
        foregroundColor: foreground,
        disabledBackgroundColor: background.withValues(alpha: 0.7),
        disabledForegroundColor: foreground,
        minimumSize: const Size.fromHeight(height),
        padding: padding,
        shape: const StadiumBorder(),
        alignment: Alignment.centerLeft,
      ),
      child: Row(
        children: [
          Expanded(child: Text(loading ? (loadingLabel ?? label) : label)),
          const SizedBox(width: AppSpacing.sm),
          if (loading)
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: foreground,
              ),
            )
          else
            const ExcludeSemantics(child: Icon(Icons.chevron_right, size: 22)),
        ],
      ),
    );
  }
}
