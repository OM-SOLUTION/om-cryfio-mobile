import 'package:flutter/material.dart';

import 'package:om_cryfio/features/sharing/domain/sharing.dart';
import 'package:om_cryfio/features/sharing/presentation/role_chip.dart';
import 'package:om_cryfio/ui/file_activity.dart';
import 'package:om_cryfio/ui/theme/app_theme.dart';
import 'package:om_cryfio/ui/widgets/attachment_chip.dart';
import 'package:om_cryfio/ui/widgets/card_action_buttons.dart';
import 'package:om_cryfio/ui/widgets/collaborator_avatars.dart';
import 'package:om_cryfio/ui/widgets/dotted_divider.dart';

/// Where an invitation stands.
enum InvitationState {
  /// Waiting for the user's answer.
  pending,

  /// Accepted; access starts once the keys for it are ready.
  preparing,
}

/// An invitation the user received, laid out like a message: the sender's
/// picture on the left and, next to it, a rounded block with
///
///  - the title ("Amina invited you") with when it was sent on the same line,
///  - the sender's message, if there is one, as a short paragraph,
///  - one line "Shared [file] as [role]": the file or folder as a chip (a
///    paperclip and its name, cut off with "…" so it never takes more than the
///    room left) and the role it gives as a chip,
///  - and at the bottom the time left at the start and small Decline and Accept
///    buttons at the end.
///
/// An invitation that has expired can no longer be answered.
class InvitationCard extends StatelessWidget {
  const InvitationCard({
    super.key,
    required this.invitation,
    required this.now,
    this.state = InvitationState.pending,
    this.onAccept,
    this.onDecline,
  });

  final Invitation invitation;

  /// What "today" is, to work out the expiry.
  final DateTime now;
  final InvitationState state;
  final VoidCallback? onAccept;
  final VoidCallback? onDecline;

  static const _padding = 16.0;
  static const _avatarSize = 40.0;

  /// The block's corner radius: the buttons' radius plus the padding (outer
  /// radius = inner radius + gap), so the gap looks even round the button.
  static const cardRadius = CardActionButtons.radius + _padding;

  static final _shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(cardRadius),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final expired = invitation.isExpired(now);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CollaboratorAvatars(
          collaborators: [invitation.from],
          size: _avatarSize,
          ringColor: scheme.surface,
        ),
        const SizedBox(width: AppSpacing.sm + 2),
        Expanded(
          child: Card(
            margin: EdgeInsets.zero,
            shape: _shape,
            child: Padding(
              padding: const EdgeInsets.all(_padding),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // The title, and when it was sent on the same line, with their
                  // text on one baseline although the sizes differ.
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      // A long name is cut off with "…" on one line, so
                      // "invited you" always stays visible after it.
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, box) => Row(
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Flexible(
                                child: Text(
                                  invitation.from.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              // Whole whenever the line has room for it; capped
                              // at the line's width so it can never overflow.
                              ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth: box.maxWidth,
                                ),
                                child: Text(
                                  ' invited you',
                                  maxLines: 1,
                                  softWrap: false,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodyMedium,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      // Never wider than this, so a long date at large text cuts
                      // itself off instead of pushing the title out.
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 120),
                        child: Text(
                          formatActivityTime(invitation.sentAt, now),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: muted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  ..._content(context),
                  if (expired) ...[
                    const SizedBox(height: AppSpacing.md - 2),
                    // An expired invitation cannot be accepted: a new one is
                    // needed.
                    Text(
                      'This invitation has expired. Ask ${invitation.from.name} '
                      'to send a new one.',
                      style: muted,
                    ),
                  ],
                  const SizedBox(height: AppSpacing.md),
                  const DottedDivider(),
                  const SizedBox(height: AppSpacing.md - 2),
                  _bottomLine(context, expired, muted),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// The paragraph, only when the message has a text (an invitation has none),
  /// then the "Shared [file] as [role]" line.
  List<Widget> _content(BuildContext context) {
    final theme = Theme.of(context);
    final message = invitation.message?.trim();

    return [
      if (message != null && message.isNotEmpty) ...[
        Text(
          message,
          maxLines: 5,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
        ),
        const SizedBox(height: AppSpacing.md - 2),
      ],
      _sentence(context),
    ];
  }

  /// "Shared [file] as [role]" on one line, the file and the role as chips. The
  /// file's chip takes the room left and cuts a long name off with "…". With
  /// very large text there is no room for one line, so the pieces wrap.
  Widget _sentence(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium;
    const gap = SizedBox(width: AppSpacing.sm);
    final file = AttachmentChip(name: invitation.itemName);
    final role = RoleChip(invitation.role);

    return LayoutBuilder(
      builder: (context, constraints) {
        // The words and the role chip never shrink, so the line works only if
        // they leave some room for the file's chip; otherwise the pieces wrap.
        final scaler = MediaQuery.textScalerOf(context);
        double textWidth(String text, TextStyle? s) => (TextPainter(
          text: TextSpan(text: text, style: s),
          textDirection: TextDirection.ltr,
          textScaler: scaler,
          maxLines: 1,
        )..layout()).width;

        final chipStyle = Theme.of(context).textTheme.labelMedium;
        final fixed =
            textWidth('Shared', style) +
            textWidth('as', style) +
            // Icon, its gap and the chip's own padding, then the label.
            (14 + 4 + 20) +
            textWidth(invitation.role.label, chipStyle) +
            3 * AppSpacing.sm;
        const fileMinimum = 80.0;

        if (constraints.maxWidth < fixed + fileMinimum) {
          return Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: [
              Text('Shared', style: style),
              file,
              Text('as', style: style),
              role,
            ],
          );
        }

        return Row(
          children: [
            Text('Shared', style: style),
            gap,
            Flexible(child: file),
            gap,
            Text('as', style: style),
            gap,
            role,
          ],
        );
      },
    );
  }

  /// The time left at the start, the answer at the end. They go on two lines
  /// when large text leaves no room side by side.
  Widget _bottomLine(BuildContext context, bool expired, TextStyle? muted) {
    final scheme = Theme.of(context).colorScheme;
    final color = expired ? scheme.error : muted?.color;

    final timeLeft = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          expired ? Icons.timer_off_outlined : Icons.schedule,
          size: 14,
          color: color,
        ),
        const SizedBox(width: AppSpacing.xs),
        Flexible(
          child: Text(
            invitation.timeLeftText(now),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: muted?.copyWith(color: color),
          ),
        ),
      ],
    );

    final Widget? answer = expired ? null : _answer(context, muted);

    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.xs,
      children: [timeLeft, ?answer],
    );
  }

  Widget _answer(BuildContext context, TextStyle? muted) {
    if (state == InvitationState.preparing) {
      // Access starts only when the keys for it are ready.
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.hourglass_top, size: 16, color: muted?.color),
          const SizedBox(width: AppSpacing.xs),
          Flexible(child: Text('Preparing access…', style: muted)),
        ],
      );
    }

    return CardActionButtons(
      secondaryLabel: 'Decline',
      primaryLabel: 'Accept',
      onSecondary: onDecline,
      onPrimary: onAccept,
    );
  }
}
