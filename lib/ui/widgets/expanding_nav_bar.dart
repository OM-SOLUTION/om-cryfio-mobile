import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import 'package:om_cryfio/ui/theme/app_theme.dart';

/// One place in an [ExpandingNavBar].
class NavBarItem {
  const NavBarItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    this.badgeCount = 0,
  });

  /// Shown while the item is not chosen.
  final IconData icon;

  /// Shown, with the label, while the item is chosen.
  final IconData selectedIcon;
  final String label;

  /// A small count on the icon, for what needs the user. 0 shows none.
  final int badgeCount;
}

/// A floating bottom bar where only the chosen place shows its name: it opens
/// into a pill with its icon and label, and the others close down to circles.
/// The places are spread from edge to edge with equal room between them, so
/// the first and last are [gap] from the container's ends, and the room is the
/// same whichever place is open (the open pill has one width for all). Choosing
/// another place closes the open pill and opens the new one in the same motion.
///
/// The bar is a rounded container with a shadow that floats [margin] from the
/// screen's sides and bottom (the margin of the screens' content). Spacing in
/// it: each pill is [itemHeight] high and sits [gap] from the container's top,
/// bottom and sides, and the label has [pillPadding] on both sides of the
/// icon-and-text, so nothing looks closer to an edge than to another side.
class ExpandingNavBar extends StatefulWidget {
  const ExpandingNavBar({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<NavBarItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  /// A place's height, and the width of a closed one (also its touch target).
  static const itemHeight = 48.0;

  /// From the bar's edges to the pills and icons, on every side.
  static const gap = 8.0;

  /// Inside the open pill, at both ends.
  static const pillPadding = 16.0;
  static const iconSize = 24.0;

  /// Between the icon and the label in the open pill.
  static const iconLabelGap = 8.0;

  /// Labels stop growing at this text size: the pill has a fixed height.
  static const maxLabelScale = 1.3;

  static const duration = Duration(milliseconds: 280);

  /// The empty space around the floating container, at its two sides and
  /// under it: the same as the margin of the screens' content. It is a margin,
  /// not padding: nothing is drawn in it, so the page shows through.
  static const margin = AppSpacing.md;

  /// The container's height: the pills with [gap] above and below them.
  static const containerHeight = itemHeight + 2 * gap;

  /// The bar's whole height without the system's bottom inset: the container
  /// and the margin under it. The color fade behind it is just as tall, so its
  /// top is level with the container's top. A screen that scrolls under the
  /// bar keeps this much room at the end of its content.
  static const height = containerHeight + margin;

  @override
  State<ExpandingNavBar> createState() => _ExpandingNavBarState();
}

class _ExpandingNavBarState extends State<ExpandingNavBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: ExpandingNavBar.duration,
    value: 1,
  );

  // How open each place is (0 closed, 1 open) when the last change began and
  // when it ends. Starting from where a place is now keeps a quick second tap
  // from making anything jump.
  late List<double> _from = _targets();
  late List<double> _to = _targets();

  List<double> _targets() => [
    for (var i = 0; i < widget.items.length; i++)
      i == widget.selectedIndex ? 1.0 : 0.0,
  ];

  double _open(int i) => lerpDouble(
    _from[i],
    _to[i],
    Curves.easeOutCubic.transform(_controller.value),
  )!;

  @override
  void didUpdateWidget(ExpandingNavBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.items.length != widget.items.length) {
      _from = _targets();
      _to = _targets();
      _controller.value = 1;
    } else if (oldWidget.selectedIndex != widget.selectedIndex) {
      _from = [for (var i = 0; i < widget.items.length; i++) _open(i)];
      _to = _targets();
      _controller.duration = MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : ExpandingNavBar.duration;
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final scaler = MediaQuery.textScalerOf(context)
        .clamp(maxScaleFactor: ExpandingNavBar.maxLabelScale);
    final labelStyle = theme.textTheme.labelLarge!.copyWith(
      fontWeight: FontWeight.w600,
      color: scheme.onPrimary,
    );
    final items = widget.items;
    final count = items.length;

    // The width of each place when it is open: padding, icon, gap, label.
    double openWidth(NavBarItem item) {
      final text = TextPainter(
        text: TextSpan(text: item.label, style: labelStyle),
        textDirection: Directionality.of(context),
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      return 2 * ExpandingNavBar.pillPadding +
          ExpandingNavBar.iconSize +
          ExpandingNavBar.iconLabelGap +
          text.width.ceilToDouble();
    }

    final openWidths = [for (final item in items) openWidth(item)];

    // A floating rounded container: white-ish on the light theme, a lifted
    // grey on the dark one, with a soft shadow. Corner rule: its radius is the
    // pills' radius plus the gap, which is a full stadium at this height.
    final dark = theme.brightness == Brightness.dark;
    final containerColor = dark
        ? scheme.surfaceContainerHigh
        : scheme.surfaceContainerLowest;

    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          // Under everything: the page's color, solid at the bottom edge and
          // fading out upward to the container's top. It covers the bar's
          // whole area, so it also keeps taps from reaching what is under it.
          Positioned.fill(child: _ColorFade(color: scheme.surface)),
          SafeArea(
            top: false,
            child: Padding(
              // The margin: the fade shows at the container's sides and under
              // it. Nothing above the container, so its top is the bar's top.
              padding: const EdgeInsets.fromLTRB(
                ExpandingNavBar.margin,
                0,
                ExpandingNavBar.margin,
                ExpandingNavBar.margin,
              ),
              child: Material(
                color: containerColor,
                elevation: 6,
                shadowColor: Colors.black.withValues(alpha: 0.35),
                shape: const StadiumBorder(),
                child: Padding(
                  padding: const EdgeInsets.all(ExpandingNavBar.gap),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final available = constraints.maxWidth;
                      final between = math.max(1, count - 1);
                      // However long the label, the closed places keep their width.
                      final cap =
                          available - (count - 1) * ExpandingNavBar.itemHeight;

                      // The space between places is the same whichever place is
                      // open: what is left after the closed circles and the widest
                      // label, shared out between the places. The open pill is
                      // then the same width for every place (the label centered in
                      // it), so nothing depends on how long a label is.
                      final widest = openWidths.reduce(math.max);
                      final space = math.max(0.0, cap - widest) / between;
                      final openWidth =
                          available -
                          (count - 1) * (ExpandingNavBar.itemHeight + space);

                      return AnimatedBuilder(
                        animation: _controller,
                        builder: (context, _) {
                          final open = [
                            for (var i = 0; i < count; i++) _open(i),
                          ];
                          // A circle when closed, [openWidth] when open, and in
                          // between while it opens. The opening ones add up to
                          // one open pill at every moment, so the row always fills
                          // [available] exactly and the space stays [space].
                          double widthOf(int i) => lerpDouble(
                            ExpandingNavBar.itemHeight,
                            openWidth,
                            open[i],
                          )!;

                          // A fixed height: a Scaffold gives its bottom bar loose
                          // constraints, which a centered child would fill.
                          return SizedBox(
                            height: ExpandingNavBar.itemHeight,
                            child: Row(
                              // Corner rule: the first and last shape touch the
                              // container's padding, so they are [gap] from its
                              // rounded ends, as the pills are from its top and
                              // bottom. The row is exactly full, so the room left
                              // between the places is [space] every time.
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                for (var i = 0; i < count; i++)
                                  SizedBox(
                                    width: widthOf(i),
                                    child: _NavPlace(
                                      item: items[i],
                                      selected: i == widget.selectedIndex,
                                      open: open[i],
                                      labelStyle: labelStyle,
                                      labelScaler: scaler,
                                      onTap: () => widget.onSelected(i),
                                    ),
                                  ),
                              ],
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The page's color behind the bar: solid at the bottom edge, fading to the
/// same color transparent at the top, so what scrolls under the bar is hidden
/// at the bottom and shows again higher up. It takes every tap that lands on
/// it.
class _ColorFade extends StatelessWidget {
  const _ColorFade({required this.color});

  /// The page's color.
  final Color color;

  @override
  Widget build(BuildContext context) {
    return AbsorbPointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            // Never Colors.transparent: that is transparent black and would
            // tint the fade grey.
            colors: [color, color.withValues(alpha: 0)],
          ),
        ),
      ),
    );
  }
}

class _NavPlace extends StatelessWidget {
  const _NavPlace({
    required this.item,
    required this.selected,
    required this.open,
    required this.labelStyle,
    required this.labelScaler,
    required this.onTap,
  });

  final NavBarItem item;
  final bool selected;
  final double open;
  final TextStyle labelStyle;
  final TextScaler labelScaler;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    // A closed place is a soft circle on the container; the open one is the
    // primary color with light icon and text.
    final closedColor = theme.brightness == Brightness.dark
        ? scheme.surfaceContainerHighest
        : scheme.surfaceContainer;
    final iconColor = Color.lerp(
      scheme.onSurfaceVariant,
      scheme.onPrimary,
      open,
    );

    Widget icon = Icon(
      selected ? item.selectedIcon : item.icon,
      size: ExpandingNavBar.iconSize,
      color: iconColor,
    );
    if (item.badgeCount > 0) {
      icon = Badge(
        label: Text(item.badgeCount > 99 ? '99+' : '${item.badgeCount}'),
        child: icon,
      );
    }

    return Semantics(
      label: item.label,
      selected: selected,
      button: true,
      onTap: onTap,
      excludeSemantics: true,
      child: Tooltip(
        message: item.label,
        excludeFromSemantics: true,
        child: GestureDetector(
          // The whole cell takes the tap, not only the pill or the icon.
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Center(
            // The place is as wide as its shape (the bar sizes it), so the
            // shape fills it.
            child: LayoutBuilder(
              builder: (context, constraints) {
                return Container(
                  width: constraints.maxWidth,
                  height: ExpandingNavBar.itemHeight,
                  decoration: ShapeDecoration(
                    color: Color.lerp(closedColor, scheme.primary, open),
                    shape: const StadiumBorder(),
                  ),
                  // Above the colored pill, so the ripple shows on it.
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      customBorder: const StadiumBorder(),
                      onTap: onTap,
                      child: Center(
                        // Only a safety: at rest the content always fits.
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              icon,
                              // The label opens with the pill, cut at its edge.
                              ClipRect(
                                child: Align(
                                  alignment: AlignmentDirectional.centerStart,
                                  widthFactor: open,
                                  child: Padding(
                                    padding: const EdgeInsetsDirectional.only(
                                      start: ExpandingNavBar.iconLabelGap,
                                    ),
                                    child: Opacity(
                                      opacity: open,
                                      child: Text(
                                        item.label,
                                        maxLines: 1,
                                        softWrap: false,
                                        textScaler: labelScaler,
                                        style: labelStyle,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
