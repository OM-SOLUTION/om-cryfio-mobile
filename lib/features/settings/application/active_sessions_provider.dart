import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:om_cryfio/features/auth/data/datasources/sessions_api.dart';
import 'package:om_cryfio/features/auth/data/services/sessions_providers.dart';

/// The devices signed in to the account, from `GET /api/v1/account/sessions`:
/// this one first, then the others, most recently active first. Invalidate it
/// after signing a device out.
final activeSessionsProvider = FutureProvider.autoDispose<List<ActiveSession>>((
  ref,
) async {
  final sessions = await ref.watch(sessionApiProvider).listSessions();
  DateTime seen(ActiveSession s) =>
      DateTime.tryParse(s.lastActivityAt ?? s.createdAt ?? '') ??
      DateTime.fromMillisecondsSinceEpoch(0);
  return [...sessions]..sort((a, b) {
    if (a.isCurrent != b.isCurrent) return a.isCurrent ? -1 : 1;
    return seen(b).compareTo(seen(a));
  });
});
