import 'package:flutter/material.dart';

import 'package:om_cryfio/ui/theme/app_theme.dart';

const _pillHeight = 38.0;

// A long folder name is cut with "…" past this width, so a deep path still
// shows more than one place.
const _maxNameWidth = 112.0;
const _pillRadius = 12.0;

/// Where the user is, as a trail: a home icon (the top level), then each
/// folder on the way as a pill, and last the current one as accent text:
/// "⌂ › Photos / 2026 / Trip". Every name but the last is tappable ([onTap]
/// gets its index). A long trail scrolls sideways
/// and rests at its end, so the current place always shows.
class BreadcrumbBar extends StatefulWidget {
  const BreadcrumbBar({super.key, required this.names, required this.onTap});

  /// The row's height; each name is a 38 px target inside it.
  static const height = 44.0;

  final List<String> names;
  final ValueChanged<int> onTap;

  @override
  State<BreadcrumbBar> createState() => _BreadcrumbBarState();
}

class _BreadcrumbBarState extends State<BreadcrumbBar> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(BreadcrumbBar old) {
    super.didUpdateWidget(old);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final last = widget.names.length - 1;
    final pill = Color.alphaBlend(
      scheme.onSurface.withValues(alpha: 0.07),
      scheme.surface,
    );
    final text = theme.textTheme.bodyMedium;

    Widget separator(String mark) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
      child: Text(mark, style: text?.copyWith(color: scheme.onSurfaceVariant)),
    );

    Widget place(int i) {
      final name = widget.names[i];
      final current = i == last;
      final label = Text(
        name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: text?.copyWith(
          color: current ? scheme.primary : scheme.onSurface,
          fontWeight: current ? FontWeight.w700 : FontWeight.w500,
        ),
      );

      if (i == 0) {
        // The top level is a home icon in the accent color, on a pill like the
        // others. (At the top level itself no trail is shown.)
        return Tooltip(
          message: name,
          child: Material(
            color: pill,
            borderRadius: BorderRadius.circular(_pillRadius),
            child: InkWell(
              borderRadius: BorderRadius.circular(_pillRadius),
              onTap: current ? null : () => widget.onTap(0),
              child: SizedBox.square(
                dimension: _pillHeight,
                child: Icon(
                  Icons.home_outlined,
                  size: 22,
                  color: scheme.primary,
                ),
              ),
            ),
          ),
        );
      }

      // The ones on the way are chunky pills, easy to hit; the current place
      // is plain text in the accent color.
      return Material(
        color: current ? Colors.transparent : pill,
        borderRadius: BorderRadius.circular(_pillRadius),
        child: InkWell(
          borderRadius: BorderRadius.circular(_pillRadius),
          onTap: current ? null : () => widget.onTap(i),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: _pillHeight,
              maxWidth: _maxNameWidth,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.gap12),
              child: Center(widthFactor: 1, child: label),
            ),
          ),
        ),
      );
    }

    return SizedBox(
      height: BreadcrumbBar.height,
      child: Semantics(
        container: true,
        label: 'Path: ${widget.names.join(', ')}',
        child: SingleChildScrollView(
          controller: _scroll,
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final i in List.generate(widget.names.length, (i) => i)) ...[
                if (i == 1)
                  Icon(
                    Icons.chevron_right,
                    size: 18,
                    color: scheme.onSurfaceVariant,
                  )
                else if (i > 1)
                  separator('/'),
                place(i),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
