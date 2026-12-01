import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:om_cryfio/app/router.dart';
import 'package:om_cryfio/features/files/application/file_view_mode.dart';
import 'package:om_cryfio/features/files/application/download_tracker.dart';
import 'package:om_cryfio/features/files/application/file_picker_gateway.dart';
import 'package:om_cryfio/features/files/application/files_providers.dart';
import 'package:om_cryfio/features/files/application/upload_tracker.dart';
import 'package:om_cryfio/features/files/data/datasources/files_api.dart';
import 'package:om_cryfio/features/files/data/services/file_transfer_service.dart';
import 'package:om_cryfio/features/files/domain/file_item.dart';
import 'package:om_cryfio/features/files/presentation/file_action_menu.dart';
import 'package:om_cryfio/features/files/presentation/transfer_banner.dart';
import 'package:om_cryfio/features/keys/presentation/unlock_dialog.dart';
import 'package:om_cryfio/ui/theme/app_theme.dart';
import 'package:om_cryfio/ui/widgets/coming_soon.dart';
import 'package:om_cryfio/ui/widgets/empty_state.dart';
import 'package:om_cryfio/ui/widgets/file_grid_tile.dart';
import 'package:om_cryfio/ui/widgets/file_list_tile.dart';
import 'package:om_cryfio/ui/widgets/pill_surface.dart';
import 'package:om_cryfio/ui/widgets/search_field.dart';
import 'package:om_cryfio/ui/widgets/view_mode_toggle.dart';

// The grid's narrowest tile. Phones get one tile per line, which makes a tile
// close to square and its text readable; wider screens fit more. Lower it for
// more columns.
const _gridMinTileWidth = 340.0;

// Keeps the last row clear of the floating action button.
const _bottomClearance = 96.0;

// The search strip floats over the files, so they start below its height.
const _stripPaddingTop = AppSpacing.sm;
const _stripPaddingBottom = AppSpacing.md;
const _stripHeight =
    _stripPaddingTop + PillSurface.height + _stripPaddingBottom;

// How far down the strip (0 to 1) its background stays fully opaque before it
// starts to fade. Raise it to push the visible background lower.
const _stripSolidUntil = 0.45;

/// What is in one folder: the top level when [folderId] is null, otherwise the
/// folder with that id, named [title] in the app bar. Items come from
/// [folderItemsProvider]; tapping a folder opens it.
class FileBrowserScreen extends ConsumerWidget {
  const FileBrowserScreen({super.key, this.folderId, this.title = 'My files'});

  final String? folderId;
  final String title;

  void _open(BuildContext context, WidgetRef ref, FileItem item) {
    final id = item.id;
    if (id == null) {
      // Sample items have nothing to open.
      showComingSoon(context);
    } else if (item.isFolder) {
      context.push('${AppRoutes.files}/folder/$id', extra: item.name);
    } else {
      _openFile(context, ref, id, item.name);
    }
  }

  /// Opens the encryption key (asking for the password if needed), then
  /// downloads the file, decrypts it and hands it to an app that opens it.
  Future<void> _openFile(
    BuildContext context,
    WidgetRef ref,
    String id,
    String name,
  ) async {
    if (ref.read(downloadTrackerProvider)?.active ?? false) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Wait for the current download to finish.'),
        ),
      );
      return;
    }
    final key = await ensureUnlocked(context, ref);
    if (key == null) return;
    await ref
        .read(downloadTrackerProvider.notifier)
        .start(resourceId: id, name: name, key: key);
  }

  void _showAddSheet(BuildContext context, WidgetRef ref) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.upload_file_outlined),
              title: const Text('Upload file'),
              onTap: () {
                Navigator.pop(sheetContext);
                _uploadFile(context, ref);
              },
            ),
            ListTile(
              leading: const Icon(Icons.create_new_folder_outlined),
              title: const Text('New folder'),
              onTap: () {
                Navigator.pop(sheetContext);
                _newFolder(context, ref);
              },
            ),
          ],
        ),
      ),
    );
  }

  /// Opens the encryption key (asking for the password if needed), lets the
  /// user choose a file and uploads it into this folder. The banner at the
  /// bottom shows how it goes.
  Future<void> _uploadFile(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    if (ref.read(uploadTrackerProvider)?.active ?? false) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Wait for the current upload to finish.')),
      );
      return;
    }

    final key = await ensureUnlocked(context, ref);
    if (key == null || !context.mounted) return;

    final file = await ref.read(filePickerProvider).pick();
    if (file == null || !context.mounted) return;

    // A size the file chooser does not know is checked while reading instead.
    if ((file.size ?? 0) > FileTransferService.maxBytes) {
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('File too large'),
          content: const Text(
            'This version can send files up to 50 MB. Bigger files will come '
            'later.',
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      return;
    }

    await ref
        .read(uploadTrackerProvider.notifier)
        .start(file: file, folderId: folderId, key: key);
  }

  Future<void> _newFolder(BuildContext context, WidgetRef ref) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => const _FolderNameDialog(),
    );
    if (name == null || !context.mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(filesRepositoryProvider)
          .createFolder(name: name, parentFolderId: folderId);
      ref.invalidate(folderItemsProvider(folderId));
    } on FilesApiException catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(fileViewModeProvider);
    final items = ref.watch(folderItemsProvider(folderId));
    void soon() => showComingSoon(context);
    Future<void> refresh() => ref.refresh(folderItemsProvider(folderId).future);
    // The page's own color, so the strip melts into the background.
    final stripColor = Theme.of(context).colorScheme.surface;

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Stack(
        children: [
          // The files fill the whole body and start below the search strip,
          // so they scroll up underneath it.
          Positioned.fill(
            child: items.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => _LoadError(
                message: error is FilesApiException
                    ? error.message
                    : 'Something went wrong.',
                onRetry: () => ref.invalidate(folderItemsProvider(folderId)),
              ),
              data: (list) => list.isEmpty
                  ? const _EmptyFolder()
                  : switch (mode) {
                      ViewMode.list => _ListBody(
                        items: list,
                        onOpen: (item) => _open(context, ref, item),
                        onRefresh: refresh,
                      ),
                      ViewMode.grid => _GridBody(
                        items: list,
                        onOpen: (item) => _open(context, ref, item),
                        onRefresh: refresh,
                      ),
                    },
            ),
          ),
          // The upload in progress, above the Add button.
          const Positioned(
            left: AppSpacing.md,
            right: AppSpacing.md,
            bottom: 88,
            child: TransferBanners(),
          ),
          // The search bar, and next to it the list/grid switch, on a strip
          // that fades from the page color at the top to transparent.
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [stripColor, stripColor.withValues(alpha: 0)],
                  stops: const [_stripSolidUntil, 1],
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  _stripPaddingTop,
                  AppSpacing.md,
                  _stripPaddingBottom,
                ),
                child: Row(
                  children: [
                    Expanded(child: SearchField(onFilter: soon)),
                    const SizedBox(width: AppSpacing.sm),
                    ViewModeToggle(
                      mode: mode,
                      onChanged: ref.read(fileViewModeProvider.notifier).set,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAddSheet(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('Add'),
      ),
    );
  }
}

/// Nothing in this folder yet.
class _EmptyFolder extends StatelessWidget {
  const _EmptyFolder();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.only(top: _stripHeight),
      child: EmptyState(
        icon: Icons.folder_open_outlined,
        title: 'This folder is empty',
        message: 'Tap Add to upload a file or make a folder.',
      ),
    );
  }
}

/// The files could not be loaded, with a way to try again.
class _LoadError extends StatelessWidget {
  const _LoadError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: _stripHeight),
      child: EmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'Could not load your files',
        message: message,
        action: FilledButton(
          onPressed: onRetry,
          child: const Text('Try again'),
        ),
      ),
    );
  }
}

/// Asks for a folder's name and pops it, trimmed, or nothing on cancel. The
/// backend takes up to 255 characters.
class _FolderNameDialog extends StatefulWidget {
  const _FolderNameDialog();

  @override
  State<_FolderNameDialog> createState() => _FolderNameDialogState();
}

class _FolderNameDialogState extends State<_FolderNameDialog> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _controller.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Enter a name.');
    } else if (name.length > 255) {
      setState(() => _error = 'A name can have 255 characters at most.');
    } else {
      Navigator.pop(context, name);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('New folder'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        textInputAction: TextInputAction.done,
        decoration: InputDecoration(labelText: 'Name', errorText: _error),
        onChanged: (_) {
          if (_error != null) setState(() => _error = null);
        },
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Create')),
      ],
    );
  }
}

class _ListBody extends StatelessWidget {
  const _ListBody({
    required this.items,
    required this.onOpen,
    required this.onRefresh,
  });

  final List<FileItem> items;
  final ValueChanged<FileItem> onOpen;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      edgeOffset: _stripHeight,
      onRefresh: onRefresh,
      child: ListView(
        // Pulling works even when the list is short.
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(
          top: _stripHeight,
          bottom: _bottomClearance,
        ),
        children: [
          for (final item in items)
            FileListTile(
              name: item.name,
              kind: item.kind,
              details: item.details,
              activity: item.activity,
              collaborators: item.collaborators,
              onTap: () => onOpen(item),
              menu: FileActionMenuButton(item: item),
            ),
        ],
      ),
    );
  }
}

class _GridBody extends ConsumerWidget {
  const _GridBody({
    required this.items,
    required this.onOpen,
    required this.onRefresh,
  });

  final List<FileItem> items;
  final ValueChanged<FileItem> onOpen;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = AppSpacing.md;
        final columns = math.max(
          1,
          (constraints.maxWidth / _gridMinTileWidth).floor(),
        );
        final tileWidth =
            (constraints.maxWidth - 2 * gap - (columns - 1) * gap) / columns;

        // Every tile, folder or file, is a padded card: a picture, then the
        // bottom line (people and date). That line grows with the user's text
        // size, so the height has to as well.
        const inset = FileGridTile.inset;
        final scaler = MediaQuery.textScalerOf(context);
        final picture =
            (tileWidth - 2 * inset) / FileGridTile.filePictureAspect;
        final tileHeight =
            2 * inset + picture + FileGridTile.bottomBarHeight(scaler);

        final folders = [
          for (final item in items)
            if (item.isFolder) item,
        ];
        final files = [
          for (final item in items)
            if (!item.isFolder) item,
        ];

        Widget grid(List<FileItem> entries, double height) {
          return SliverGrid(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              mainAxisSpacing: gap,
              crossAxisSpacing: gap,
              mainAxisExtent: height,
            ),
            delegate: SliverChildBuilderDelegate(childCount: entries.length, (
              context,
              index,
            ) {
              final item = entries[index];
              return FileGridTile(
                name: item.name,
                kind: item.kind,
                details: item.details,
                activity: item.activity,
                collaborators: item.collaborators,
                onTap: () => onOpen(item),
                onLongPress: (position) {
                  HapticFeedback.mediumImpact();
                  showFileActionMenu(context, ref, item, position & Size.zero);
                },
                // The ⋮ button at the end of the name; holding a card opens the
                // same menu.
                menu: FileActionMenuButton(item: item),
              );
            }),
          );
        }

        return RefreshIndicator(
          edgeOffset: _stripHeight,
          onRefresh: onRefresh,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              if (folders.isNotEmpty)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(gap, _stripHeight, gap, 0),
                  sliver: grid(folders, tileHeight),
                ),
              if (files.isNotEmpty)
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    gap,
                    folders.isEmpty ? _stripHeight : gap,
                    gap,
                    _bottomClearance,
                  ),
                  sliver: grid(files, tileHeight),
                ),
            ],
          ),
        );
      },
    );
  }
}
