import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:om_cryfio/ui/file_activity.dart';
import 'package:om_cryfio/ui/theme/file_type_colors.dart';
import 'package:om_cryfio/ui/widgets/collaborator_avatars.dart';
import 'package:om_cryfio/ui/widgets/dotted_divider.dart';
import 'package:om_cryfio/ui/widgets/file_activity_text.dart';
import 'package:om_cryfio/ui/widgets/file_list_tile.dart';
import 'package:om_cryfio/ui/widgets/middle_ellipsis_text.dart';

/// One file or folder in the grid layout. Every tile is a card with the same
/// padding, in two parts like a list row:
///
///  - the top: a picture with the item's icon, with the name and "size |
///    action" written on it at the bottom and the row's menu button at the end;
///  - the bottom, under a dotted line: the people with access at the start
///    (owner first) and when the last action happened at the end.
///
/// A folder has the very same layout, with the folder icon and color, until
/// there is a rectangular folder picture to put in the top part (see [Folder]).
class FileGridTile extends StatelessWidget {
  const FileGridTile({
    super.key,
    required this.name,
    required this.kind,
    this.details,
    this.activity,
    this.collaborators = const [],
    this.onTap,
    this.onLongPress,
    this.menu,
  });

  final String name;
  final FileKind kind;

  /// A file's size or a folder's file count, written under the name on the
  /// picture, before the last action.
  final String? details;
  final FileActivity? activity;
  final List<Collaborator> collaborators;
  final VoidCallback? onTap;

  /// Called with the screen position where the tile was held, so a menu can
  /// open there. Screen readers get the same thing as a "Show actions" action.
  final ValueChanged<Offset>? onLongPress;

  /// The ⋮ button at the end of the name, drawn white on the picture, which
  /// opens the item's actions. Folders and files both have it.
  final Widget? menu;

  /// Space between a card's edge and its content. A grid needs it to work out
  /// how tall its rows are.
  static const inset = 12.0;

  /// The corner radius of a file's picture.
  static const pictureRadius = 22.0;

  /// The corner radius of the card around it. Outer radius = inner radius +
  /// the gap between them, so the gap looks even round the corner.
  static const cardRadius = pictureRadius + inset;

  static final _cardShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(cardRadius),
  );

  /// Diameter of the people circles at the bottom.
  static const avatarSize = 26.0;

  /// How far the bottom line (the dotted line, the people and the date) is
  /// pulled in from the card's padding, on the sides and at the bottom, so the
  /// people circle sits as far from the card's rounded corner on both sides:
  /// outer radius = inner radius + gap, which gives gap = [cardRadius] -
  /// [avatarSize] / 2, and [inset] of it is the padding already.
  static const barInset = cardRadius - avatarSize / 2 - inset;

  /// Width divided by height of a card's picture: a wide rectangle, half as
  /// tall as the 1.2 it was.
  static const filePictureAspect = 2.4;

  /// The space between the picture and the dotted line under it, and also the
  /// space between the text written at the bottom of the picture and the
  /// picture's edge, so the same room is above the line as under the text.
  static const gap = 14.0;

  // The space between the dotted line and the line of people and date: the same
  // as the space above the line, so the line sits in the middle of its room.
  static const _barGap = gap;

  /// How tall the line of people and date is: the people circles, or the date
  /// when large text makes it taller.
  static double barLineHeight(TextScaler scaler) =>
      math.max(avatarSize, scaler.scale(12) * 1.4);

  /// How tall everything under the picture is: the gap, the dotted line, the
  /// people and date line and the room below it. A grid needs it to work out
  /// how tall its rows are.
  static double bottomBarHeight(TextScaler scaler) =>
      gap + DottedDivider.height + _barGap + barLineHeight(scaler) + barInset;

  // The ⋮ button's size.
  static const _menuSize = 40.0;

  // The most the text on a picture grows with the system's text size, since the
  // picture has a fixed size.
  static const _overlayMaxScale = 1.3;

  // How tall the dark fade behind the text at the bottom of a picture is.
  static const _fadeHeight = 110.0;

  // The icon's height as a share of the picture's.
  static const _iconShare = 0.45;

  /// Where a file's icon goes in a picture [pictureHeight] high: its top and
  /// its height. The icon is always exactly in the middle of the picture, at a
  /// fixed share of its height. The name and size are written over the
  /// picture's bottom edge, at the start, so a long one can reach under it.
  @visibleForTesting
  static (double top, double height) iconBox(double pictureHeight) {
    final height = pictureHeight * _iconShare;
    return ((pictureHeight - height) / 2, height);
  }

  String get _label => [
    name,
    ...FileActivityText.parts(details, activity, DateTime.now()),
    ?CollaboratorAvatars.describe(collaborators),
  ].join(', ');

  @override
  Widget build(BuildContext context) {
    final onLongPress = this.onLongPress;

    return Semantics(
      container: true,
      button: onTap != null,
      label: _label,
      // The inner tap targets are hidden from screen readers below, so the
      // tile has to expose its own actions.
      onTap: onTap,
      onLongPressHint: 'Show actions',
      onLongPress: onLongPress == null
          ? null
          : () {
              // No touch point here, so open the menu from the tile's center.
              final box = context.findRenderObject()! as RenderBox;
              onLongPress(box.localToGlobal(box.size.center(Offset.zero)));
            },
      excludeSemantics: true,
      child: GestureDetector(
        onLongPressStart: onLongPress == null
            ? null
            : (details) => onLongPress(details.globalPosition),
        child: _buildCard(context),
      ),
    );
  }

  Widget _buildCard(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final accent = FileTypeColors.forFile(kind, name);
    final background = accent == null
        ? scheme.secondaryContainer
        : FileTypeColors.containerFor(accent, theme.brightness);
    final iconColor = accent == null
        ? scheme.onSecondaryContainer
        : FileTypeColors.iconFor(accent, theme.brightness);
    final subtitle = fileSubtitle(details, activity);

    return Card(
      margin: EdgeInsets.zero,
      shape: _cardShape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(inset),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AspectRatio(
                aspectRatio: filePictureAspect,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: background,
                    borderRadius: BorderRadius.circular(pictureRadius),
                  ),
                  // Clips the fade behind the text to the rounded corners.
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(pictureRadius),
                    child: Stack(
                      children: [
                        // The icon, small, always exactly in the middle of the
                        // picture.
                        Positioned.fill(
                          child: LayoutBuilder(
                            builder: (context, box) {
                              final (top, height) = iconBox(box.maxHeight);
                              return Stack(
                                children: [
                                  Positioned(
                                    left: 0,
                                    right: 0,
                                    top: top,
                                    height: height,
                                    child: FittedBox(
                                      child: Icon(
                                        kind.icon,
                                        size: 64,
                                        color: iconColor,
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                        // A soft dark fade behind the text keeps its white
                        // readable on a pale picture.
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          height: _fadeHeight,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.bottomCenter,
                                end: Alignment.topCenter,
                                colors: [
                                  theme.colorScheme.surface.withValues(
                                    alpha: 0.45,
                                  ),
                                  theme.colorScheme.surface.withValues(
                                    alpha: 0,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        // The name and "size | action", with the menu at the end.
                        Positioned(
                          left: inset,
                          right: 0,
                          bottom: gap,
                          child: MediaQuery.withClampedTextScaling(
                            maxScaleFactor: _overlayMaxScale,
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      MiddleEllipsisText(
                                        name,
                                        style: theme.textTheme.titleMedium,
                                      ),
                                      if (subtitle != null)
                                        Text(
                                          subtitle,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.bodySmall,
                                        ),
                                    ],
                                  ),
                                ),
                                if (menu != null)
                                  // The menu button is white on the picture.
                                  Theme(
                                    data: theme.copyWith(
                                      iconButtonTheme: IconButtonThemeData(
                                        style: IconButton.styleFrom(
                                          foregroundColor:
                                              theme.colorScheme.onSurface,
                                        ),
                                      ),
                                    ),
                                    child: SizedBox(
                                      width: _menuSize,
                                      height: _menuSize,
                                      child: menu,
                                    ),
                                  )
                                else
                                  const SizedBox(width: inset),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              _bottomBar(context),
            ],
          ),
        ),
      ),
    );
  }

  /// The bottom of a file card, under the picture.
  Widget _bottomBar(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(barInset, gap, barInset, barInset),
      child: _peopleAndDate(context),
    );
  }

  /// Under a dotted line: the people with access at the start, owner first, and
  /// when the last action happened at the end, as in a list row.
  Widget _peopleAndDate(BuildContext context) {
    final theme = Theme.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final now = DateTime.now();
    final date = activity;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const DottedDivider(),
        const SizedBox(height: _barGap),
        SizedBox(
          height: barLineHeight(scaler),
          child: Row(
            children: [
              CollaboratorAvatars(
                collaborators: Collaborator.group(collaborators),
                size: avatarSize,
                // The card's own color, so the circles look cut out of it.
                ringColor:
                    theme.cardTheme.color ??
                    theme.colorScheme.surfaceContainerLow,
                semanticLabel:
                    CollaboratorAvatars.describe(collaborators) ?? 'Only you',
              ),
              if (date != null)
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: Semantics(
                      label: date.detailedTime(now),
                      excludeSemantics: true,
                      child: Text(
                        date.time(now),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: muted,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
