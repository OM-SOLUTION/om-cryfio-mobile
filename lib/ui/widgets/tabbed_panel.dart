import 'package:flutter/material.dart';

import 'package:om_cryfio/ui/theme/app_theme.dart';
import 'package:om_cryfio/ui/widgets/pill_surface.dart';

/// Tabs drawn like the tabs of a card file: the chosen tab is a raised piece of
/// the panel under it, in the panel's color, joined to the panel's top by small
/// inward curves; the other tabs are plain labels on the strip around it. There
/// is no underline. Swiping the panel slides the raised tab along with it.
///
/// The panel is the page color ([panelColor]), so what is inside looks as it
/// does on a screen without tabs; the strip is a shade darker ([stripColor]).
/// Give the screen's app bar [stripColor] too, so the strip runs into it.
///
/// Uses [controller], or else the nearest [DefaultTabController].
class TabbedPanel extends StatefulWidget {
  const TabbedPanel({
    super.key,
    required this.labels,
    required this.children,
    this.controller,
  });

  /// One per page, in the same order as [children].
  final List<String> labels;
  final List<Widget> children;
  final TabController? controller;

  /// A tab's height, also its touch target.
  static const tabHeight = 48.0;

  /// The chosen tab's top corners.
  static const tabRadius = 20.0;

  /// The inward curves where the chosen tab meets the panel's top edge.
  static const joinRadius = 14.0;

  /// The space on each side of a label inside its tab.
  static const labelPadding = 24.0;

  /// Labels stop growing at this text size, as in the search bar: the tabs
  /// have a fixed height, and two short tabs then still fit a small phone.
  static const maxLabelScale = 1.3;

  /// The space between the top of the strip and the tabs.
  static const stripTopGap = AppSpacing.sm;

  /// The panel's top corners. A search bar sits in them, [AppSpacing.md] from
  /// the panel's top and side, so by the corner rule the panel's radius is the
  /// bar's radius plus that gap.
  static const panelRadius = PillSurface.radius + AppSpacing.md;

  /// The strip behind the tabs, a shade apart from the page.
  static Color stripColor(ColorScheme scheme) =>
      scheme.brightness == Brightness.light
      ? scheme.surfaceContainerHigh
      : scheme.surfaceContainer;

  /// The chosen tab and the panel: the page color.
  static Color panelColor(ColorScheme scheme) => scheme.surface;

  @override
  State<TabbedPanel> createState() => _TabbedPanelState();
}

class _TabbedPanelState extends State<TabbedPanel> {
  final _paintKey = GlobalKey();
  final _scroll = ScrollController();
  late List<GlobalKey> _tabKeys = _makeKeys();
  TabController? _controller;
  int _shownIndex = -1;

  // The tab under the pointer, held down, or focused by keyboard. Each is drawn
  // as a light shade in the tab's own shape, joins included.
  int? _hovered;
  int? _pressed;
  int? _focused;
  // Counts changes to the three above, so the painter repaints.
  final _shadeChanged = ValueNotifier(0);

  void _setShade(void Function() change) {
    change();
    _shadeChanged.value++;
  }

  List<GlobalKey> _makeKeys() => [for (final _ in widget.labels) GlobalKey()];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _useController();
  }

  @override
  void didUpdateWidget(TabbedPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.labels.length != widget.labels.length) {
      _tabKeys = _makeKeys();
    }
    _useController();
  }

  void _useController() {
    final next = widget.controller ?? DefaultTabController.of(context);
    if (identical(next, _controller)) return;
    _controller?.removeListener(_indexChanged);
    _controller = next..addListener(_indexChanged);
    _shownIndex = next.index;
  }

  // When the strip is wider than the screen (large text, many tabs), bring the
  // chosen tab into view.
  void _indexChanged() {
    final index = _controller!.index;
    if (index == _shownIndex) return;
    _shownIndex = index;
    final tab = _tabKeys[index].currentContext;
    if (tab == null) return;
    Scrollable.ensureVisible(
      tab,
      alignment: 0.5,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : kTabScrollDuration,
      curve: Curves.ease,
    );
  }

  @override
  void dispose() {
    _controller?.removeListener(_indexChanged);
    _scroll.dispose();
    _shadeChanged.dispose();
    super.dispose();
  }

  // Where tab [index] is, inside the painted area.
  Rect? _tabRect(int index) {
    final tab = _tabKeys[index].currentContext?.findRenderObject();
    final area = _paintKey.currentContext?.findRenderObject();
    if (tab is! RenderBox || area is! RenderBox || !tab.hasSize) return null;
    return tab.localToGlobal(Offset.zero, ancestor: area) & tab.size;
  }

  // The raised tab's place: between two tabs while the panel is being swiped.
  Rect? _raisedRect() {
    final count = widget.labels.length;
    if (count == 0) return null;
    final value = _controller!.animation!.value.clamp(0.0, count - 1.0);
    final from = _tabRect(value.floor());
    final to = _tabRect(value.ceil());
    if (from == null || to == null) return null;
    return Rect.lerp(from, to, value - value.floor());
  }

  // The shaded tabs and how strong each shade is (Material's state layers:
  // hover 8%, focus and press 10%). The chosen tab gets none: it is already
  // raised, and tapping it does nothing.
  List<(Rect, double)> _shades() {
    final selected = _controller!.index;
    final shades = <(Rect, double)>[];
    for (final index in {_pressed, _focused, _hovered}) {
      if (index == null || index == selected) continue;
      final rect = _tabRect(index);
      if (rect == null) continue;
      final strength = index == _pressed || index == _focused ? 0.10 : 0.08;
      shades.add((rect, strength));
    }
    return shades;
  }

  @override
  Widget build(BuildContext context) {
    assert(widget.labels.length == widget.children.length);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final controller = _controller!;
    final animation = controller.animation!;
    final labelStyle = theme.textTheme.titleSmall?.copyWith(
      fontWeight: FontWeight.w600,
    );
    // The tabs move when the text size or the screen width changes; rebuilding
    // then repaints the raised tab in its new place.
    MediaQuery.textScalerOf(context);
    MediaQuery.sizeOf(context);

    return CustomPaint(
      key: _paintKey,
      painter: _TabbedPanelPainter(
        raisedRect: _raisedRect,
        shades: _shades,
        stripColor: TabbedPanel.stripColor(scheme),
        panelColor: TabbedPanel.panelColor(scheme),
        shadeColor: scheme.onSurface,
        repaint: Listenable.merge([animation, _scroll, _shadeChanged]),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: TabbedPanel.stripTopGap),
          // The tabs and the pages each repaint on their own: moving the
          // raised tab every frame of a swipe must not repaint the lists.
          RepaintBoundary(
            child: SingleChildScrollView(
              controller: _scroll,
              scrollDirection: Axis.horizontal,
              child: AnimatedBuilder(
                animation: animation,
                builder: (context, _) => Row(
                  children: [
                    for (var i = 0; i < widget.labels.length; i++)
                      _TabButton(
                        key: _tabKeys[i],
                        label: widget.labels[i],
                        selected: controller.index == i,
                        // 1 for the chosen tab, fading as the panel is swiped.
                        nearness: (1 - (animation.value - i).abs()).clamp(
                          0.0,
                          1.0,
                        ),
                        style: labelStyle,
                        onTap: () => controller.animateTo(i),
                        onHover: (on) => _setShade(
                          () => _hovered = on
                              ? i
                              : (_hovered == i ? null : _hovered),
                        ),
                        onPressed: (on) => _setShade(
                          () => _pressed = on
                              ? i
                              : (_pressed == i ? null : _pressed),
                        ),
                        onFocus: (on) => _setShade(
                          () => _focused = on
                              ? i
                              : (_focused == i ? null : _focused),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: RepaintBoundary(
              // A page sliding in or out is cut at the panel's round corners.
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(TabbedPanel.panelRadius),
                ),
                child: TabBarView(
                  controller: controller,
                  children: widget.children,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    super.key,
    required this.label,
    required this.selected,
    required this.nearness,
    required this.style,
    required this.onTap,
    required this.onHover,
    required this.onPressed,
    required this.onFocus,
  });

  final String label;
  final bool selected;
  final double nearness;
  final TextStyle? style;
  final VoidCallback onTap;
  final ValueChanged<bool> onHover;
  final ValueChanged<bool> onPressed;
  final ValueChanged<bool> onFocus;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Semantics(
      selected: selected,
      button: true,
      // InkWell draws no shade or ripple of its own (they would be a plain
      // rounded box); the panel's painter shades the tab in its real shape.
      child: InkWell(
        onTap: onTap,
        onHover: onHover,
        onHighlightChanged: onPressed,
        onFocusChange: onFocus,
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        splashFactory: NoSplash.splashFactory,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: TabbedPanel.labelPadding,
          ),
          child: Tab(
            height: TabbedPanel.tabHeight,
            child: Text(
              label,
              maxLines: 1,
              textScaler: MediaQuery.textScalerOf(context)
                  .clamp(maxScaleFactor: TabbedPanel.maxLabelScale),
              style: style?.copyWith(
                color: Color.lerp(
                  scheme.onSurfaceVariant,
                  scheme.onSurface,
                  nearness,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Paints the strip, the panel with the raised tab on it, and the shade of a
/// hovered, pressed or focused tab.
class _TabbedPanelPainter extends CustomPainter {
  _TabbedPanelPainter({
    required this.raisedRect,
    required this.shades,
    required this.stripColor,
    required this.panelColor,
    required this.shadeColor,
    super.repaint,
  });

  final Rect? Function() raisedRect;
  final List<(Rect, double)> Function() shades;
  final Color stripColor;
  final Color panelColor;
  final Color shadeColor;

  /// A tab's outline: round top corners, and at the bottom the inward curves
  /// that spread out onto the panel's top edge. [below] extends it down past
  /// the tab, so it overlaps the panel and no seam shows between them.
  static Path tabShape(Rect tab, {double below = 0}) {
    const join = Radius.circular(TabbedPanel.joinRadius);
    const corner = Radius.circular(TabbedPanel.tabRadius);
    const j = TabbedPanel.joinRadius;
    const r = TabbedPanel.tabRadius;
    final base = tab.bottom;
    return Path()
      ..moveTo(tab.left - j, base + below)
      ..lineTo(tab.left - j, base)
      ..arcToPoint(Offset(tab.left, base - j), radius: join, clockwise: false)
      ..lineTo(tab.left, tab.top + r)
      ..arcToPoint(Offset(tab.left + r, tab.top), radius: corner)
      ..lineTo(tab.right - r, tab.top)
      ..arcToPoint(Offset(tab.right, tab.top + r), radius: corner)
      ..lineTo(tab.right, base - j)
      ..arcToPoint(Offset(tab.right + j, base), radius: join, clockwise: false)
      ..lineTo(tab.right + j, base + below)
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final area = Offset.zero & size;
    canvas.clipRect(area);
    canvas.drawRect(area, Paint()..color = stripColor);

    final tab = raisedRect();
    if (tab == null) return;

    const join = TabbedPanel.joinRadius;
    final top = tab.bottom;
    final paint = Paint()..color = panelColor;

    // Next to the tab a panel corner shrinks, so its curve never meets the
    // join's: the corner and the join turn into one S-shaped edge, then the
    // corner disappears once the tab reaches the panel's side (the tab then
    // covers that corner).
    final leftCorner = (tab.left - join).clamp(0.0, TabbedPanel.panelRadius);
    final rightCorner = (size.width - tab.right - join).clamp(
      0.0,
      TabbedPanel.panelRadius,
    );
    final panel = Path()
      ..addRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTRB(0, top, size.width, size.height),
          topLeft: Radius.circular(leftCorner),
          topRight: Radius.circular(rightCorner),
        ),
      );
    canvas.drawPath(panel, paint);
    final raised = tabShape(tab, below: 1);
    canvas.drawPath(raised, paint);

    // A shade has the outline the tab would have once chosen. So it reaches
    // down past the tab, and wherever that is not panel or the raised tab it
    // is shaded too: for a tab at the panel's side, that fills the panel's
    // round corner under it, and the shade's side goes straight down as the
    // chosen tab's would. Elsewhere the panel's flat top hides the extension.
    final occupied = Path.combine(PathOperation.union, panel, raised);
    for (final (rect, strength) in shades()) {
      canvas.drawPath(
        Path.combine(
          PathOperation.difference,
          tabShape(rect, below: TabbedPanel.panelRadius),
          occupied,
        ),
        Paint()..color = shadeColor.withValues(alpha: strength),
      );
    }
  }

  // The tab places are read at paint time, so paint again on every rebuild.
  @override
  bool shouldRepaint(_TabbedPanelPainter old) => true;
}
