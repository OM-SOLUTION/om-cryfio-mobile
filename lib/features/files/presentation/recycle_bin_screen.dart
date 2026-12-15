import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:om_cryfio/core/network/api_response.dart';
import 'package:om_cryfio/features/files/application/files_providers.dart';
import 'package:om_cryfio/features/files/application/recycle_bin_actions.dart';
import 'package:om_cryfio/features/files/data/files_api.dart';
import 'package:om_cryfio/ui/theme/app_theme.dart';
import 'package:om_cryfio/ui/widgets/anchored_menu.dart';
import 'package:om_cryfio/ui/widgets/empty_state.dart';
import 'package:om_cryfio/ui/widgets/file_list_tile.dart';

/// The files the user deleted, each with how long it has left before the
/// backend deletes it for good (7 days after it was deleted). Each row's menu
/// restores the file to its folder or deletes it for good. Opened from the
/// Files screen's top bar.
class RecycleBinScreen extends ConsumerWidget {
  const RecycleBinScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(recycleBinItemsProvider);
    final now = DateTime.now();
    // The bottom bar floats over the list.
    final bottom = MediaQuery.paddingOf(context).bottom;

    return Scaffold(
      appBar: AppBar(title: const Text('Recycle Bin')),
      body: items.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => EmptyState(
          icon: Icons.cloud_off_outlined,
          title: 'Could not load the Recycle Bin',
          message: error is ApiException
              ? error.message
              : 'Something went wrong.',
          action: FilledButton(
            onPressed: () => ref.invalidate(recycleBinItemsProvider),
            child: const Text('Try again'),
          ),
        ),
        data: (files) => RefreshIndicator(
          onRefresh: () => ref.refresh(recycleBinItemsProvider.future),
          child: files.isEmpty
              // Scrollable, so pulling to refresh works on the empty page too.
              ? ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.only(bottom: bottom),
                  children: const [
                    SizedBox(height: AppSpacing.xl),
                    EmptyState(
                      icon: Icons.delete_outline,
                      title: 'The Recycle Bin is empty',
                      message:
                          'Files you delete stay here for 7 days, then they '
                          'are deleted for good.',
                    ),
                  ],
                )
              : ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.only(bottom: AppSpacing.md + bottom),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.md,
                        AppSpacing.sm,
                        AppSpacing.md,
                        AppSpacing.sm,
                      ),
                      child: Text(
                        'Files are deleted for good 7 days after they are '
                        'moved here.',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                    for (final file in files)
                      FileListTile(
                        name: file.name,
                        kind: fileKindForName(file.name),
                        details: _timeLeft(file.daysLeft(now)),
                        menu: _RecycledFileMenuButton(file: file),
                      ),
                  ],
                ),
        ),
      ),
    );
  }

  static String _timeLeft(int days) => switch (days) {
    0 => 'Deleted for good today',
    1 => 'Deleted for good in 1 day',
    _ => 'Deleted for good in $days days',
  };
}

enum _BinAction { restore, deleteForever }

/// The ⋮ button of a deleted file: Restore, or Delete for good.
class _RecycledFileMenuButton extends StatelessWidget {
  const _RecycledFileMenuButton({required this.file});

  final RecycledFile file;

  Future<void> _open(BuildContext context) async {
    final button = context.findRenderObject()! as RenderBox;
    final container = ProviderScope.containerOf(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);

    final action = await showAnchoredMenu<_BinAction>(
      context,
      anchor: button.localToGlobal(Offset.zero) & button.size,
      items: const [
        MenuItemData(
          value: _BinAction.restore,
          label: 'Restore',
          icon: Icons.restore,
        ),
        MenuItemData(
          value: _BinAction.deleteForever,
          label: 'Delete for good…',
          icon: Icons.delete_forever_outlined,
          destructive: true,
          dividerBefore: true,
        ),
      ],
    );
    if (action == null || !context.mounted) return;

    switch (action) {
      case _BinAction.restore:
        await RecycleBinActions.restore(
          container,
          messenger,
          id: file.id,
          name: file.name,
        );
      case _BinAction.deleteForever:
        if (!await confirmDeleteForever(context, file.name)) return;
        await RecycleBinActions.deleteForever(
          container,
          messenger,
          id: file.id,
          name: file.name,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'More options for ${file.name}',
      icon: const Icon(Icons.more_vert),
      onPressed: () => _open(context),
    );
  }
}
