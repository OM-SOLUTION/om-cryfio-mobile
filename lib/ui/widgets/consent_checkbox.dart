import 'package:flutter/material.dart';

import 'package:om_cryfio/ui/widgets/auth_links_row.dart';

/// "I agree to the Terms of Service and Privacy Policy": a tick box with the
/// sentence beside it, for the sign-up screen. The box has a 48 px touch area,
/// and so has each link; the words in between toggle the box too. The sentence
/// wraps onto more lines as the text grows.
class ConsentCheckbox extends StatelessWidget {
  const ConsentCheckbox({
    super.key,
    required this.value,
    required this.onChanged,
    required this.onTerms,
    required this.onPrivacy,
  });

  final bool value;

  /// Null disables the box (while the form is being sent).
  final ValueChanged<bool>? onChanged;
  final VoidCallback onTerms;
  final VoidCallback onPrivacy;

  /// What a screen reader says for the box.
  static const semanticLabel = 'Terms of Service and Privacy Policy';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final toggle = onChanged == null ? null : () => onChanged!(!value);

    Widget words(String label) => InkWell(
      onTap: toggle,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Center(widthFactor: 1, child: Text(label, style: text)),
      ),
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // The box sits at the text's left edge: its own 48 px area starts 15
        // px to the left of the drawn square.
        Semantics(
          label: semanticLabel,
          child: Checkbox(
            value: value,
            onChanged: onChanged == null ? null : (v) => onChanged!(v ?? false),
          ),
        ),
        Expanded(
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              words('I agree to the '),
              AuthLink(label: 'Terms of Service', onPressed: onTerms),
              words(' and '),
              AuthLink(label: 'Privacy Policy', onPressed: onPrivacy),
            ],
          ),
        ),
      ],
    );
  }
}
