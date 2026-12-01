import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:om_cryfio/features/files/application/file_picker_gateway.dart';
import 'package:om_cryfio/features/files/application/files_providers.dart';
import 'package:om_cryfio/features/files/data/datasources/files_api.dart';
import 'package:om_cryfio/features/files/data/datasources/object_store_client.dart';
import 'package:om_cryfio/features/files/data/services/file_transfer_service.dart';
import 'package:om_cryfio/features/keys/application/identity_providers.dart';

enum UploadPhase {
  /// Reading and encrypting the file on the phone.
  encrypting,

  /// Sending the encrypted file.
  sending,

  /// All sent: the server is checking it.
  finishing,
  done,
  failed,
}

/// Where the current upload stands, for the banner on the Files screen.
final class UploadStatus {
  const UploadStatus({
    required this.name,
    required this.folderId,
    required this.phase,
    this.sent = 0,
    this.total = 0,
    this.error,
  });

  final String name;
  final String? folderId;
  final UploadPhase phase;
  final int sent;
  final int total;
  final String? error;

  /// Whether the upload is still going.
  bool get active =>
      phase == UploadPhase.encrypting ||
      phase == UploadPhase.sending ||
      phase == UploadPhase.finishing;

  /// How much of the file has been sent, from 0 to 1, or null when unknown.
  double? get progress => total <= 0 ? null : (sent / total).clamp(0.0, 1.0);

  UploadStatus copyWith({UploadPhase? phase, int? sent, int? total}) =>
      UploadStatus(
        name: name,
        folderId: folderId,
        phase: phase ?? this.phase,
        sent: sent ?? this.sent,
        total: total ?? this.total,
        error: error,
      );
}

/// What to tell the user when an upload fails.
String uploadErrorMessage(Object error) {
  if (error is FilesApiException) {
    // The backend answers a full quota with a plain CONFLICT; the message is
    // all that tells it from other conflicts until it has its own code.
    if (error.code == 'CONFLICT' &&
        error.message.toLowerCase().contains('quota')) {
      return 'Your storage is full. Free some space and try again.';
    }
    return error.message;
  }
  if (error is FileTransferException) return error.message;
  if (error is ObjectStoreException) {
    return 'The file could not be sent. Check your connection and try again.';
  }
  return 'The upload failed. Try again.';
}

/// How the encrypting is run. In the app it runs in another isolate so the
/// screen keeps moving; tests run it in place.
final uploadPrepareProvider =
    Provider<
      Future<PreparedUpload> Function(
        Uint8List plaintext,
        String accountId,
        Uint8List publicKey,
      )
    >(
      (ref) =>
          (plaintext, accountId, publicKey) => Isolate.run(
            () => FileTransferService.prepareUpload(
              plaintext: plaintext,
              accountId: accountId,
              publicKey: publicKey,
            ),
          ),
    );

/// Runs one upload at a time and reports it.
class UploadTracker extends Notifier<UploadStatus?> {
  /// How long "Uploaded" stays on screen. Tests make it shorter.
  static Duration doneVisibleFor = const Duration(seconds: 4);

  Timer? _hideTimer;

  @override
  UploadStatus? build() {
    // A notice that goes away must not fire after the app is gone.
    ref.onDispose(() => _hideTimer?.cancel());
    return null;
  }

  /// Uploads [file] into [folderId] (the top level when null) with the open
  /// key [key]. Does nothing if an upload is already running.
  Future<void> start({
    required PickedFile file,
    required String? folderId,
    required IdentityUnlocked key,
  }) async {
    if (state?.active ?? false) return;
    state = UploadStatus(
      name: file.name,
      folderId: folderId,
      phase: UploadPhase.encrypting,
    );

    try {
      final plaintext = await file.readBytes();
      await ref
          .read(fileTransferServiceProvider)
          .upload(
            plaintext: plaintext,
            fileName: file.name,
            parentFolderId: folderId,
            accountId: key.accountId,
            publicKey: key.identity.publicKey,
            prepare: ref.read(uploadPrepareProvider),
            onProgress: (sent, total) {
              final current = state;
              if (current == null || !current.active) return;
              state = current.copyWith(
                phase: sent >= total
                    ? UploadPhase.finishing
                    : UploadPhase.sending,
                sent: sent,
                total: total,
              );
            },
          );
      final finished = state;
      if (finished == null) return;
      state = finished.copyWith(phase: UploadPhase.done);
      ref.invalidate(folderItemsProvider(folderId));
      _hideLater(state);
    } catch (error) {
      final current = state;
      if (current == null) return;
      state = UploadStatus(
        name: current.name,
        folderId: current.folderId,
        phase: UploadPhase.failed,
        error: uploadErrorMessage(error),
      );
    }
  }

  /// Hides the banner, unless something newer replaced [shown].
  void _hideLater(UploadStatus? shown) {
    _hideTimer?.cancel();
    _hideTimer = Timer(doneVisibleFor, () {
      if (identical(state, shown)) state = null;
    });
  }

  void dismiss() {
    if (!(state?.active ?? false)) state = null;
  }
}

final uploadTrackerProvider = NotifierProvider<UploadTracker, UploadStatus?>(
  UploadTracker.new,
);
