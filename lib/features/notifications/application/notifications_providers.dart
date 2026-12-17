import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:om_cryfio/app/preview_content.dart';
import 'package:om_cryfio/features/notifications/domain/app_notification.dart';

/// The notification feed, newest first.
///
/// PLACEHOLDER: the backend has no notification endpoints yet, so the feed is
/// empty (the screen says it is coming soon) unless [previewContentProvider]
/// holds example content, and answering or reading only changes it in memory.
/// Replace [build] with a load from the backend (list, mark as read, answer)
/// when it exists.
class NotificationsNotifier extends Notifier<List<AppNotification>> {
  /// [seed] is for tests; left out, the feed is the preview content, if any.
  NotificationsNotifier([this._seed]);

  final List<AppNotification>? _seed;

  @override
  List<AppNotification> build() {
    final preview = ref.read(previewContentProvider)?.notifications;
    final list = [...?_seed ?? preview?.call(DateTime.now())];
    list.sort((a, b) => b.at.compareTo(a.at));
    return list;
  }

  void markRead(String id) => _update(id, (n) => n.copyWith(read: true));

  void markAllRead() => state = [for (final n in state) n.copyWith(read: true)];

  /// Records the user's answer. A declined invitation leaves the feed, as it
  /// did on the Shared screen; any other answer stays, shown in place of the
  /// buttons.
  void answer(String id, NotificationAnswer answer) {
    final current = state.where((n) => n.id == id).firstOrNull;
    if (current == null) return;
    if (current.kind == NotificationKind.invitation &&
        answer == NotificationAnswer.declined) {
      state = [
        for (final n in state)
          if (n.id != id) n,
      ];
      return;
    }
    _update(id, (n) => n.copyWith(read: true, answer: answer));
  }

  void _update(String id, AppNotification Function(AppNotification) change) {
    state = [for (final n in state) n.id == id ? change(n) : n];
  }
}

final notificationsProvider =
    NotifierProvider<NotificationsNotifier, List<AppNotification>>(
      NotificationsNotifier.new,
    );

/// How many notifications still need the user, for the badge on the tab.
final unreadNotificationCountProvider = Provider<int>((ref) {
  final now = DateTime.now();
  return ref.watch(notificationsProvider).where((n) => n.isUnread(now)).length;
});
