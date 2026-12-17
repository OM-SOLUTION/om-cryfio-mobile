import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:om_cryfio/app/preview_content.dart';
import 'package:om_cryfio/features/notifications/application/notifications_providers.dart';
import 'package:om_cryfio/features/notifications/domain/app_notification.dart';
import 'package:om_cryfio/features/notifications/presentation/notification_card.dart';
import 'package:om_cryfio/features/sharing/presentation/invitation_card.dart';
import 'package:om_cryfio/ui/theme/app_theme.dart';
import 'package:om_cryfio/ui/widgets/empty_state.dart';

/// Everything that happened and may need the user, newest first: invitations,
/// restore requests, ownership transfers, security events and the rest. The
/// ones that ask something are answered on their card.
class NotificationsScreen extends ConsumerStatefulWidget {
  /// [now] is for tests; left out, it is the time the screen opened.
  const NotificationsScreen({super.key, this.now});

  final DateTime? now;

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  late final DateTime _now = widget.now ?? DateTime.now();

  @override
  Widget build(BuildContext context) {
    final items = ref.watch(notificationsProvider);
    final feed = ref.read(notificationsProvider.notifier);
    final anyUnread = items.any((n) => n.isUnread(_now));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          IconButton(
            tooltip: 'Mark all as read',
            icon: const Icon(Icons.done_all),
            // Nothing to mark when everything is read.
            onPressed: anyUnread ? feed.markAllRead : null,
          ),
        ],
      ),
      body: items.isEmpty
          ? (ref.watch(previewContentProvider) == null
                // No backend yet, and no example content: say so.
                ? const EmptyState(
                    icon: Icons.construction_outlined,
                    title: 'Coming soon',
                    message:
                        'Notifications are still being built. Invitations, '
                        'requests and security alerts will appear here.',
                  )
                : const EmptyState(
                    icon: Icons.notifications_none,
                    title: 'No notifications',
                    message: 'Invitations, requests and security alerts appear here.',
                  ))
          : ListView.separated(
              // The bottom has room to scroll clear of the bar the list runs under.
              padding: const EdgeInsets.all(AppSpacing.md).copyWith(
                bottom: AppSpacing.md + MediaQuery.paddingOf(context).bottom,
              ),
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
              itemBuilder: (context, index) {
                final item = items[index];
                final invitation = item.invitation;
                if (invitation != null) {
                  return InvitationCard(
                    invitation: invitation,
                    now: _now,
                    state: item.answer == NotificationAnswer.accepted
                        ? InvitationState.preparing
                        : InvitationState.pending,
                    onAccept: () =>
                        feed.answer(item.id, NotificationAnswer.accepted),
                    onDecline: () =>
                        feed.answer(item.id, NotificationAnswer.declined),
                  );
                }
                return NotificationCard(
                  notification: item,
                  now: _now,
                  onTap: () => feed.markRead(item.id),
                  onAnswer: (answer) => feed.answer(item.id, answer),
                );
              },
            ),
    );
  }
}
