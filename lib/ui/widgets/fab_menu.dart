import 'package:flutter/material.dart';
import 'package:om_cryfio/ui/theme/app_theme.dart';

/// One choice in a [FabMenu].
class FabMenuAction {
  const FabMenuAction({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
}

/// A floating button that opens into a menu.
class FabMenu extends StatefulWidget {
  const FabMenu({super.key, required this.actions, this.label = 'Add'});

  /// From the top one down to the one next to the button.
  final List<FabMenuAction> actions;

  /// What the closed button is called.
  final String label;

  static const buttonSize = 56.0;
  static const buttonRadius = 20.0;
  static const itemHeight = 56.0;
  static const gap = AppSpacing.sm;
  static const itemPaddingStart = 20.0;
  static const itemPaddingEnd = 24.0;
  static const iconLabelGap = 12.0;
  static const maxLabelScale = 1.3;

  static const duration = Duration(milliseconds: 260);

  @override
  State<FabMenu> createState() => _FabMenuState();
}

class _FabMenuState extends State<FabMenu> with SingleTickerProviderStateMixin {
  final _portal = OverlayPortalController();

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: FabMenu.duration,
  )..addStatusListener(_statusChanged);

  bool _open = false;

  void _statusChanged(AnimationStatus status) {
    if (status == AnimationStatus.dismissed && _open) {
      setState(() => _open = false);
      _portal.hide();
    }
  }

  void _openMenu() {
    if (_open) return;

    _controller.duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : FabMenu.duration;

    setState(() => _open = true);

    _portal.show();
    _controller.forward();
  }

  void _close() {
    _controller.reverse();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return OverlayPortal.overlayChildLayoutBuilder(
      controller: _portal,
      overlayChildBuilder: _buildOverlay,
      child: PopScope(
        canPop: !_open,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _close();
        },
        child: Visibility(
          visible: !_open,
          maintainState: true,
          maintainSize: true,
          maintainAnimation: true,
          child: Tooltip(
            message: widget.label,
            child: _Button(onTap: _openMenu, turns: 0, label: widget.label),
          ),
        ),
      ),
    );
  }

  Widget _buildOverlay(
    BuildContext context,
    OverlayChildLayoutInfo layoutInfo,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final count = widget.actions.length;

    // Calculate the bottom-right position of the original button
    // relative to the overlay.
    final anchor = MatrixUtils.transformPoint(
      layoutInfo.childPaintTransform,
      Offset(layoutInfo.childSize.width, layoutInfo.childSize.height),
    );

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = Curves.easeOut.transform(_controller.value);

        return Stack(
          children: [
            Positioned.fill(
              child: Semantics(
                label: 'Close menu',
                button: true,
                onTap: _close,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _close,
                  child: ColoredBox(
                    color: scheme.surface.withValues(alpha: 0.85 * t),
                  ),
                ),
              ),
            ),

            Positioned(
              right: layoutInfo.overlaySize.width - anchor.dx,
              bottom: layoutInfo.overlaySize.height - anchor.dy,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < count; i++) ...[
                    _Rise(
                      // The choice next to the button rises first.
                      progress: _stagger(count - 1 - i),
                      child: _Pill(
                        action: widget.actions[i],
                        onPressed: () {
                          _close();
                          widget.actions[i].onPressed();
                        },
                      ),
                    ),
                    const SizedBox(height: FabMenu.gap),
                  ],

                  _Button(
                    onTap: _close,
                    // The plus turns into a cross.
                    turns:
                        0.125 *
                        Curves.easeOutCubic.transform(_controller.value),
                    label: 'Close menu',
                    tooltip: 'Close menu',
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  // How far a choice has risen (0 to 1).
  double _stagger(int distance) {
    final count = widget.actions.length;
    final step = count > 1 ? 0.4 / (count - 1) : 0.0;
    final start = distance * step;

    final value = ((_controller.value - start) / 0.6).clamp(0.0, 1.0);

    return Curves.easeOutCubic.transform(value);
  }
}

/// The round-cornered square button.
class _Button extends StatelessWidget {
  const _Button({
    required this.onTap,
    required this.turns,
    required this.label,
    this.tooltip,
  });

  final VoidCallback onTap;
  final double turns;
  final String label;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    final button = Semantics(
      label: label,
      button: true,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: scheme.primary,
        elevation: 3,
        shadowColor: scheme.shadow,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(FabMenu.buttonRadius)),
        ),
        child: InkWell(
          customBorder: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(
              Radius.circular(FabMenu.buttonRadius),
            ),
          ),
          onTap: onTap,
          child: SizedBox.square(
            dimension: FabMenu.buttonSize,
            child: Center(
              child: Transform.rotate(
                angle: turns * 2 * 3.141592653589793,
                child: Icon(Icons.add, size: 28, color: scheme.onPrimary),
              ),
            ),
          ),
        ),
      ),
    );

    return tooltip == null ? button : Tooltip(message: tooltip!, child: button);
  }
}

/// A choice: a stadium with an icon and label.
class _Pill extends StatelessWidget {
  const _Pill({required this.action, required this.onPressed});

  final FabMenuAction action;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Material(
      color: scheme.primaryContainer,
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onPressed,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: FabMenu.itemHeight),
          child: Padding(
            padding: const EdgeInsetsDirectional.only(
              start: FabMenu.itemPaddingStart,
              end: FabMenu.itemPaddingEnd,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(action.icon, size: 24, color: scheme.onPrimaryContainer),
                const SizedBox(width: FabMenu.iconLabelGap),
                Flexible(
                  child: Text(
                    action.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textScaler: MediaQuery.textScalerOf(context)
                        .clamp(maxScaleFactor: FabMenu.maxLabelScale),
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Fades a choice in while it rises into place.
class _Rise extends StatelessWidget {
  const _Rise({required this.progress, required this.child});

  final double progress;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: progress,
      child: Transform.translate(
        offset: Offset(0, 24 * (1 - progress)),
        child: Transform.scale(
          scale: 0.85 + 0.15 * progress,
          alignment: AlignmentDirectional.bottomEnd,
          child: child,
        ),
      ),
    );
  }
}
