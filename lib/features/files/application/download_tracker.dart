import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:om_cryfio/core/network/api_response.dart';
import 'package:om_cryfio/features/auth/application/auth_gate.dart';
import 'package:om_cryfio/features/files/application/download_service.dart';
import 'package:om_cryfio/features/files/application/file_key.dart';
import 'package:om_cryfio/features/files/application/file_opener_gateway.dart';
import 'package:om_cryfio/features/files/application/files_providers.dart';
import 'package:om_cryfio/features/files/data/azure_blob_downloader.dart';

enum DownloadPhase {
  /// Reading the encrypted file from the store.
  downloading,

  /// Decrypting it on the phone.
  decrypting,

  /// Handing it to an app that opens it.
  opening,
  done,
  failed,
}

/// Where the current download stands, for the banner on the Files screen.
final class DownloadStatus {
  const DownloadStatus({
    required this.name,
    required this.phase,
    this.received = 0,
    this.total = 0,
    this.error,
  });

  final String name;
  final DownloadPhase phase;
  final int received;
  final int total;
  final String? error;

  bool get active =>
      phase == DownloadPhase.downloading ||
      phase == DownloadPhase.decrypting ||
      phase == DownloadPhase.opening;

  /// How much has arrived, from 0 to 1, or null when the total is unknown.
  double? get progress =>
      total <= 0 ? null : (received / total).clamp(0.0, 1.0);

  DownloadStatus copyWith({DownloadPhase? phase, int? received, int? total}) =>
      DownloadStatus(
        name: name,
        phase: phase ?? this.phase,
        received: received ?? this.received,
        total: total ?? this.total,
        error: error,
      );
}

/// What to tell the user when a download fails.
String downloadErrorMessage(Object error) {
  if (error is ApiException) {
    if (error.code == ApiErrorCode.notFound) {
      return 'This file could not be found. It may have been deleted.';
    }
    if (error.isNetworkError) {
      return 'The file could not be downloaded. Check your connection and try '
          'again.';
    }
    return error.message;
  }
  if (error is DownloadException) return error.message;
  if (error is AzureDownloadException) {
    return 'The file could not be downloaded. Check your connection and try '
        'again.';
  }
  return 'The file could not be opened. Try again.';
}

/// Downloads, decrypts and opens one file at a time and reports it.
class DownloadTracker extends Notifier<DownloadStatus?> {
  /// How long "Opened" stays on screen. Tests make it shorter.
  static Duration doneVisibleFor = const Duration(seconds: 3);

  Timer? _hideTimer;

  @override
  DownloadStatus? build() {
    ref.onDispose(() => _hideTimer?.cancel());
    // Decrypted files do not stay on the phone: clear what an earlier run left,
    // and clear again when the user signs out.
    final opener = ref.read(fileOpenerProvider);
    unawaited(opener.clear());
    ref.listen(authGateProvider, (_, gate) {
      if (gate != AuthGate.signedIn) unawaited(opener.clear());
    });
    return null;
  }

  /// Downloads the file [resourceId], named [name], decrypts it with the open
  /// key [key] and opens it. Does nothing if a download is already running.
  Future<void> start({
    required String resourceId,
    required String name,
    required FileKey key,
  }) async {
    if (state?.active ?? false) return;
    state = DownloadStatus(name: name, phase: DownloadPhase.downloading);

    try {
      final bytes = await ref
          .read(downloadServiceProvider)
          .downloadFile(
            fileId: resourceId,
            identity: key.identity,
            onProgress: (received, total) {
              final current = state;
              if (current == null || !current.active) return;
              // Once everything has arrived the service decrypts it.
              state = current.copyWith(
                phase: received >= total
                    ? DownloadPhase.decrypting
                    : DownloadPhase.downloading,
                received: received,
                total: total,
              );
            },
          );

      final current = state;
      if (current == null) return;
      // Signed out while it was downloading: the opened files were already
      // cleared, so this one is dropped instead of being written and opened.
      if (ref.read(authGateProvider) != AuthGate.signedIn) {
        state = null;
        return;
      }
      state = current.copyWith(phase: DownloadPhase.opening);
      final outcome = await ref
          .read(fileOpenerProvider)
          .open(name: name, bytes: bytes);

      switch (outcome) {
        case OpenOutcome.opened:
          state = state?.copyWith(phase: DownloadPhase.done);
          _hideLater(state);
        case OpenOutcome.noApp:
          _fail(
            'No app on this phone can open this kind of file. The file was not '
            'kept.',
          );
        case OpenOutcome.failed:
          _fail('The file could not be opened.');
      }
    } catch (error) {
      _fail(downloadErrorMessage(error));
    }
  }

  void _fail(String message) {
    final current = state;
    if (current == null) return;
    state = DownloadStatus(
      name: current.name,
      phase: DownloadPhase.failed,
      error: message,
    );
  }

  /// Hides the banner, unless something newer replaced [shown].
  void _hideLater(DownloadStatus? shown) {
    _hideTimer?.cancel();
    _hideTimer = Timer(doneVisibleFor, () {
      if (identical(state, shown)) state = null;
    });
  }

  void dismiss() {
    if (!(state?.active ?? false)) state = null;
  }
}

/// Opens the key, then downloads the file [id], named [name], decrypts it and
/// hands it to an app that opens it; the banner on the Files screen shows how
/// it goes. Used by a tap on a file and by Download in its menu. The decrypted
/// file is not kept (SC-04): there is no saving it to the phone's storage.
Future<void> downloadAndOpen(
  BuildContext context, {
  required String id,
  required String name,
}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  if (container.read(downloadTrackerProvider)?.active ?? false) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Wait for the current download to finish.')),
    );
    return;
  }
  final key = await ensureFileKey(context);
  if (key == null) return;
  await container
      .read(downloadTrackerProvider.notifier)
      .start(resourceId: id, name: name, key: key);
}

final downloadTrackerProvider =
    NotifierProvider<DownloadTracker, DownloadStatus?>(DownloadTracker.new);
