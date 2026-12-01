import 'package:flutter/material.dart';

import 'package:om_cryfio/ui/widgets/middle_ellipsis_text.dart';
import 'package:om_cryfio/ui/file_activity.dart';
import 'package:om_cryfio/ui/file_kind.dart';
import 'package:om_cryfio/ui/widgets/collaborator_avatars.dart';
import 'package:om_cryfio/ui/widgets/dotted_divider.dart';
import 'package:om_cryfio/ui/widgets/file_type_icon.dart';

export 'package:om_cryfio/ui/file_kind.dart';

/// One row in a file or folder list, drawn as a small card.
///
/// Top: the icon, the name with the size and last action under it, and the
/// row's menu at the end. Then a dotted line. Bottom: at the start the [below]
/// chip (such as the user's role), or the people with access when there is
/// none; at the end the date of the last action, short ("Today", "2 days ago").
/// The clock time is left for a details view.
///
/// For something another person shared, give [sharedBy]: their picture goes
/// next to the icon, overlapping it, and the people group is left out, since
/// the owner is the one pictured.
class FileListTile extends StatelessWidget {
  const FileListTile({
    super.key,
    required this.name,
    required this.kind,
    this.details,
    this.activity,
    this.collaborators = const [],
    this.sharedBy,
    this.below,
    this.onTap,
    this.menu,
  });

  final String name;
  final FileKind kind;

  /// The size, or a folder's file count.
  final String? details;
  final FileActivity? activity;

  /// The people with access apart from the owner, who is the user ("You").
  final List<Collaborator> collaborators;

  /// Who shared it with the user. Left out, the user owns it.
  final Collaborator? sharedBy;

  /// The chip at the start of the bottom line, such as the user's role.
  final Widget? below;
  final VoidCallback? onTap;

  /// The row's actions, usually a ⋮ button that opens a menu.
  final Widget? menu;

  /// Space between the card's edge and its content.
  static const padding = 14.0;

  /// The corner radius of the smallest rounded shape that sits in the card's
  /// lower corner: the chip.
  static const _chipRadius = 12.0;

  /// The card's corner radius. Outer radius = inner radius + the gap between
  /// them, so the gap round the chip's corner looks even.
  static const cardRadius = _chipRadius + padding;

  // The ⋮ icon has 12 of space round it (the button is 40 wide, in a 48 slot),
  // so the card gives the menu that much less, which puts the icon as far from
  // the card's edge as the icon on the left.
  static const _menuInset = padding - 12;

  // How far the sharer's picture reaches over the icon, and its size.
  static const _pictureSize = 36.0;
  static const _pictureOverlap = 12.0;

  static final _shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(cardRadius),
  );

  Widget _leading(BuildContext context) {
    final icon = FileTypeIcon(name: name, kind: kind);
    final sharer = sharedBy;
    if (sharer == null) return icon;

    // The picture first and on top, the icon pushed right under its edge.
    const iconLeft = _pictureSize - _pictureOverlap;
    return SizedBox(
      width: iconLeft + FileTypeIcon.size,
      height: FileTypeIcon.size,
      child: Stack(
        children: [
          Positioned(left: iconLeft, child: icon),
          Positioned(
            left: 0,
            top: (FileTypeIcon.size - _pictureSize) / 2,
            child: CollaboratorAvatars(
              collaborators: [sharer],
              size: _pictureSize,
              semanticLabel: 'Shared by ${sharer.name}',
            ),
          ),
        ],
      ),
    );
  }

  String? get _subtitle => fileSubtitle(details, activity);

  /// The chip (or people) at the start and the date at the end. When both do
  /// not fit side by side, as with very large text, the end goes under the
  /// start instead of overflowing.
  Widget _bottomLine(Widget? start, List<Widget> end) {
    final endGroup = end.isEmpty
        ? null
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (i, widget) in end.indexed) ...[
                if (i > 0) const SizedBox(width: 8),
                // The date shrinks (and is cut) before anything overflows.
                widget is Semantics ? Flexible(child: widget) : widget,
              ],
            ],
          );
    if (start == null) {
      return Align(alignment: AlignmentDirectional.centerEnd, child: endGroup);
    }
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 6,
      children: [start, ?endGroup],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final subtitle = _subtitle;

    final people = sharedBy == null && collaborators.isNotEmpty
        ? CollaboratorAvatars(
            collaborators: Collaborator.group(collaborators),
            size: 26,
            semanticLabel: CollaboratorAvatars.describe(collaborators),
          )
        : null;
    final date = activity;

    // The bottom line: the chip (or the people) at the start, the date at the
    // end, with the people before it when the chip took the start.
    final start = below ?? people;
    final end = [
      if (below != null && people != null) people,
      if (date != null)
        Semantics(
          label: date.detailedTime(DateTime.now()),
          excludeSemantics: true,
          child: Text(
            date.time(DateTime.now()),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: muted,
          ),
        ),
    ];
    final hasBottom = start != null || end.isNotEmpty;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      shape: _shape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          // Less room at the end when there is a menu: its button has its own
          // space around the icon.
          padding: EdgeInsetsDirectional.only(
            start: padding,
            top: padding - 4,
            bottom: padding - 2,
            end: menu != null ? _menuInset : padding,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  _leading(context),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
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
                            style: muted,
                          ),
                      ],
                    ),
                  ),
                  ?menu,
                ],
              ),
              if (hasBottom)
                Padding(
                  // The end padding the menu took away, so the line ends where
                  // the card's own padding does.
                  padding: EdgeInsetsDirectional.only(
                    top: 4,
                    end: menu != null ? padding - _menuInset : 0,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const DottedDivider(),
                      const SizedBox(height: 10),
                      _bottomLine(start, end),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
