import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:om_cryfio/features/files/application/download_tracker.dart';
import 'package:om_cryfio/features/files/application/upload_tracker.dart';
import 'package:om_cryfio/ui/theme/app_theme.dart';
import 'package:om_cryfio/ui/widgets/app_toast.dart';
import 'package:om_cryfio/ui/widgets/status_banner.dart';

/// The uploads and downloads in progress, as cards at the bottom of the Files
/// screen, above the Add button: one for the upload, one for the download. A
/// transfer that has ended is no card any more: its result is a toast.
class TransferBanners extends StatelessWidget {
  const TransferBanners({super.key});

  @override
  Widget build(BuildContext context) {
    return const Column(
      mainAxisSize: MainAxisSize.min,
      children: [DownloadBanner(), UploadBanner()],
    );
  }
}

/// The upload in progress: the file's name, what is happening, and a bar while
/// it is being sent.
class UploadBanner extends ConsumerWidget {
  const UploadBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(uploadTrackerProvider);
    // Once it has ended, the result is a toast (see [announceTransferResults]).
    if (status == null || !status.active) return const SizedBox.shrink();

    final (icon, text) = switch (status.phase) {
      UploadPhase.encrypting => (Icons.lock_outline, 'Encrypting…'),
      UploadPhase.sending => (
        Icons.cloud_upload_outlined,
        'Sending ${((status.progress ?? 0) * 100).floor()}%',
      ),
      UploadPhase.finishing => (Icons.cloud_sync_outlined, 'Finishing…'),
      UploadPhase.done => (Icons.check_circle_outline, 'Uploaded'),
      UploadPhase.failed => (
        Icons.error_outline,
        status.error ?? 'The upload failed.',
      ),
    };

    return TransferCard(
      name: status.name,
      icon: icon,
      text: text,
      working: status.active,
      progress: status.phase == UploadPhase.sending ? status.progress : null,
      failed: status.phase == UploadPhase.failed,
      onDismiss: status.active
          ? null
          : ref.read(uploadTrackerProvider.notifier).dismiss,
    );
  }
}

/// Shows how a transfer ended as a toast: "Uploaded", or why it failed (and a
/// finished download says nothing, as the file opens). Call it once from a
/// widget that outlives the Files screen, such as the app shell: it listens to
/// both trackers.
void announceTransferResults(WidgetRef ref) {
  ref.listen(uploadTrackerProvider, (previous, status) {
    if (status == null || status.active || previous?.phase == status.phase) {
      return;
    }
    final failed = status.phase == UploadPhase.failed;
    AppToast.show(
      failed ? (status.error ?? 'The upload failed.') : 'Uploaded',
      kind: failed ? StatusKind.error : StatusKind.success,
      title: status.name,
      titleIsFileName: true,
      onClosed: ref.read(uploadTrackerProvider.notifier).dismiss,
    );
  });
  ref.listen(downloadTrackerProvider, (previous, status) {
    if (status == null || status.active || previous?.phase == status.phase) {
      return;
    }
    if (status.phase != DownloadPhase.failed) return;
    AppToast.show(
      status.error ?? 'The download failed.',
      kind: StatusKind.error,
      title: status.name,
      titleIsFileName: true,
      onClosed: ref.read(downloadTrackerProvider.notifier).dismiss,
    );
  });
}

/// The download in progress, like [UploadBanner].
class DownloadBanner extends ConsumerWidget {
  const DownloadBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(downloadTrackerProvider);
    if (status == null || !status.active) return const SizedBox.shrink();

    final (icon, text) = switch (status.phase) {
      DownloadPhase.downloading => (
        Icons.cloud_download_outlined,
        status.progress == null
            ? 'Downloading…'
            : 'Downloading ${(status.progress! * 100).floor()}%',
      ),
      DownloadPhase.decrypting => (Icons.lock_open_outlined, 'Decrypting…'),
      DownloadPhase.opening => (Icons.open_in_new, 'Opening…'),
      DownloadPhase.done => (Icons.check_circle_outline, 'Opened'),
      DownloadPhase.failed => (
        Icons.error_outline,
        status.error ?? 'The download failed.',
      ),
    };

    return TransferCard(
      name: status.name,
      icon: icon,
      text: text,
      working: status.active,
      progress: status.phase == DownloadPhase.downloading
          ? status.progress
          : null,
      failed: status.phase == DownloadPhase.failed,
      onDismiss: status.active
          ? null
          : ref.read(downloadTrackerProvider.notifier).dismiss,
    );
  }
}

/// One transfer as a [StatusBanner], so it looks like every other status
/// message: while it is going on, the soft blue kind with [icon] (what is
/// happening) on its tile, the file's name as the title, a line saying what is
/// happening and a bar in the kind's accent color ([progress], or moving when it
/// is null); when it has ended, the green kind with a double check, or the red
/// kind with the prohibited icon and the reason. A close button shows once it
/// has ended, as [onDismiss] is only given then.
class TransferCard extends StatelessWidget {
  const TransferCard({
    super.key,
    required this.name,
    required this.icon,
    required this.text,
    required this.working,
    required this.progress,
    required this.failed,
    required this.onDismiss,
  });

  final String name;

  /// What is happening, shown while [working]. Once the transfer has ended the
  /// banner's own icon for its kind is used.
  final IconData icon;
  final String text;
  final bool working;

  /// From 0 to 1, or null for a bar that moves without a known end.
  final double? progress;
  final bool failed;

  /// Null while the transfer is still going.
  final VoidCallback? onDismiss;

  /// The kind the card has in each state.
  StatusKind get kind => failed
      ? StatusKind.error
      : working
      ? StatusKind.info
      : StatusKind.success;

  @override
  Widget build(BuildContext context) {
    final tone = StatusBanner.toneIn(Theme.of(context), kind);

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: StatusBanner(
        kind: kind,
        title: name,
        titleIsFileName: true,
        message: text,
        icon: working ? icon : null,
        footer: working
            ? ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 4,
                  color: tone.accent,
                  backgroundColor: tone.accent.withValues(alpha: 0.2),
                ),
              )
            : null,
        onDismiss: onDismiss,
      ),
    );
  }
}
