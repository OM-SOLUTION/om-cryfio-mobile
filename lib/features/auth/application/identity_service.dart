import 'package:cryptography/cryptography.dart';
import 'package:om_cryfio/core/crypto/identity_crypto.dart';
import 'package:om_cryfio/features/auth/data/datasources/account_api.dart';
import 'package:om_cryfio/features/auth/data/services/identity_key_store.dart';

final class IdentityException implements Exception {
  const IdentityException(this.message);

  final String message;

  @override
  String toString() => 'IdentityException: $message';
}

/// Holds the signed-in user's X25519 identity key, which unwraps file keys.
final class IdentityService {
  IdentityService({
    required AccountApi accountApi,
    required IdentityKeyStore store,
    IdentityCrypto? crypto,
  }) : _accountApi = accountApi,
       _store = store,
       _crypto = crypto ?? IdentityCrypto();

  final AccountApi _accountApi;
  final IdentityKeyStore _store;
  final IdentityCrypto _crypto;

  IdentityKeyPair? _identity;
  AccountInfo? _account;

  /// Holds the signed-in user's X25519 identity key, which unwraps file keys.
  IdentityKeyPair? get identity => _identity;

  /// The profile loaded by [unlockAfterLogin] or [restore].
  AccountInfo? get account => _account;

  /// Right after a login: downloads the backup, decrypts it with the login's
  /// [backupKey], checks it against the public key, and saves it.
  Future<IdentityKeyPair> unlockAfterLogin(SecretKey backupKey) async {
    await clear();
    final account = await _accountApi.getProfile();
    final material = await _accountApi.getEncryptionMaterial();
    final IdentityKeyPair identity;

    try {
      identity = await _crypto.decryptPrivateKeyBackupWithKey(
        backupKey: backupKey,
        accountId: account.accountId,
        backup: material.privateKeyBackup,
      );
    } on SecretBoxAuthenticationError {
      throw const IdentityException('The identity key backup did not open.');
    } on FormatException {
      throw const IdentityException('The identity key backup is invalid.');
    }
    if (!_sameBytes(identity.publicKey, material.publicKey)) {
      identity.destroy();
      throw const IdentityException(
        'The identity key does not match the account.',
      );
    }
    await _store.saveIdentity(account.accountId,identity);
    _replace(identity);
    _account = account;
    return identity;
  }

  /// After an app restart: loads the key that [unlockAfterLogin] saved for
  /// the signed-in account. It asks the server who is signed in, so it needs
  /// the network. Null means the user must log in again to unlock their
  /// files.
  Future<IdentityKeyPair?> restore() async {
    final account = await _accountApi.getProfile();
    final identity = await _store.readIdentity(account.accountId);
    if (identity == null) {
      // Nothing saved for this account: drop whatever else is stored.
      await clear();
      return null;
    }
    _replace(identity);
    _account = account;
    return identity;
  }

  /// At logout: forgets the key in memory and in storage.
  Future<void> clear() async {
    _identity?.destroy();
    _identity = null;
    _account = null;
    await _store.deleteIdentity();
  }

  void _replace(IdentityKeyPair identity) {
    final previous = _identity;
    _identity = identity;
    if (previous != null && !identical(previous, identity)) {
      previous.destroy();
    }
  }

  static bool _sameBytes(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }
}
