import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:om_cryfio/features/files/application/download_tracker.dart';
import 'package:om_cryfio/features/files/application/upload_tracker.dart';
import 'package:om_cryfio/ui/theme/app_theme.dart';
import 'package:om_cryfio/ui/widgets/middle_ellipsis_text.dart';

/// The uploads and downloads in progress, as cards at the bottom of the Files
/// screen, above the Add button: one for the upload, one for the download.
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
/// it is being sent. A failed upload stays until dismissed; a finished one goes
/// away by itself.
class UploadBanner extends ConsumerWidget {
  const UploadBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(uploadTrackerProvider);
    if (status == null) return const SizedBox.shrink();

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

/// The download in progress, like [UploadBanner].
class DownloadBanner extends ConsumerWidget {
  const DownloadBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(downloadTrackerProvider);
    if (status == null) return const SizedBox.shrink();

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

/// One transfer as a card: an icon, the file's name, a line saying what is
/// happening, a bar while it [working] (moving when [progress] is null) and a
/// close button once it has ended.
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
  final IconData icon;
  final String text;
  final bool working;

  /// From 0 to 1, or null for a bar that moves without a known end.
  final double? progress;
  final bool failed;

  /// Null while the transfer is still going.
  final VoidCallback? onDismiss;

  /// The card's corner radius. The bar inside is a thin line far from the
  /// corners, so no nested rounded shape needs matching.
  static const radius = 20.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final onCard = failed ? scheme.onErrorContainer : scheme.onSurface;

    return Semantics(
      liveRegion: true,
      container: true,
      label: '$name: $text',
      child: Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.sm),
        child: Card(
          margin: EdgeInsets.zero,
          color: failed ? scheme.errorContainer : scheme.surfaceContainerHigh,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radius),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.md - 2,
              AppSpacing.sm,
              AppSpacing.md - 2,
            ),
            child: Row(
              children: [
                Icon(
                  icon,
                  color: failed ? scheme.onErrorContainer : scheme.primary,
                ),
                const SizedBox(width: AppSpacing.sm + 2),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      MiddleEllipsisText(
                        name,
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: onCard,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        text,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: failed
                              ? scheme.onErrorContainer
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                      if (working) ...[
                        const SizedBox(height: AppSpacing.sm),
                        LinearProgressIndicator(value: progress),
                      ],
                    ],
                  ),
                ),
                if (onDismiss != null)
                  IconButton(
                    tooltip: 'Dismiss',
                    icon: Icon(Icons.close, color: onCard),
                    onPressed: onDismiss,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
