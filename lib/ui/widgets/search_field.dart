import 'package:flutter/material.dart';

import 'package:om_cryfio/ui/theme/app_theme.dart';
import 'package:om_cryfio/ui/widgets/pill_surface.dart';

/// A search bar: a magnifier, the text, and at the end a divider with a filter
/// button. It has no border; [onFilter] is the filter button's action.
class SearchField extends StatelessWidget {
  const SearchField({
    super.key,
    this.hint = 'Search anything...',
    this.controller,
    this.onChanged,
    this.onFilter,
  });

  final String hint;
  final TextEditingController? controller;
  final ValueChanged<String>? onChanged;

  /// Shown as a filter button when given.
  final VoidCallback? onFilter;

  /// Marks the line before the filter button, for tests.
  @visibleForTesting
  static const dividerKey = Key('searchFilterDivider');

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textStyle = Theme.of(context).textTheme.bodyMedium;

    // The bar has a fixed height, so its text stops growing at 1.3x.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: PillSurface(
        child: Row(
          children: [
            const SizedBox(width: AppSpacing.md - 2),
            Icon(Icons.search, size: 22, color: scheme.onSurfaceVariant),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: TextField(
                controller: controller,
                onChanged: onChanged,
                textInputAction: TextInputAction.search,
                style: textStyle,
                decoration: InputDecoration(
                  hintText: hint,
                  hintStyle: textStyle?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                  // No border, fill or padding of its own: the bar is the box.
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  isCollapsed: true,
                ),
              ),
            ),
            if (onFilter != null) ...[
              const SizedBox(width: AppSpacing.sm),
              Container(
                key: dividerKey,
                width: 2,
                height: 18,
                color: scheme.primary,
              ),
              // Room between the line and the button's background.
              const SizedBox(width: PillSurface.innerSpacing),
              IconButton(
                tooltip: 'Filter',
                onPressed: onFilter,
                color: scheme.primary,
                iconSize: 20,
                style: PillSurface.innerButtonStyle(),
                icon: const Icon(Icons.tune),
              ),
              // The same gap to the bar's end as above and below the button.
              const SizedBox(width: PillSurface.innerGap),
            ] else
              const SizedBox(width: AppSpacing.md),
          ],
        ),
      ),
    );
  }
}
