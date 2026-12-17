import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:om_cryfio/features/notifications/domain/app_notification.dart';
import 'package:om_cryfio/features/sharing/domain/sharing.dart';

/// Example content for screens whose backend does not exist yet (Shared,
/// Notifications), so their layout can still be checked.
///
/// Nothing in the committed code builds one: [devPreviewOverrides] in
/// `dev_tools.dart` does, in the local copy only. Without it
/// [previewContentProvider] is null and those screens show "coming soon".
class PreviewContent {
  const PreviewContent({
    this.notifications,
    this.sharedWithMe,
    this.sharedByMe,
  });

  /// The feed, with times counted back from the given moment.
  final List<AppNotification> Function(DateTime now)? notifications;
  final List<SharedWithMe> Function()? sharedWithMe;
  final List<SharedByMe> Function()? sharedByMe;
}

final previewContentProvider = Provider<PreviewContent?>((ref) => null);
