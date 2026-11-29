import 'dart:convert';

import 'package:cryptography/cryptography.dart';

final class PasswordKeys {
  const PasswordKeys({required this.backupKey, required this.srpInput});

  final SecretKey backupKey;
  final SecretKey srpInput;
}

final class PasswordDerivation {
  Future<PasswordKeys> derive({
    required String password,
    required List<int> salt,
    required int memoryKiB,
    required int iterations,
    required int parallelism,
  }) async {
    if (salt.length != 16) {
      throw ArgumentError.value(
        salt.length,
        'salt',
        'The current identity backup format requires a 16-byte salt.',
      );
    }

    if (memoryKiB < 64 * 1024 || iterations < 3 || parallelism < 4) {
      throw ArgumentError('Unsupported Argon2id parameters.');
    }

    final rootKey = await Argon2id(
      memory: memoryKiB,
      iterations: iterations,
      parallelism: parallelism,
      hashLength: 32,
    ).deriveKeyFromPassword(password: password, nonce: salt);

    final hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: 32);
    final hkdfSalt = List<int>.filled(32, 0, growable: false);

    final backupKey = await hkdf.deriveKey(
      secretKey: rootKey,
      nonce: hkdfSalt,
      info: utf8.encode('om-cryfio/identity-backup-kek/v1'),
    );
    final srpInput = await hkdf.deriveKey(
      secretKey: rootKey,
      nonce: hkdfSalt,
      info: utf8.encode('om-cryfio/srp-password/v1'),
    );

    return PasswordKeys(backupKey: backupKey, srpInput: srpInput);
  }
}
