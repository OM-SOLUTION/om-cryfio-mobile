import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:om_cryfio/ui/theme/app_theme.dart';

/// A text field with its label above it, on a soft filled bar with a rounded
/// end, a small icon and a thin divider at the start. Used by the sign-in and
/// registration screens. It wraps a [TextFormField], so it works inside a
/// [Form] with a [validator].
class PillTextField extends StatelessWidget {
  const PillTextField({
    super.key,
    required this.label,
    required this.icon,
    this.hint,
    this.controller,
    this.enabled = true,
    this.obscureText = false,
    this.keyboardType,
    this.textInputAction,
    this.autofillHints,
    this.autocorrect = true,
    this.enableSuggestions = true,
    this.textCapitalization = TextCapitalization.none,
    this.inputFormatters,
    this.onFieldSubmitted,
    this.validator,
    this.trailing,
    this.helperText,
  });

  /// The bar's minimum height.
  static const height = 52.0;

  /// The bar's corner radius: half its height, so the ends are round.
  static const radius = height / 2;

  final String label;
  final IconData icon;
  final String? hint;
  final TextEditingController? controller;
  final bool enabled;
  final bool obscureText;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final bool autocorrect;
  final bool enableSuggestions;
  final TextCapitalization textCapitalization;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onFieldSubmitted;
  final FormFieldValidator<String>? validator;

  /// Shown at the end of the bar, for example a show/hide button.
  final Widget? trailing;
  final String? helperText;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = scheme.brightness == Brightness.dark;

    OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(radius),
      borderSide: width == 0
          ? BorderSide.none
          : BorderSide(color: color, width: width),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.titleSmall?.copyWith(
            color: scheme.onSurface,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        TextFormField(
          controller: controller,
          enabled: enabled,
          obscureText: obscureText,
          keyboardType: keyboardType,
          textInputAction: textInputAction,
          autofillHints: autofillHints,
          autocorrect: autocorrect,
          enableSuggestions: enableSuggestions,
          textCapitalization: textCapitalization,
          inputFormatters: inputFormatters,
          onFieldSubmitted: onFieldSubmitted,
          validator: validator,
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(color: scheme.onSurfaceVariant),
            helperText: helperText,
            helperMaxLines: 2,
            filled: true,
            fillColor: dark
                ? scheme.surfaceContainerHigh
                : scheme.surfaceContainerLow,
            constraints: const BoxConstraints(minHeight: height),
            // 14 above and below a 24 high line makes the bar 52 high.
            contentPadding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: 14,
            ),
            prefixIcon: _Leading(icon: icon, enabled: enabled),
            prefixIconConstraints: const BoxConstraints(),
            suffixIcon: trailing,
            suffixIconConstraints: const BoxConstraints(),
            border: border(scheme.outline, 0),
            enabledBorder: border(scheme.outline, 0),
            disabledBorder: border(scheme.outline, 0),
            focusedBorder: border(scheme.primary, 1.5),
            errorBorder: border(scheme.error, 1),
            focusedErrorBorder: border(scheme.error, 1.5),
          ),
        ),
      ],
    );
  }
}

class _Leading extends StatelessWidget {
  const _Leading({required this.icon, required this.enabled});

  final IconData icon;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.only(left: AppSpacing.md),
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 20,
              color: enabled
                  ? scheme.onSurface
                  : scheme.onSurface.withValues(alpha: 0.38),
            ),
            const SizedBox(width: AppSpacing.sm + 2),
            SizedBox(
              height: 16,
              child: VerticalDivider(
                width: 1,
                thickness: 1,
                color: scheme.outlineVariant,
              ),
            ),
            const SizedBox(width: AppSpacing.sm + 2),
          ],
        ),
      ),
    );
  }
}

/// An icon button for the end of a [PillTextField], such as show or hide
/// password. It is a circle with the same gap to the bar's edge on every side,
/// and its radius is the bar's radius minus that gap (outer radius = inner
/// radius + gap).
class PillTrailingButton extends StatelessWidget {
  const PillTrailingButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;

  /// The gap between the button and the bar's edge.
  static const gap = 6.0;
  static const size = PillTextField.height - 2 * gap;
  static const _radius = PillTextField.radius - gap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: gap),
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: Icon(icon),
        iconSize: 22,
        style: IconButton.styleFrom(
          fixedSize: const Size.square(size),
          minimumSize: const Size.square(size),
          padding: EdgeInsets.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(_radius),
          ),
        ),
      ),
    );
  }
}
