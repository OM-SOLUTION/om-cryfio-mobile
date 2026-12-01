import 'package:flutter/material.dart';

import 'package:om_cryfio/ui/widgets/middle_ellipsis_text.dart';
import 'package:om_cryfio/ui/theme/app_theme.dart';

/// A small soft pill that names a file: a paperclip and the file's name, cut
/// off with "…" when it is too long. It is as high as a role chip (24), so the
/// two sit level side by side.
class AttachmentChip extends StatelessWidget {
  const AttachmentChip({super.key, required this.name});

  final String name;

  /// The chip's height at normal text size, so its radius is half of it.
  static const height = 24.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final style = theme.textTheme.labelMedium?.copyWith(
      color: scheme.onSurface,
    );

    return Semantics(
      label: 'File $name',
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: dark
              ? scheme.surfaceContainerHighest
              : scheme.surfaceContainerHigh,
          shape: const StadiumBorder(),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm + 2,
            vertical: 4,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.attach_file, size: 14, color: scheme.onSurfaceVariant),
              const SizedBox(width: AppSpacing.xs),
              // Cut off rather than overflow in a very narrow space.
              Flexible(child: MiddleEllipsisText(name, style: style)),
            ],
          ),
        ),
      ),
    );
  }
}
