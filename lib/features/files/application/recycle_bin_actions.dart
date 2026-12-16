import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:om_cryfio/core/network/api_response.dart';
import 'package:om_cryfio/features/files/application/files_providers.dart';
import 'package:om_cryfio/features/settings/application/account_profile_providers.dart';

/// Moving files into and out of the Recycle Bin, shared by the item menu and
/// the Recycle Bin screen. Each one reports in a snack bar on [messenger] and
/// reloads the lists it changed; [container] is the app's, so they still work
/// after the screen that started them has closed.
///
/// The backend takes files only: a folder cannot go to the bin. A file stays
/// there for 7 days, then the backend deletes it for good.
abstract final class RecycleBinActions {
  /// Moves the file [id], named [name], to the Recycle Bin, with an Undo.
  static Future<void> moveIn(
    ProviderContainer container,
    ScaffoldMessengerState messenger, {
    required String id,
    required String name,
  }) async {
    try {
      await container.read(filesApiProvider).moveToRecycleBin(id);
    } on ApiException catch (error) {
      // Not found, or already in the bin (409): either way it is no longer in
      // this folder, so the list is reloaded.
      final gone =
          error.code == ApiErrorCode.notFound ||
          error.code == ApiErrorCode.conflict;
      _say(messenger, gone ? 'This file is no longer here.' : error.message);
      if (gone) _reload(container);
      return;
    }
    _reload(container);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('"$name" moved to the Recycle Bin.'),
          // With an action a snack bar stays until dismissed; this one goes.
          persist: false,
          duration: const Duration(seconds: 6),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () =>
                unawaited(restore(container, messenger, id: id, name: name)),
          ),
        ),
      );
  }

  /// Puts the file [id] back in the folder it was deleted from.
  static Future<void> restore(
    ProviderContainer container,
    ScaffoldMessengerState messenger, {
    required String id,
    required String name,
  }) async {
    try {
      await container.read(filesApiProvider).restore(id);
    } on ApiException catch (error) {
      _say(messenger, switch (error.code) {
        ApiErrorCode.notFound => 'This file is no longer in the Recycle Bin.',
        ApiErrorCode.conflict => 'This file is being deleted for good.',
        _ => error.message,
      });
      _reload(container);
      return;
    }
    _reload(container);
    _say(messenger, '"$name" restored.');
  }

  /// Deletes the file [id] for good. Ask the user first: it cannot be undone.
  static Future<void> deleteForever(
    ProviderContainer container,
    ScaffoldMessengerState messenger, {
    required String id,
    required String name,
  }) async {
    try {
      await container.read(filesApiProvider).deletePermanently(id);
    } on ApiException catch (error) {
      _say(messenger, switch (error.code) {
        ApiErrorCode.notFound => 'This file is no longer in the Recycle Bin.',
        ApiErrorCode.conflict =>
          'This file is still being uploaded. Try again in a few minutes.',
        _ => error.message,
      });
      _reload(container);
      return;
    }
    _reload(container);
    _say(messenger, '"$name" deleted for good.');
  }

  static void _reload(ProviderContainer container) {
    container.invalidate(folderItemsProvider);
    container.invalidate(recycleBinItemsProvider);
    // A file deleted for good frees its storage.
    container.invalidate(accountProfileProvider);
  }

  static void _say(ScaffoldMessengerState messenger, String text) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }
}

/// Asks before deleting [name] for good. True when the user confirms.
Future<bool> confirmDeleteForever(BuildContext context, String name) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) {
      final colors = Theme.of(context).colorScheme;
      return AlertDialog(
        title: const Text('Delete for good?'),
        content: Text(
          '"$name" will be deleted for good. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: colors.error,
              foregroundColor: colors.onError,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      );
    },
  );
  return confirmed ?? false;
}
