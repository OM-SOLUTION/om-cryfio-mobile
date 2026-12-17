import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:om_cryfio/app/preview_content.dart';
import 'package:om_cryfio/features/files/presentation/file_action_menu.dart';
import 'package:om_cryfio/features/sharing/domain/sharing.dart';
import 'package:om_cryfio/features/sharing/presentation/manage_access_sheet.dart';
import 'package:om_cryfio/features/sharing/presentation/role_chip.dart';
import 'package:om_cryfio/ui/theme/app_theme.dart';
import 'package:om_cryfio/ui/widgets/coming_soon.dart';
import 'package:om_cryfio/ui/widgets/empty_state.dart';
import 'package:om_cryfio/ui/widgets/file_list_tile.dart';
import 'package:om_cryfio/ui/widgets/search_field.dart';
import 'package:om_cryfio/ui/widgets/tabbed_panel.dart';

/// What the user shares and what is shared with them, in two tabs: items
/// others shared with the user, and items the user owns that others can reach.
/// Invitations are answered in Notifications.
class SharedScreen extends ConsumerStatefulWidget {
  /// Left out, each list is the preview content's, if there is any (see
  /// [previewContentProvider]); with none, both tabs say it is coming soon.
  const SharedScreen({super.key, this.withMe, this.byMe});

  final List<SharedWithMe>? withMe;
  final List<SharedByMe>? byMe;

  @override
  ConsumerState<SharedScreen> createState() => _SharedScreenState();
}

class _SharedScreenState extends ConsumerState<SharedScreen> {
  // No backend yet: the lists are given or come from the preview content, and
  // are kept here so a change in the access sheet shows its effect. Nothing is
  // sent anywhere.
  late final PreviewContent? _preview = ref.read(previewContentProvider);
  late final bool _comingSoon =
      widget.withMe == null && widget.byMe == null && _preview == null;
  late final List<SharedWithMe> _withMe = [
    ...?widget.withMe ?? _preview?.sharedWithMe?.call(),
  ];
  late final List<SharedByMe> _byMe = [
    ...?widget.byMe ?? _preview?.sharedByMe?.call(),
  ];
  // Called with an item's updated sharing after a change in the access sheet.
  // An item nobody can reach any more drops out of "By me".
  void _byMeChanged(SharedByMe next) {
    setState(() {
      final index = _byMe.indexWhere((e) => e.item.name == next.item.name);
      if (index < 0) return;
      if (next.isShared) {
        _byMe[index] = next;
      } else {
        _byMe.removeAt(index);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final strip = TabbedPanel.stripColor(Theme.of(context).colorScheme);

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        // The app bar has the strip's color, so the tabs sit in one header.
        backgroundColor: strip,
        appBar: AppBar(title: const Text('Shared'), backgroundColor: strip),
        body: TabbedPanel(
          labels: const ['With me', 'By me'],
          children: _comingSoon
              ? const [_ComingSoon(), _ComingSoon()]
              : [
                  _SharedWithMeTab(items: _withMe),
                  _SharedByMeTab(items: _byMe, onChanged: _byMeChanged),
                ],
        ),
      ),
    );
  }
}

/// What each tab shows while sharing has no backend.
class _ComingSoon extends StatelessWidget {
  const _ComingSoon();

  @override
  Widget build(BuildContext context) {
    return const EmptyState(
      icon: Icons.construction_outlined,
      title: 'Coming soon',
      message:
          'Sharing is still being built. Files and folders shared with you, '
          'and the ones you share, will appear here.',
    );
  }
}

/// The search bar above a list, as on the Files screen.
class _SearchRow extends StatelessWidget {
  const _SearchRow({required this.hint});

  final String hint;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.sm,
      ),
      child: SearchField(hint: hint),
    );
  }
}

class _SharedWithMeTab extends StatelessWidget {
  const _SharedWithMeTab({required this.items});

  final List<SharedWithMe> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return const EmptyState(
        icon: Icons.people_outline,
        title: 'Nothing shared with you yet',
        message: 'Files and folders other people share with you appear here.',
      );
    }

    return Column(
      children: [
        const _SearchRow(hint: 'Search shared with me'),
        Expanded(
          child: ListView(
            // Room to scroll clear of the bottom bar, which the list runs under.
            padding: EdgeInsets.only(
              bottom: AppSpacing.lg + MediaQuery.paddingOf(context).bottom,
            ),
            children: [
              for (final shared in items)
                FileListTile(
                  name: shared.item.name,
                  kind: shared.item.kind,
                  details: shared.item.details,
                  activity: shared.item.activity,
                  // The person who shared it is pictured next to the icon.
                  sharedBy: shared.sharedBy,
                  below: RoleChip(shared.role),
                  onTap: () => showComingSoon(context),
                  // What the menu offers depends on the user's role.
                  menu: FileActionMenuButton(
                    item: shared.item,
                    role: shared.role,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SharedByMeTab extends StatelessWidget {
  const _SharedByMeTab({required this.items, required this.onChanged});

  final List<SharedByMe> items;
  final ValueChanged<SharedByMe> onChanged;

  static String _summary(SharedByMe entry) {
    final people = entry.people.length;
    final pending = entry.pending.length;
    return [
      '$people ${people == 1 ? 'person' : 'people'}',
      if (pending > 0) '$pending pending',
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return const EmptyState(
        icon: Icons.ios_share,
        title: "You haven't shared anything",
        message: 'Share a file or folder from its menu and it appears here.',
      );
    }

    final muted = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);

    return Column(
      children: [
        const _SearchRow(hint: 'Search shared by me'),
        Expanded(
          child: ListView(
            // Room to scroll clear of the bottom bar, which the list runs under.
            padding: EdgeInsets.only(
              bottom: AppSpacing.lg + MediaQuery.paddingOf(context).bottom,
            ),
            children: [
              for (final entry in items)
                FileListTile(
                  name: entry.item.name,
                  kind: entry.item.kind,
                  details: entry.item.details,
                  activity: entry.item.activity,
                  collaborators: [for (final p in entry.people) p.person],
                  below: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.manage_accounts_outlined,
                        size: 14,
                        color: muted?.color,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          _summary(entry),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: muted,
                        ),
                      ),
                    ],
                  ),
                  // Tapping the row opens who can reach it.
                  onTap: () =>
                      showManageAccess(context, entry, onChanged: onChanged),
                  menu: FileActionMenuButton(item: entry.item),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
