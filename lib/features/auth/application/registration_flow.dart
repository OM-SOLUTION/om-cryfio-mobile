import 'package:om_cryfio/features/auth/data/datasources/registration_api.dart';
import 'package:om_cryfio/features/auth/data/registration_crypto_service.dart';
import 'package:om_cryfio/features/keys/data/key_backup_store.dart';

final class RegistrationFlow {
  RegistrationFlow(
    this._api, {
    RegistrationCryptoService? cryptoService,
    this.backupStore,
  }) : _cryptoService = cryptoService ?? RegistrationCryptoService();

  final RegistrationApi _api;
  final RegistrationCryptoService _cryptoService;

  /// Where this phone keeps the key backup, if it should.
  final KeyBackupStore? backupStore;

  Future<PendingRegistration> startRegistration({
    required String email,
    required String firstName,
    required String lastName,
    required String username,
  }) {
    return _api.start(
      StartRegistrationRequest(
        email: email,
        firstName: firstName,
        lastName: lastName,
        username: username,
      ),
    );
  }

  Future<VerifiedRegistration> verifyEmail({
    required String accountId,
    required String code,
  }) {
    return _api.verifyEmail(accountId: accountId, code: code);
  }

  Future<CompletedRegistration> completeRegistration({
    required VerifiedRegistration verified,
    required String password,
  }) async {
    final payload = await _cryptoService.createRegistrationPayload(
      email: verified.email,
      password: password,
      accountId: verified.accountId,
    );
    final completed = await _api.uploadEncryptionMaterial(
      registrationToken: verified.registrationToken,
      encryptionMaterial: payload,
    );
    await _keepBackup(verified.accountId, payload);
    return completed;
  }

  /// Keeps the encrypted key backup on this phone, so files can be opened here
  /// after signing in even though the backend cannot hand the backup back yet.
  /// The account is already made, so a failure here does not fail the
  /// registration: this phone just will not have the key.
  Future<void> _keepBackup(
    String accountId,
    Map<String, dynamic> payload,
  ) async {
    final store = backupStore;
    if (store == null) return;
    try {
      await store.save(
        accountId: accountId,
        keyBackup: StoredKeyBackup(
          publicKey:
              (payload['encryptionIdentity'] as Map)['publicKey'] as String,
          backup: Map<String, dynamic>.from(payload['privateKeyBackup'] as Map),
        ),
      );
    } catch (_) {
      // See above.
    }
  }
}
