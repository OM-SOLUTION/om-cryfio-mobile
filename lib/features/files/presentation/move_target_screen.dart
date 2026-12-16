import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:om_cryfio/core/network/api_response.dart';
import 'package:om_cryfio/features/files/application/files_providers.dart';
import 'package:om_cryfio/features/files/domain/file_item.dart';
import 'package:om_cryfio/ui/theme/app_theme.dart';
import 'package:om_cryfio/ui/widgets/empty_state.dart';
import 'package:om_cryfio/ui/widgets/file_list_tile.dart';

/// Where an item is moved to: a folder, or the top level when [folderId] is
/// null.
final class MoveDestination {
  const MoveDestination(this.folderId, this.name);

  final String? folderId;
  final String name;
}

/// Lets the user choose where [item] goes, over the whole screen. Null when
/// they cancel.
Future<MoveDestination?> pickMoveDestination(
  BuildContext context,
  FileItem item,
) {
  return Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute<MoveDestination>(
      fullscreenDialog: true,
      builder: (_) => MoveTargetScreen(item: item),
    ),
  );
}

/// Browses folders, starting at the top level, and moves [item] into the one
/// shown when "Move here" is tapped. Only folders are listed; a folder being
/// moved is left out, so it cannot be moved into itself or below itself.
class MoveTargetScreen extends ConsumerStatefulWidget {
  const MoveTargetScreen({super.key, required this.item});

  final FileItem item;

  @override
  ConsumerState<MoveTargetScreen> createState() => _MoveTargetScreenState();
}

class _MoveTargetScreenState extends ConsumerState<MoveTargetScreen> {
  // The folders opened so far, from the top level down to the one shown.
  final _path = [const MoveDestination(null, 'My files')];

  MoveDestination get _current => _path.last;

  void _openFolder(FileItem folder) =>
      setState(() => _path.add(MoveDestination(folder.id, folder.name)));

  void _up() => setState(_path.removeLast);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final items = ref.watch(folderItemsProvider(_current.folderId));
    final alreadyHere = _current.folderId == widget.item.parentId;
    final atTop = _path.length == 1;

    // The system back button goes up a folder before it closes the screen.
    return PopScope(
      canPop: atTop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _up();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: atTop
              ? IconButton(
                  tooltip: 'Cancel',
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                )
              : IconButton(
                  tooltip: 'Up a folder',
                  icon: const Icon(Icons.arrow_back),
                  onPressed: _up,
                ),
          title: Text(_current.name, overflow: TextOverflow.ellipsis),
        ),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.sm,
                AppSpacing.md,
                AppSpacing.sm,
              ),
              child: Text(
                'Choose where to move "${widget.item.name}".',
                style: theme.textTheme.bodyMedium,
              ),
            ),
            Expanded(
              child: items.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, _) => EmptyState(
                  icon: Icons.cloud_off_outlined,
                  title: 'Could not load the folders',
                  message: error is ApiException
                      ? error.message
                      : 'Something went wrong.',
                  action: FilledButton(
                    onPressed: () =>
                        ref.invalidate(folderItemsProvider(_current.folderId)),
                    child: const Text('Try again'),
                  ),
                ),
                data: (list) {
                  final folders = [
                    for (final entry in list)
                      if (entry.isFolder && entry.id != widget.item.id) entry,
                  ];
                  if (folders.isEmpty) {
                    return const EmptyState(
                      icon: Icons.folder_open_outlined,
                      title: 'No folders here',
                      message: 'You can move it into this folder.',
                    );
                  }
                  return ListView(
                    padding: const EdgeInsets.only(bottom: AppSpacing.md),
                    children: [
                      for (final folder in folders)
                        FileListTile(
                          name: folder.name,
                          kind: FileKind.folder,
                          onTap: () => _openFolder(folder),
                        ),
                    ],
                  );
                },
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (alreadyHere) ...[
                      Text(
                        'It is already in this folder.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                    ],
                    FilledButton.icon(
                      icon: const Icon(Icons.drive_file_move_outlined),
                      label: const Text('Move here'),
                      onPressed: alreadyHere
                          ? null
                          : () => Navigator.pop(context, _current),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
