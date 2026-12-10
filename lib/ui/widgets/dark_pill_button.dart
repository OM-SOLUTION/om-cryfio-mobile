import 'package:flutter/material.dart';

import 'package:om_cryfio/ui/theme/app_theme.dart';

/// The main button of the sign-in and registration screens: a dark bar with a
/// rounded end, the label at the start and an arrow at the end. While
/// [loading] it shows a spinner instead of the arrow and ignores taps.
class DarkPillButton extends StatelessWidget {
  const DarkPillButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.loadingLabel,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final String? loadingLabel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // Near-black on a light theme, near-white on a dark one.
    final background = scheme.onSurface;
    final foreground = scheme.surface;

    return FilledButton(
      onPressed: loading ? null : onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: background,
        foregroundColor: foreground,
        disabledBackgroundColor: background.withValues(alpha: 0.7),
        disabledForegroundColor: foreground,
        minimumSize: const Size.fromHeight(52),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg - 4,
          vertical: AppSpacing.sm + 4,
        ),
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
