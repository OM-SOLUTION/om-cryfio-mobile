import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:om_cryfio/core/crypto/identity_crypto.dart';
import 'package:om_cryfio/core/network/authenticated_api_providers.dart';
import 'package:om_cryfio/features/auth/application/identity_service.dart';
import 'package:om_cryfio/features/auth/application/session_providers.dart';
import 'package:om_cryfio/features/auth/application/session_service.dart';
import 'package:om_cryfio/features/auth/data/datasources/account_api.dart';
import 'package:om_cryfio/features/auth/data/services/identity_key_store.dart';

final accountApiProvider = Provider<AccountApi>((ref) {
  return AccountApi(ref.watch(authenticatedApiClientProvider));
});

final identityKeyStoreProvider = Provider<IdentityKeyStore>((ref) {
  return SecureIdentityKeyStore();
});
final identityServiceProvider = Provider<IdentityService>((ref) {
  return IdentityService(
    accountApi: ref.watch(accountApiProvider),
    store: ref.watch(identityKeyStoreProvider),
  );
});

/// The signed-in user's identity key, or null when nobody is signed in.
///
/// Right after a login it is decrypted from the server's backup with the
/// login's backup key. After an app restart it comes from secure storage;
/// null then means the user must log in again before files can be opened.

final identityProvider = FutureProvider<IdentityKeyPair?>((ref) async {
  final signedIn = ref.watch(
    sessionStateProvider.select((state) {
      final phase = state.value?.phase;
      return phase == SessionPhase.authenticated ||
          phase == SessionPhase.refreshing;
    }),
  );
  if (!signedIn) {
    return null;
  }
  final identity = ref.read(identityServiceProvider);
  final session = ref.read(sessionServiceProvider);
  final backupKey = session.loginBackupKey;
  if (backupKey != null) {
    final unlocked = await identity.unlockAfterLogin(backupKey);
    // Saved to secure storage: the backup key is no longer needed.
    session.forgetLoginBackupKey(backupKey);
    return unlocked;
  }
  return identity.restore();
  // No automatic retry: an error stays until the provider is invalidated
  // (ensureFileKey does it when the user tries again). The login's backup key
  // is kept until the unlock succeeds, so trying again still works.
}, retry: ((retryCount, error) => null));
