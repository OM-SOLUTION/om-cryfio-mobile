import 'package:flutter/material.dart';

import 'package:om_cryfio/features/notifications/domain/app_notification.dart';
import 'package:om_cryfio/features/sharing/presentation/invitation_card.dart';
import 'package:om_cryfio/ui/file_activity.dart';
import 'package:om_cryfio/ui/theme/app_theme.dart';
import 'package:om_cryfio/ui/widgets/attachment_chip.dart';
import 'package:om_cryfio/ui/widgets/card_action_buttons.dart';
import 'package:om_cryfio/ui/widgets/collaborator_avatars.dart';
import 'package:om_cryfio/ui/widgets/dotted_divider.dart';

/// One notification, laid out like an invitation: a picture on the left (the
/// other person, or an icon for events of the system) and a rounded block with
///
///  - the title, with when it happened on the same line (and a dot while it
///    is unread),
///  - a sentence about it,
///  - the file or folder it is about as a chip, if there is one,
///  - and, for the ones that ask something (restore request, ownership
///    transfer), Reject/Decline and Approve/Accept buttons under a dotted line,
///    or what the user answered once they have.
///
/// Invitations use [InvitationCard]; this card is for every other event.
class NotificationCard extends StatelessWidget {
  const NotificationCard({
    super.key,
    required this.notification,
    required this.now,
    this.onTap,
    this.onAnswer,
  });

  final AppNotification notification;

  /// What "today" is, to write when it happened.
  final DateTime now;

  /// Opens it. The feed marks it as read.
  final VoidCallback? onTap;

  /// The user's answer to a notification that asks something.
  final ValueChanged<NotificationAnswer>? onAnswer;

  static const _padding = 16.0;
  static const _avatarSize = 40.0;

  /// The same as an invitation's, so every block in the feed has the same
  /// corners: the buttons' radius plus the padding.
  static const cardRadius = InvitationCard.cardRadius;

  static final _shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(cardRadius),
  );

  /// The part of the title said after the person's name, or the whole title
  /// when no person is involved.
  @visibleForTesting
  static String verb(NotificationKind kind) => switch (kind) {
    NotificationKind.fileDeleted => ' moved a file to the Recycle Bin',
    NotificationKind.restoreRequested => ' asks to restore a file',
    NotificationKind.restoreApproved => ' approved your request',
    NotificationKind.restoreRejected => ' rejected your request',
    NotificationKind.ownershipProposed => ' wants to make you the owner',
    NotificationKind.collaboratorDeleted => ' deleted their account',
    NotificationKind.newDeviceLogin => 'New login on your account',
    NotificationKind.passwordChanged => 'Your password was changed',
    NotificationKind.quotaWarning => 'Your storage is almost full',
    NotificationKind.invitation => ' invited you',
  };

  /// The sentence under the title. Push messages and emails never carry file
  /// names (NT-12), but the feed is inside the signed-in app, so it can.
  @visibleForTesting
  static String sentence(AppNotification n) => switch (n.kind) {
    NotificationKind.fileDeleted =>
      'It is in the Recycle Bin. You can restore it from there.',
    NotificationKind.restoreRequested =>
      'Asks you to bring this file back from the Recycle Bin.',
    NotificationKind.restoreApproved => 'The file is back in your files.',
    NotificationKind.restoreRejected => 'The file stays in the Recycle Bin.',
    NotificationKind.ownershipProposed =>
      'If you accept, you become the owner and its storage counts against '
          'your quota.',
    NotificationKind.newDeviceLogin =>
      'Signed in on ${n.detail ?? 'a new device'}. If this was not you, '
          'change your password.',
    NotificationKind.passwordChanged =>
      'If this was not you, recover your account now.',
    NotificationKind.quotaWarning =>
      'You used ${n.detail ?? '90%'} of your storage. Free some space to '
          'keep uploading.',
    NotificationKind.collaboratorDeleted =>
      'What they shared with you was removed from Shared.',
    NotificationKind.invitation => '',
  };

  static IconData _icon(AppNotification n) => switch (n.kind) {
    NotificationKind.newDeviceLogin => Icons.devices_outlined,
    NotificationKind.passwordChanged => Icons.lock_reset,
    NotificationKind.quotaWarning => Icons.cloud_queue,
    _ => Icons.notifications_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    final unread = notification.isUnread(now);
    final actor = notification.actor;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (actor != null)
          CollaboratorAvatars(
            collaborators: [actor],
            size: _avatarSize,
            ringColor: scheme.surface,
          )
        else
          _IconCircle(icon: _icon(notification), notification: notification),
        const SizedBox(width: AppSpacing.sm + 2),
        Expanded(
          child: Card(
            margin: EdgeInsets.zero,
            shape: _shape,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.all(_padding),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _titleLine(context, muted, unread),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      sentence(notification),
                      style: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
                    ),
                    if (notification.itemName != null) ...[
                      const SizedBox(height: AppSpacing.md - 2),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: AttachmentChip(name: notification.itemName!),
                      ),
                    ],
                    ..._answerArea(context, muted),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// The title and when it happened on one line, on one baseline. A long name
  /// is cut with "…" so what they did always stays visible.
  Widget _titleLine(BuildContext context, TextStyle? muted, bool unread) {
    final theme = Theme.of(context);
    final actor = notification.actor;
    final bold = theme.textTheme.bodyMedium?.copyWith(
      fontWeight: FontWeight.w600,
    );

    final Widget title = actor == null
        // No person: the whole title is the bold text.
        ? Text(
            verb(notification.kind),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: bold,
          )
        : LayoutBuilder(
            builder: (context, box) => Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Flexible(
                  child: Text(
                    actor.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: bold,
                  ),
                ),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: box.maxWidth),
                  child: Text(
                    verb(notification.kind),
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
          );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Expanded(child: title),
        const SizedBox(width: AppSpacing.sm),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 120),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (unread) ...[
                Semantics(
                  label: 'Unread',
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary,
                      shape: BoxShape.circle,
                    ),
                    child: const SizedBox.square(dimension: 8),
                  ),
                ),
                const SizedBox(width: AppSpacing.xs + 2),
              ],
              Flexible(
                child: Text(
                  formatActivityTime(notification.at, now),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: muted,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Under a dotted line: the buttons while it waits for an answer, or what
  /// the user answered. Nothing for a notification that asks nothing.
  List<Widget> _answerArea(BuildContext context, TextStyle? muted) {
    if (!notification.asksAnswer) return const [];

    final answer = notification.answer;
    final Widget content;
    if (answer != null) {
      final (icon, text) = switch (answer) {
        NotificationAnswer.accepted => (Icons.check, 'Accepted'),
        NotificationAnswer.approved => (Icons.check, 'Approved'),
        NotificationAnswer.declined => (Icons.close, 'Declined'),
        NotificationAnswer.rejected => (Icons.close, 'Rejected'),
      };
      content = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: muted?.color),
          const SizedBox(width: AppSpacing.xs),
          Text(text, style: muted),
        ],
      );
    } else {
      final restore = notification.kind == NotificationKind.restoreRequested;
      content = CardActionButtons(
        secondaryLabel: restore ? 'Reject' : 'Decline',
        primaryLabel: restore ? 'Approve' : 'Accept',
        onSecondary: () => onAnswer?.call(
          restore ? NotificationAnswer.rejected : NotificationAnswer.declined,
        ),
        onPrimary: () => onAnswer?.call(
          restore ? NotificationAnswer.approved : NotificationAnswer.accepted,
        ),
      );
    }

    return [
      const SizedBox(height: AppSpacing.md),
      const DottedDivider(),
      const SizedBox(height: AppSpacing.md - 2),
      Align(alignment: AlignmentDirectional.centerEnd, child: content),
    ];
  }
}

/// The round icon that stands where a person's picture would be, for events
/// of the system. Security events are red, a full storage is amber.
class _IconCircle extends StatelessWidget {
  const _IconCircle({required this.icon, required this.notification});

  final IconData icon;
  final AppNotification notification;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final status = theme.extension<StatusColors>();

    final (background, foreground) = notification.isSecurity
        ? (scheme.errorContainer, scheme.onErrorContainer)
        : notification.kind == NotificationKind.quotaWarning && status != null
        ? (status.warningContainer, status.onWarningContainer)
        : (scheme.secondaryContainer, scheme.onSecondaryContainer);

    return ExcludeSemantics(
      child: DecoratedBox(
        decoration: BoxDecoration(color: background, shape: BoxShape.circle),
        child: SizedBox.square(
          dimension: NotificationCard._avatarSize,
          child: Icon(icon, size: 20, color: foreground),
        ),
      ),
    );
  }
}
