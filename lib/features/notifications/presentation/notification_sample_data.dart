import 'package:om_cryfio/features/notifications/domain/app_notification.dart';
import 'package:om_cryfio/features/sharing/presentation/shared_sample_data.dart';
import 'package:om_cryfio/ui/file_activity.dart';

/// Sample feed: one example of every event, then the invitations (the normal
/// ones and the smallest and largest cases), with times counted back from
/// [now].
List<AppNotification> sampleNotifications(DateTime now) {
  DateTime ago(Duration d) => now.subtract(d);
  const karim = Collaborator('Karim Benali');
  const sara = Collaborator('Sara El Idrissi');
  const omar = Collaborator('Omar Haddad');
  const lina = Collaborator('Lina Moreau');

  final invitations = [...sampleInvitations(), ...edgeCaseInvitations()];

  return [
    // One example of each event.
    AppNotification(
      id: 'file-deleted',
      kind: NotificationKind.fileDeleted,
      at: ago(const Duration(minutes: 12)),
      actor: karim,
      itemName: 'Q3 budget.xlsx',
    ),
    AppNotification(
      id: 'restore-requested',
      kind: NotificationKind.restoreRequested,
      at: ago(const Duration(hours: 1, minutes: 30)),
      actor: karim,
      itemName: 'Q3 budget.xlsx',
    ),
    AppNotification(
      id: 'restore-approved',
      kind: NotificationKind.restoreApproved,
      at: ago(const Duration(hours: 5)),
      read: true,
      actor: sara,
      itemName: 'Team photo.png',
    ),
    AppNotification(
      id: 'restore-rejected',
      kind: NotificationKind.restoreRejected,
      at: ago(const Duration(days: 1, hours: 2)),
      read: true,
      actor: omar,
      itemName: 'Draft v1.docx',
    ),
    AppNotification(
      id: 'ownership-proposed',
      kind: NotificationKind.ownershipProposed,
      at: ago(const Duration(hours: 3)),
      actor: lina,
      itemName: 'Thesis',
    ),
    AppNotification(
      id: 'new-device',
      kind: NotificationKind.newDeviceLogin,
      at: ago(const Duration(hours: 8)),
      detail: 'Infinix X6836',
    ),
    AppNotification(
      id: 'password-changed',
      kind: NotificationKind.passwordChanged,
      at: ago(const Duration(days: 2)),
      read: true,
    ),
    AppNotification(
      id: 'quota',
      kind: NotificationKind.quotaWarning,
      at: ago(const Duration(days: 3)),
      detail: '90%',
    ),
    AppNotification(
      id: 'collaborator-deleted',
      kind: NotificationKind.collaboratorDeleted,
      at: ago(const Duration(days: 4)),
      read: true,
      actor: sara,
    ),
    // The invitations, answered on the card itself.
    for (var i = 0; i < invitations.length; i++)
      AppNotification(
        id: 'invitation-$i',
        kind: NotificationKind.invitation,
        at: invitations[i].sentAt,
        actor: invitations[i].from,
        itemName: invitations[i].itemName,
        invitation: invitations[i],
      ),
  ];
}
