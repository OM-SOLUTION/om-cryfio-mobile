import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:om_cryfio/features/auth/application/auth_gate.dart';
import 'package:om_cryfio/features/auth/application/identity_providers.dart';
import 'package:om_cryfio/features/settings/domain/account_profile.dart';

/// The signed-in user's profile and storage, from
/// `GET /api/v1/account/profile`.
///
/// It loads again at every login and logout (it follows [authGateProvider]),
/// so it never shows the previous account. Invalidate it after something
/// that changes the storage used, such as an upload or a file deleted for
/// good, so the storage bar is right. The backend has no endpoint to change
/// the profile yet.
final accountProfileProvider = FutureProvider<AccountProfile>((ref) async {
  ref.watch(authGateProvider);
  final info = await ref.watch(accountApiProvider).getProfile();
  return AccountProfile(
    firstName: info.firstName,
    lastName: info.lastName,
    username: info.username,
    email: info.email,
    usedBytes: info.usedBytes,
    quotaBytes: info.quotaBytes,
  );
});
