import 'package:om_cryfio/features/sharing/domain/sharing.dart';
import 'package:om_cryfio/ui/file_activity.dart';
import 'package:om_cryfio/ui/file_kind.dart';

/// What happened. One kind for each event of the notification requirements
/// (NT-04 to NT-09, QT-04, AC-28); the security events have one kind each.
enum NotificationKind {
  /// Someone shared a file or folder with the user (NT-04).
  invitation,

  /// An editor moved one of the user's files to the Recycle Bin (NT-05).
  fileDeleted,

  /// An editor asks the owner to restore a deleted file (NT-06).
  restoreRequested,

  /// The owner approved the user's restore request (NT-07).
  restoreApproved,

  /// The owner rejected the user's restore request (NT-07).
  restoreRejected,

  /// Someone proposes to make the user the owner (NT-08).
  ownershipProposed,

  /// The account was signed in on a new device (NT-09).
  newDeviceLogin,

  /// The password was changed (NT-09).
  passwordChanged,

  /// The storage is 90% full (QT-04).
  quotaWarning,

  /// Someone who shared with the user deleted their account (AC-28).
  collaboratorDeleted,
}

/// How the user answered a notification that asks something.
enum NotificationAnswer { accepted, declined, approved, rejected }

/// One entry of the notification feed.
class AppNotification {
  const AppNotification({
    required this.id,
    required this.kind,
    required this.at,
    this.read = false,
    this.answer,
    this.actor,
    this.itemName,
    this.invitation,
    this.detail,
  });

  final String id;
  final NotificationKind kind;
  final DateTime at;
  final bool read;

  /// Set once the user answered it (accepted, declined, approved, rejected).
  final NotificationAnswer? answer;

  /// The other person involved, if there is one.
  final Collaborator? actor;

  /// The file or folder it is about, if there is one.
  final String? itemName;

  /// The invitation itself, for [NotificationKind.invitation].
  final Invitation? invitation;

  /// A short extra: the device for a new login, the percent for the quota.
  final String? detail;

  FileKind get itemKind =>
      itemName == null ? FileKind.other : fileKindForName(itemName!);

  /// Whether the user is asked to decide something.
  bool get asksAnswer => switch (kind) {
    NotificationKind.invitation ||
    NotificationKind.restoreRequested ||
    NotificationKind.ownershipProposed => true,
    _ => false,
  };

  /// Whether it is about the account's security, which is shown more loudly.
  bool get isSecurity =>
      kind == NotificationKind.newDeviceLogin ||
      kind == NotificationKind.passwordChanged;

  /// Whether it still needs the user: not read, or not answered when it asks
  /// for an answer. An invitation that has run out cannot be answered, so it
  /// does not count.
  bool isUnread(DateTime now) {
    final expired = invitation?.isExpired(now) ?? false;
    if (expired) return false;
    return !read || (asksAnswer && answer == null);
  }

  AppNotification copyWith({bool? read, NotificationAnswer? answer}) =>
      AppNotification(
        id: id,
        kind: kind,
        at: at,
        read: read ?? this.read,
        answer: answer ?? this.answer,
        actor: actor,
        itemName: itemName,
        invitation: invitation,
        detail: detail,
      );
}
