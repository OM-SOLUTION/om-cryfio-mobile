import 'dart:isolate';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:om_cryfio/core/crypto/identity_crypto.dart';
import 'package:om_cryfio/features/auth/application/access_token.dart';
import 'package:om_cryfio/features/auth/application/auth_gate.dart';
import 'package:om_cryfio/features/auth/application/session_providers.dart';
import 'package:om_cryfio/features/keys/data/key_backup_store.dart';
import 'package:om_cryfio/features/keys/data/secure_key_backup_store.dart';

/// Where the phone's encryption key stands.
sealed class IdentityState {
  const IdentityState();
}

/// The key is not open: it opens with the password, at login or when asked.
final class IdentityLocked extends IdentityState {
  const IdentityLocked();
}

/// The password is being turned into the key. It takes a few seconds.
final class IdentityUnlocking extends IdentityState {
  const IdentityUnlocking();
}

/// The key is open, in memory only, for [accountId].
final class IdentityUnlocked extends IdentityState {
  const IdentityUnlocked({required this.identity, required this.accountId});

  final IdentityKeyPair identity;
  final String accountId;
}

/// This phone has no backup of the key for the account: it was registered
/// elsewhere. Reading the backup from the server needs an endpoint the backend
/// does not have yet.
final class IdentityUnavailable extends IdentityState {
  const IdentityUnavailable();
}

/// The key could not be opened, for example with a wrong password.
final class IdentityUnlockFailed extends IdentityState {
  const IdentityUnlockFailed(this.message);

  final String message;
}

/// Why a backup could not be opened. Thrown by [openKeyBackup], which may run
/// in another isolate, so it carries only a flag.
final class KeyBackupOpenException implements Exception {
  const KeyBackupOpenException({required this.wrongPassword});

  /// True for a wrong password; false for a backup this app cannot read.
  final bool wrongPassword;
}

/// Opens [backup] with [password]: Argon2id and AES-256-GCM. It only uses its
/// arguments, so it can run in another isolate. It throws only
/// [KeyBackupOpenException].
Future<IdentityKeyPair> openKeyBackup({
  required String password,
  required String accountId,
  required Map<String, dynamic> backup,
}) async {
  try {
    return await IdentityCrypto().decryptPrivateKeyBackup(
      password: password,
      accountId: accountId,
      backup: EncryptedIdentityBackup.fromJson(backup),
    );
  } on SecretBoxAuthenticationError {
    throw const KeyBackupOpenException(wrongPassword: true);
  } catch (_) {
    // A backup that is not what this app wrote: cut off, changed or from a
    // newer version.
    throw const KeyBackupOpenException(wrongPassword: false);
  }
}

final keyBackupStoreProvider = Provider<KeyBackupStore>(
  (ref) => SecureKeyBackupStore(),
);

/// How a backup is opened. Argon2id takes seconds of CPU, so in the app it runs
/// in another isolate and the screen keeps moving; tests may run it in place.
final keyBackupOpenerProvider =
    Provider<
      Future<IdentityKeyPair> Function(
        String password,
        String accountId,
        Map<String, dynamic> backup,
      )
    >(
      (ref) =>
          (password, accountId, backup) => Isolate.run(
            () => openKeyBackup(
              password: password,
              accountId: accountId,
              backup: backup,
            ),
          ),
    );

/// How to find out who is signed in: the account id from the access token, or
/// null when nobody is. Tests override this.
final accountIdSourceProvider = Provider<String? Function()>((ref) {
  final session = ref.watch(sessionServiceProvider);
  return () {
    final token = session.accessToken;
    return token == null ? null : accountIdFromAccessToken(token);
  };
});

/// Opens the account's private key with the password and keeps it in memory
/// while the user is signed in. The key is wiped and the state goes back to
/// locked when the user signs out (SC-07).
class IdentityNotifier extends Notifier<IdentityState> {
  // The open key, kept here as well as in the state so it can be wiped when the
  // provider goes away (state cannot be read while it is being disposed).
  IdentityKeyPair? _open;

  // The unlock that is running, so a second request waits for it instead of
  // being turned away or starting another.
  Future<IdentityState>? _running;

  @override
  IdentityState build() {
    ref.listen(authGateProvider, (_, gate) {
      if (gate != AuthGate.signedIn) lock();
    });
    ref.onDispose(_wipe);
    return const IdentityLocked();
  }

  void _wipe() {
    _open?.destroy();
    _open = null;
  }

  /// Wipes the key from memory.
  void lock() {
    _wipe();
    state = const IdentityLocked();
  }

  /// The unlock in progress, if there is one: it completes with its result.
  Future<IdentityState>? get running => _running;

  /// Whether to ask for the password: true when this phone has a backup of the
  /// signed-in account's key. If the secure storage cannot be read, it says
  /// true too, so the unlock runs and reports the problem instead of claiming
  /// there is no key.
  Future<bool> hasBackup() async {
    final accountId = ref.read(accountIdSourceProvider)();
    if (accountId == null) return false;
    try {
      return await ref.read(keyBackupStoreProvider).load(accountId) != null;
    } catch (_) {
      return true;
    }
  }

  /// Opens the key with [password] and returns the new state. While another
  /// unlock is running it waits for that one and returns its result. It never
  /// throws: every failure becomes [IdentityUnlockFailed]. Nothing is kept of
  /// the password afterwards.
  Future<IdentityState> unlockWithPassword(String password) {
    final current = state;
    if (current is IdentityUnlocked) return Future.value(current);
    final running = _running;
    if (running != null) return running;

    final attempt = _unlock(password);
    _running = attempt;
    return attempt.whenComplete(() {
      if (identical(_running, attempt)) _running = null;
    });
  }

  Future<IdentityState> _unlock(String password) async {
    final accountId = ref.read(accountIdSourceProvider)();
    if (accountId == null) {
      return state = const IdentityUnlockFailed('Sign in first.');
    }

    final StoredKeyBackup? stored;
    try {
      stored = await ref.read(keyBackupStoreProvider).load(accountId);
    } catch (_) {
      return state = const IdentityUnlockFailed(
        'The key saved on this phone could not be read.',
      );
    }
    if (stored == null) return state = const IdentityUnavailable();

    state = const IdentityUnlocking();
    try {
      final identity = await ref.read(keyBackupOpenerProvider)(
        password,
        accountId,
        stored.backup,
      );
      // The user may have signed out while it was working.
      if (ref.read(accountIdSourceProvider)() != accountId) {
        identity.destroy();
        return state = const IdentityLocked();
      }
      _wipe();
      _open = identity;
      return state = IdentityUnlocked(identity: identity, accountId: accountId);
    } on KeyBackupOpenException catch (error) {
      return state = IdentityUnlockFailed(
        error.wrongPassword
            ? 'That password is not right.'
            : 'The saved key on this phone is damaged.',
      );
    } catch (_) {
      return state = const IdentityUnlockFailed(
        'Your key could not be opened. Try again.',
      );
    }
  }
}

final identityProvider = NotifierProvider<IdentityNotifier, IdentityState>(
  IdentityNotifier.new,
);
