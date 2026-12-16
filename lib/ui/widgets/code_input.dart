import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:om_cryfio/ui/theme/app_theme.dart';

/// A one-time code shown as [length] separate boxes. One hidden text field
/// does the typing, so pasting, the one-time-code autofill and deleting work
/// like in any field; the boxes only draw what it holds. Works in a [Form]
/// through [validator], which gets the whole code.
class CodeInput extends StatefulWidget {
  const CodeInput({
    super.key,
    required this.controller,
    required this.length,
    this.enabled = true,
    this.validator,
    this.onSubmitted,
  });

  /// Height of a box.
  static const boxHeight = 56.0;

  /// Corner radius of a box. Nothing rounded sits inside a box.
  static const boxRadius = 16.0;

  final TextEditingController controller;
  final int length;
  final bool enabled;
  final FormFieldValidator<String>? validator;
  final ValueChanged<String>? onSubmitted;

  @override
  State<CodeInput> createState() => _CodeInputState();
}

class _CodeInputState extends State<CodeInput> {
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final fill = dark
        ? scheme.surfaceContainerHigh
        : scheme.surfaceContainerLow;

    return FormField<String>(
      validator: (_) => widget.validator?.call(widget.controller.text),
      builder: (field) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: widget.controller,
              builder: (context, value, _) {
                final code = value.text;
                final active = _focus.hasFocus && widget.enabled
                    ? code.length.clamp(0, widget.length - 1)
                    : -1;
                return Stack(
                  children: [
                    ExcludeSemantics(
                      child: Row(
                        children: [
                          for (var i = 0; i < widget.length; i++) ...[
                            if (i > 0) const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: _Box(
                                digit: i < code.length ? code[i] : null,
                                fill: fill,
                                borderColor: field.hasError
                                    ? scheme.error
                                    : (i == active || i < code.length)
                                    ? scheme.primary
                                    : null,
                                enabled: widget.enabled,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    // The real field, invisible, over the boxes. It stays in
                    // the semantics tree so screen readers can type in it.
                    Positioned.fill(
                      child: Opacity(
                        opacity: 0,
                        alwaysIncludeSemantics: true,
                        child: TextField(
                          controller: widget.controller,
                          focusNode: _focus,
                          enabled: widget.enabled,
                          autofocus: true,
                          showCursor: false,
                          enableInteractiveSelection: false,
                          keyboardType: TextInputType.number,
                          textInputAction: TextInputAction.done,
                          autofillHints: const [AutofillHints.oneTimeCode],
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(widget.length),
                          ],
                          onChanged: (_) =>
                              field.didChange(widget.controller.text),
                          onSubmitted: widget.onSubmitted,
                          decoration: const InputDecoration(
                            border: InputBorder.none,
                            counterText: '',
                            // Never seen (the field is invisible); read out by
                            // screen readers.
                            hintText: 'Verification code',
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
            if (field.hasError)
              Padding(
                padding: const EdgeInsets.only(
                  top: AppSpacing.sm,
                  left: AppSpacing.md,
                ),
                child: Text(
                  field.errorText!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.error,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _Box extends StatelessWidget {
  const _Box({
    required this.digit,
    required this.fill,
    required this.borderColor,
    required this.enabled,
  });

  final String? digit;
  final Color fill;
  final Color? borderColor;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      height: CodeInput.boxHeight,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(CodeInput.boxRadius),
        border: borderColor == null
            ? null
            : Border.all(color: borderColor!, width: 1.5),
      ),
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.3,
        child: Text(
          digit ?? '',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
            color: theme.colorScheme.onSurface.withValues(
              alpha: enabled ? 1 : 0.38,
            ),
          ),
        ),
      ),
    );
  }
}
