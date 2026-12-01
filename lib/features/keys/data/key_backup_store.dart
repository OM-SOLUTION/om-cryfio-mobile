/// What the phone keeps of an account's encryption identity: the public key and
/// the private key's encrypted backup, exactly as it was uploaded at
/// registration. The backup is ciphertext (Argon2id and AES-256-GCM under the
/// password), so keeping it is as safe as the server keeping it. The private
/// key itself is never stored: it is opened with the password and kept in
/// memory only.
///
/// This file stays pure Dart, because the registration flow (and so the `bin/`
/// demos) imports it. The secure-storage implementation is in
/// `secure_key_backup_store.dart`.
final class StoredKeyBackup {
  const StoredKeyBackup({required this.publicKey, required this.backup});

  /// The X25519 public key, base64url.
  final String publicKey;

  /// The `privateKeyBackup` JSON of the registration request.
  final Map<String, dynamic> backup;
}

abstract interface class KeyBackupStore {
  Future<void> save({
    required String accountId,
    required StoredKeyBackup keyBackup,
  });

  /// Null when this phone has no backup for [accountId].
  Future<StoredKeyBackup?> load(String accountId);
}
