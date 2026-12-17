import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:om_cryfio/ui/widgets/app_toast.dart';
import 'package:om_cryfio/ui/widgets/status_banner.dart';
import 'package:om_cryfio/app/router.dart';
import 'package:om_cryfio/core/network/api_response.dart';
import 'package:om_cryfio/features/files/application/file_view_mode.dart';
import 'package:om_cryfio/features/files/application/download_tracker.dart';
import 'package:om_cryfio/features/files/application/file_key.dart';
import 'package:om_cryfio/features/files/application/file_picker_gateway.dart';
import 'package:om_cryfio/features/files/application/files_providers.dart';
import 'package:om_cryfio/features/files/application/upload_service.dart';
import 'package:om_cryfio/features/files/application/upload_tracker.dart';
import 'package:om_cryfio/features/files/domain/file_item.dart';
import 'package:om_cryfio/features/files/presentation/file_action_menu.dart';
import 'package:om_cryfio/features/files/presentation/transfer_banner.dart';
import 'package:om_cryfio/ui/theme/app_theme.dart';
import 'package:om_cryfio/ui/widgets/breadcrumb_bar.dart';
import 'package:om_cryfio/ui/widgets/coming_soon.dart';
import 'package:om_cryfio/ui/widgets/empty_state.dart';
import 'package:om_cryfio/ui/widgets/fab_menu.dart';
import 'package:om_cryfio/ui/widgets/file_grid_tile.dart';
import 'package:om_cryfio/ui/widgets/file_list_tile.dart';
import 'package:om_cryfio/ui/widgets/name_dialog.dart';
import 'package:om_cryfio/ui/widgets/pill_surface.dart';
import 'package:om_cryfio/ui/widgets/search_field.dart';
import 'package:om_cryfio/ui/widgets/view_mode_toggle.dart';

// The grid's narrowest tile. Phones get one tile per line, which makes a tile
// close to square and its text readable; wider screens fit more. Lower it for
// more columns.
const _gridMinTileWidth = 340.0;

// Keeps the last row clear of the floating action button. On top of it, the
// bottom bar's height, which the list runs under.
const _bottomClearance = 96.0;

// The search strip floats over the files, so they start below its height.
const _stripPaddingTop = AppSpacing.sm;
const _stripPaddingBottom = AppSpacing.md;
// Air between the search bar and the breadcrumb under it.
const _breadcrumbGap = AppSpacing.sm;
const _stripHeightRoot =
    _stripPaddingTop + PillSurface.height + _stripPaddingBottom;
const _stripHeightNested =
    _stripHeightRoot + _breadcrumbGap + BreadcrumbBar.height;

/// How tall the search strip is (it has a breadcrumb under it inside a
/// folder), so the lists below start under it.
class _StripHeight extends InheritedWidget {
  const _StripHeight({required this.height, required super.child});

  final double height;

  static double of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_StripHeight>()!.height;

  @override
  bool updateShouldNotify(_StripHeight old) => height != old.height;
}

// How far down the strip (0 to 1) its background stays fully opaque before it
// starts to fade. Raise it to push the visible background lower.
const _stripSolidUntil = 0.45;

/// What is in one folder: the top level when [folderId] is null, otherwise the
/// folder with that id, named [title]. A breadcrumb under the search bar shows
/// the way there ([path]: the names from the top level down to this folder, and
/// a tap on one goes back to it). Items come from
/// [folderItemsProvider]; tapping a folder opens it.
class FileBrowserScreen extends ConsumerWidget {
  const FileBrowserScreen({
    super.key,
    this.folderId,
    this.title = 'My files',
    this.path,
  });

  final String? folderId;
  final String title;

  /// The folder names from the top level down to this one; left out, it is
  /// just [title] inside a folder and nothing at the top level.
  final List<String>? path;

  /// The names the breadcrumb shows, starting with the top level.
  List<String> get _crumbs => [
    'My files',
    ...?path ?? (folderId == null ? null : [title]),
  ];

  void _open(BuildContext context, WidgetRef ref, FileItem item) {
    final id = item.id;
    if (id == null) {
      // Sample items have nothing to open.
      showComingSoon(context);
    } else if (item.isFolder) {
      context.push(
        '${AppRoutes.files}/folder/$id',
        extra: [..._crumbs.skip(1), item.name],
      );
    } else {
      downloadAndOpen(context, id: id, name: item.name);
    }
  }

  /// Opens the encryption key, lets the
  /// user choose a file and uploads it into this folder. The banner at the
  /// bottom shows how it goes.
  Future<void> _uploadFile(BuildContext context, WidgetRef ref) async {
    if (ref.read(uploadTrackerProvider)?.active ?? false) {
      AppToast.show('Wait for the current upload to finish.');
      return;
    }

    final key = await ensureFileKey(context);
    if (key == null || !context.mounted) return;

    final file = await ref.read(filePickerProvider).pick();
    if (file == null || !context.mounted) return;

    // A size the file chooser does not know is checked while reading instead.
    if ((file.size ?? 0) > UploadService.maxFileBytes) {
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('File too large'),
          content: const Text(
            'This version can send files up to 100 MB. Bigger files will come '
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
      builder: (_) =>
          const NameDialog(title: 'New folder', actionLabel: 'Create'),
    );
    if (name == null || !context.mounted) return;

    try {
      await ref
          .read(filesRepositoryProvider)
          .createFolder(name: name, parentFolderId: folderId);
      if (context.mounted) ref.invalidate(folderItemsProvider(folderId));
    } on ApiException catch (error) {
      AppToast.show(error.message, kind: StatusKind.error);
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
    final nested = _crumbs.length > 1;

    return Scaffold(
      // No app bar: the breadcrumb under the search bar names the place and
      // takes the user back up.
      // Below the status bar's margin only; there is no app bar.
      body: _StripHeight(
        height: nested ? _stripHeightNested : _stripHeightRoot,
        child: SafeArea(
          bottom: false,
          child: Stack(
            children: [
              // The files fill the whole body and start below the search strip,
              // so they scroll up underneath it.
              Positioned.fill(
                child: items.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (error, _) => _LoadError(
                    message: error is ApiException
                        ? error.message
                        : kDebugMode
                        ? '$error'
                        : 'Something went wrong.',
                    onRetry: () =>
                        ref.invalidate(folderItemsProvider(folderId)),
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
              Positioned(
                left: AppSpacing.md,
                right: AppSpacing.md,
                bottom: 88 + MediaQuery.paddingOf(context).bottom,
                child: const TransferBanners(),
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
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(child: SearchField(onFilter: soon)),
                            const SizedBox(width: AppSpacing.sm),
                            ViewModeToggle(
                              mode: mode,
                              onChanged: ref
                                  .read(fileViewModeProvider.notifier)
                                  .set,
                            ),
                          ],
                        ),
                        // Only inside a folder: the top level needs no trail.
                        if (nested) ...[
                          const SizedBox(height: _breadcrumbGap),
                          BreadcrumbBar(
                            names: _crumbs,
                            // Back out of as many folders as it takes.
                            onTap: (index) {
                              for (var i = _crumbs.length - 1; i > index; i--) {
                                context.pop();
                              }
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      // Above the bottom bar, which the screen runs under.
      floatingActionButton: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
        // Opens into the two choices, which rise from the button.
        child: FabMenu(
          actions: [
            FabMenuAction(
              icon: Icons.upload_file_outlined,
              label: 'Upload file',
              onPressed: () => _uploadFile(context, ref),
            ),
            FabMenuAction(
              icon: Icons.create_new_folder_outlined,
              label: 'New folder',
              onPressed: () => _newFolder(context, ref),
            ),
          ],
        ),
      ),
    );
  }
}

/// Nothing in this folder yet.
class _EmptyFolder extends StatelessWidget {
  const _EmptyFolder();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: _StripHeight.of(context)),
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
      padding: EdgeInsets.only(top: _StripHeight.of(context)),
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
      edgeOffset: _StripHeight.of(context),
      onRefresh: onRefresh,
      child: ListView(
        // Pulling works even when the list is short.
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.only(
          top: _StripHeight.of(context),
          bottom: _bottomClearance + MediaQuery.paddingOf(context).bottom,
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
          edgeOffset: _StripHeight.of(context),
          onRefresh: onRefresh,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              if (folders.isNotEmpty)
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    gap,
                    _StripHeight.of(context),
                    gap,
                    0,
                  ),
                  sliver: grid(folders, tileHeight),
                ),
              if (files.isNotEmpty)
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    gap,
                    folders.isEmpty ? _StripHeight.of(context) : gap,
                    gap,
                    0,
                  ),
                  sliver: grid(files, tileHeight),
                ),
              // The room at the end, whichever of the two grids is last: clear
              // of the Add button and of the bottom bar the grid runs under.
              SliverToBoxAdapter(
                child: SizedBox(
                  height:
                      _bottomClearance + MediaQuery.paddingOf(context).bottom,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
