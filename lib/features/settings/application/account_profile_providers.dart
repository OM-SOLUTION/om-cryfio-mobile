import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:om_cryfio/features/settings/domain/account_profile.dart';

/// The signed-in user's profile.
///
/// PLACEHOLDER: the backend has no profile endpoint yet, so this is fixed
/// sample data. When `GET /api/v1/account/me` exists (see
/// `backend-issue-account-me.md`), replace this with a provider that loads it
/// (an `AsyncValue<AccountProfile>`) and let the screens show a loading and an
/// error state.
final accountProfileProvider = Provider<AccountProfile>(
  (ref) => const AccountProfile(
    firstName: 'Alex',
    lastName: 'Example',
    username: 'alex_example',
    email: 'alex@example.com',
    usedBytes: 2400000000,
    quotaBytes: 5000000000,
  ),
);
