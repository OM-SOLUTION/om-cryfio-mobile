import 'package:flutter/material.dart';

import 'package:om_cryfio/ui/theme/status_tones.dart';
import 'package:om_cryfio/ui/widgets/middle_ellipsis_text.dart';

/// What a status message says about: [neutral] is the default grey, [info] a
/// soft secondary blue, then green, orange and red.
enum StatusKind { neutral, info, success, warning, error }

/// A status message as a soft rounded block: the kind's icon on a light tile at
/// the start, a bold title (optional) with the message under it, and a close
/// button at the end when [onDismiss] is given. The colors come from
/// [StatusTones], in the light and the dark theme.
///
/// The banner is as tall as its content needs. Everything you see (the tile,
/// the letters, a bar under them, the close button's tile) is [tileGap] from
/// the banner's edge on every side.
class StatusBanner extends StatelessWidget {
  const StatusBanner({
    super.key,
    required this.message,
    this.kind = StatusKind.info,
    this.title,
    this.titleIsFileName = false,
    this.icon,
    this.footer,
    this.onDismiss,
  });

  final String message;
  final StatusKind kind;

  /// The bold first line. Left out, the message is the only text and is drawn
  /// in the strong text color.
  final String? title;

  /// The title is a file or folder name: one that does not fit is shortened in
  /// the middle and keeps its extension (see [MiddleEllipsisText]).
  final bool titleIsFileName;

  /// Another icon in place of the kind's own, for a state the kind does not say
  /// (a file being encrypted, say).
  final IconData? icon;

  /// Something under the message, such as a progress bar. It should take the
  /// banner's tone from [toneIn]. Its bottom edge is [tileGap] from the
  /// banner's edge.
  final Widget? footer;

  /// Shows a close button that calls this. Left out, there is no button.
  final VoidCallback? onDismiss;

  /// How far everything you see is from the banner's edge, on every side. The
  /// tile's radius plus this gap is the banner's radius (outer radius = inner
  /// radius + gap), so the gap looks even round the tile's corner.
  static const tileGap = 12.0;

  /// The icon's tile, and the icon on it.
  static const tileSize = 36.0;
  static const tileRadius = 10.0;
  static const iconSize = 20.0;

  /// The close button's tile, drawn when it is pressed, is the same size and
  /// radius as the icon's tile and sits the same distance from the edge. Its
  /// touch target is the usual 48, which reaches past the tile into the space
  /// round it.
  static const closeSize = 36.0;
  static const closeRadius = 10.0;
  static const touchTarget = 48.0;

  /// The banner's corner radius.
  static const radius = tileRadius + tileGap;

  /// The empty space a line of text has above its capitals and below its
  /// baseline (measured for Roboto at 14 px with a 20 px line: about 4). The
  /// banner's own padding is that much less than [tileGap] and the tile and the
  /// footer carry it as their own margin, so the letters are [tileGap] from the
  /// edge just as the tile is.
  static const textLeading = 4.0;

  // The space after the icon's tile, and between the text and the close button.
  static const _afterTile = 12.0;
  static const _beforeClose = 8.0;

  // The space between the message and a footer under it.
  static const _beforeFooter = 8.0;

  // How far a 36 tile sits inside the 48 touch target of the close button.
  static const _inset = (touchTarget - closeSize) / 2;

  static IconData iconFor(StatusKind kind) => switch (kind) {
    StatusKind.neutral => Icons.info_outline,
    StatusKind.info => Icons.notifications_off_outlined,
    StatusKind.success => Icons.done_all,
    StatusKind.warning => Icons.warning_amber_rounded,
    StatusKind.error => Icons.block,
  };

  static StatusTone toneIn(ThemeData theme, StatusKind kind) {
    final tones =
        theme.extension<StatusTones>() ??
        (theme.brightness == Brightness.dark
            ? StatusTones.dark
            : StatusTones.light);
    return switch (kind) {
      StatusKind.neutral => tones.neutral,
      StatusKind.info => tones.info,
      StatusKind.success => tones.success,
      StatusKind.warning => tones.warning,
      StatusKind.error => tones.error,
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tone = toneIn(theme, kind);
    final strong = theme.colorScheme.onSurface;
    final dismiss = onDismiss;
    final titleStyle = theme.textTheme.titleSmall?.copyWith(
      color: strong,
      fontWeight: FontWeight.w700,
    );

    // A live region makes screen readers announce the banner when it appears.
    return Semantics(
      container: true,
      liveRegion: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: tone.background,
          borderRadius: BorderRadius.circular(radius),
        ),
        child: Stack(
          children: [
            // The content decides the height: nothing here is a fixed size.
            // (Never an Align or Center in here: they fill a bounded height.)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: tileGap,
                vertical: tileGap - textLeading,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: textLeading),
                    child: ExcludeSemantics(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: tone.tile,
                          borderRadius: BorderRadius.circular(tileRadius),
                        ),
                        child: SizedBox.square(
                          dimension: tileSize,
                          child: Icon(
                            icon ?? iconFor(kind),
                            size: iconSize,
                            color: tone.accent,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: _afterTile),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (title != null)
                          titleIsFileName
                              ? MiddleEllipsisText(title!, style: titleStyle)
                              : Text(title!, style: titleStyle),
                        Text(
                          message,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: title == null ? strong : tone.description,
                          ),
                        ),
                        if (footer != null) ...[
                          const SizedBox(height: _beforeFooter),
                          footer!,
                          // A bar has no empty space under it, so it carries
                          // the same margin a line of text would.
                          const SizedBox(height: textLeading),
                        ],
                      ],
                    ),
                  ),
                  // Room for the close button, which is drawn over it.
                  if (dismiss != null)
                    const SizedBox(width: _beforeClose + closeSize),
                ],
              ),
            ),
            if (dismiss != null)
              // Its 48 touch target sits [tileGap] - 6 from the right edge,
              // so the 36 tile in its middle is [tileGap] from it, and it is
              // centered in whatever height the content makes.
              PositionedDirectional(
                end: tileGap - _inset,
                top: 0,
                bottom: 0,
                child: Center(
                  child: IconButton(
                    tooltip: 'Dismiss',
                    icon: Icon(Icons.close, size: 20, color: tone.close),
                    onPressed: dismiss,
                    style:
                        IconButton.styleFrom(
                          fixedSize: const Size.square(closeSize),
                          minimumSize: const Size.square(closeSize),
                          padding: EdgeInsets.zero,
                          // The layout is the touch target; the tile drawn
                          // when pressed is [closeSize].
                          tapTargetSize: MaterialTapTargetSize.padded,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(closeRadius),
                          ),
                        ).copyWith(
                          // Pressed or hovered, the cross sits on a tile of
                          // the kind's own color.
                          overlayColor: WidgetStateProperty.resolveWith(
                            (states) =>
                                states.contains(WidgetState.pressed) ||
                                    states.contains(WidgetState.hovered) ||
                                    states.contains(WidgetState.focused)
                                ? tone.accent.withValues(alpha: 0.2)
                                : null,
                          ),
                        ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
