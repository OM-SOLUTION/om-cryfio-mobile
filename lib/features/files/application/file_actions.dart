import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:om_cryfio/features/files/application/download_tracker.dart';
import 'package:om_cryfio/features/files/application/files_providers.dart';
import 'package:om_cryfio/core/network/api_response.dart';
import 'package:om_cryfio/features/files/application/recycle_bin_actions.dart';
import 'package:om_cryfio/features/files/data/resources_providers.dart';
import 'package:om_cryfio/features/files/domain/file_item.dart';
import 'package:om_cryfio/features/files/presentation/move_target_screen.dart';
import 'package:om_cryfio/features/sharing/domain/sharing.dart';
import 'package:om_cryfio/ui/widgets/coming_soon.dart';
import 'package:om_cryfio/ui/widgets/name_dialog.dart';

/// Everything a file or folder menu can do.
enum FileAction {
  download,
  share,
  copy,
  rename,
  move,
  uploadNewVersion,
  showVersionHistory,
  toggleFavorite,
  showDetails,
  transferOwnership,
  moveToRecycleBin,
}

/// The actions in a file's menu, in the order they appear.
const fileMenuActions = [
  FileAction.download,
  FileAction.share,
  FileAction.copy,
  FileAction.rename,
  FileAction.move,
  FileAction.uploadNewVersion,
  FileAction.showVersionHistory,
  FileAction.toggleFavorite,
  FileAction.showDetails,
  FileAction.transferOwnership,
  FileAction.moveToRecycleBin,
];

/// The actions in a folder's menu, in the order they appear. Folders cannot be
/// downloaded or copied, and have no versions.
const folderMenuActions = [
  FileAction.share,
  FileAction.rename,
  FileAction.move,
  FileAction.toggleFavorite,
  FileAction.showDetails,
  FileAction.transferOwnership,
  FileAction.moveToRecycleBin,
];

// What an Editor may do, and what a Viewer may do, of the actions above.
const _editorActions = {
  FileAction.download,
  FileAction.copy,
  FileAction.rename,
  FileAction.move,
  FileAction.uploadNewVersion,
  FileAction.showVersionHistory,
  FileAction.toggleFavorite,
  FileAction.showDetails,
  FileAction.moveToRecycleBin,
};
const _viewerActions = {
  FileAction.download,
  FileAction.copy,
  FileAction.showVersionHistory,
  FileAction.toggleFavorite,
  FileAction.showDetails,
};

/// The actions in the menu of [item] for someone who holds [role] on it, in the
/// order they appear. Left out, or for the Owner, that is all of them: sharing
/// and transferring belong to the Owner alone.
List<FileAction> menuActionsFor(FileItem item, {ShareRole? role}) {
  final all = item.isFolder ? folderMenuActions : fileMenuActions;
  return switch (role) {
    null || ShareRole.owner => all,
    ShareRole.editor => [
      for (final action in all)
        if (_editorActions.contains(action)) action,
    ],
    ShareRole.viewer => [
      for (final action in all)
        if (_viewerActions.contains(action)) action,
    ],
  };
}

/// What happens when a menu action is chosen. Download, Rename, Move and Move
/// to Recycle Bin are real; every other method is a placeholder that says "Coming soon":
/// replace its body with the real behavior. The roles listed are who may use
/// the action.
class FileActions {
  const FileActions();

  /// Downloads and decrypts the file on the phone and opens it, as tapping it
  /// does. It is not saved to the phone's storage: decrypted files do not stay
  /// (SC-04). Files only. Owner, Editor, Viewer. A sample item (no id) says
  /// "Coming soon".
  void download(BuildContext context, FileItem item) {
    final id = item.id;
    if (id == null || item.isFolder) {
      showComingSoon(context);
      return;
    }
    unawaited(downloadAndOpen(context, id: id, name: item.name));
  }

  /// Opens sharing: invite people, set their roles, revoke access. Owner.
  void share(BuildContext context, FileItem item) => showComingSoon(context);

  /// Makes a new file in the user's own storage: decrypts the source and
  /// encrypts it again under a new key. Files only. Owner, Editor, Viewer.
  void copy(BuildContext context, FileItem item) => showComingSoon(context);

  /// Asks for a new name and renames the item, then reloads the folders shown.
  /// Owner, Editor (the backend lets only the owner rename for now). A sample
  /// item (no id) says "Coming soon".
  void rename(BuildContext context, FileItem item) =>
      unawaited(_rename(context, item));

  Future<void> _rename(BuildContext context, FileItem item) async {
    final id = item.id;
    if (id == null) {
      showComingSoon(context);
      return;
    }
    final container = ProviderScope.containerOf(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);

    final name = await showDialog<String>(
      context: context,
      builder: (_) => NameDialog(
        title: item.isFolder ? 'Rename folder' : 'Rename file',
        actionLabel: 'Rename',
        initialName: item.name,
        keepExtension: !item.isFolder,
      ),
    );
    if (name == null || name == item.name) return;

    try {
      await container.read(filesRepositoryProvider).rename(id: id, name: name);
    } on ApiException catch (error) {
      final gone = error.code == ApiErrorCode.notFound;
      messenger.showSnackBar(
        SnackBar(
          content: Text(gone ? 'This item no longer exists.' : error.message),
        ),
      );
      // A missing item is taken off the list; any other failure leaves it.
      if (!gone) return;
    }
    // The item may be in any folder that is open, so reload them all.
    container.invalidate(folderItemsProvider);
  }

  /// Lets the user choose a folder (or the top level) and moves the item there,
  /// then reloads the folders shown. Owner; an Editor only inside the shared
  /// folder they were given (the backend lets only the owner move for now). A
  /// sample item (no id) says "Coming soon".
  void move(BuildContext context, FileItem item) =>
      unawaited(_move(context, item));

  Future<void> _move(BuildContext context, FileItem item) async {
    final id = item.id;
    if (id == null) {
      showComingSoon(context);
      return;
    }
    final container = ProviderScope.containerOf(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);

    final target = await pickMoveDestination(context, item);
    if (target == null || target.folderId == item.parentId) return;

    String message;
    try {
      await container
          .read(resourceApiProvider)
          .move(id: id, parentFolderId: target.folderId);
      message = 'Moved to "${target.name}".';
    } on ApiException catch (error) {
      message = error.code == ApiErrorCode.notFound
          ? 'This item or that folder no longer exists.'
          : error.message;
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
    // It left one folder and arrived in another: reload every folder shown.
    container.invalidate(folderItemsProvider);
  }

  /// Uploads a new version of the file. Files only. Owner, Editor.
  void uploadNewVersion(BuildContext context, FileItem item) =>
      showComingSoon(context);

  /// Lists the file's versions and restores one. Files only. Everyone can look;
  /// Owner and Editor can restore.
  void showVersionHistory(BuildContext context, FileItem item) =>
      showComingSoon(context);

  /// Adds the item to the user's favorites, or removes it. Owner, Editor,
  /// Viewer.
  void toggleFavorite(BuildContext context, FileItem item) =>
      showComingSoon(context);

  /// Shows size, owner, dates and who the item is shared with. Owner, Editor,
  /// Viewer.
  void showDetails(BuildContext context, FileItem item) =>
      showComingSoon(context);

  /// Proposes a new owner, who has to accept. Owner.
  void transferOwnership(BuildContext context, FileItem item) =>
      showComingSoon(context);

  /// Moves the item to the Recycle Bin, where it stays for 7 days, with an Undo
  /// in the snack bar. Owner, Editor (the backend lets only the owner for now).
  /// The backend takes files only, so a folder says so. A sample item (no id)
  /// says "Coming soon".
  void moveToRecycleBin(BuildContext context, FileItem item) {
    final id = item.id;
    if (id == null) {
      showComingSoon(context);
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    if (item.isFolder) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Only files can go to the Recycle Bin for now.'),
          ),
        );
      return;
    }
    unawaited(
      RecycleBinActions.moveIn(
        ProviderScope.containerOf(context, listen: false),
        messenger,
        id: id,
        name: item.name,
      ),
    );
  }

  /// Runs [action] on [item].
  void run(BuildContext context, FileAction action, FileItem item) {
    switch (action) {
      case FileAction.download:
        download(context, item);
      case FileAction.share:
        share(context, item);
      case FileAction.copy:
        copy(context, item);
      case FileAction.rename:
        rename(context, item);
      case FileAction.move:
        move(context, item);
      case FileAction.uploadNewVersion:
        uploadNewVersion(context, item);
      case FileAction.showVersionHistory:
        showVersionHistory(context, item);
      case FileAction.toggleFavorite:
        toggleFavorite(context, item);
      case FileAction.showDetails:
        showDetails(context, item);
      case FileAction.transferOwnership:
        transferOwnership(context, item);
      case FileAction.moveToRecycleBin:
        moveToRecycleBin(context, item);
    }
  }
}

final fileActionsProvider = Provider<FileActions>((ref) {
  return const FileActions();
});
