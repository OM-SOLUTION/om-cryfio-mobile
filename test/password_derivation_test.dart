import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:om_cryfio/core/crypto/password_derivation.dart';

void main() {
  test(
    'derives separate keys compatible with the previous HKDF output',
    () async {
      const password = 'test-password-only';
      final salt = List<int>.generate(16, (index) => index);

      // The updated application code.
      final keys = await PasswordDerivation().derive(
        password: password,
        salt: salt,
        memoryKiB: 64 * 1024,
        iterations: 3,
        parallelism: 4,
      );

      // Reproduce the previous desktop derivation with no explicit HKDF salt.
      final rootKey = await Argon2id(
        memory: 64 * 1024,
        iterations: 3,
        parallelism: 4,
        hashLength: 32,
      ).deriveKeyFromPassword(password: password, nonce: salt);

      final previousHkdf = DartHkdf(hmac: DartHmac.sha256(), outputLength: 32);

      final previousBackupKey = await previousHkdf.deriveKey(
        secretKey: rootKey,
        info: utf8.encode('om-cryfio/identity-backup-kek/v1'),
      );

      final previousSrpInput = await previousHkdf.deriveKey(
        secretKey: rootKey,
        info: utf8.encode('om-cryfio/srp-password/v1'),
      );

      final backupBytes = await keys.backupKey.extractBytes();
      final srpBytes = await keys.srpInput.extractBytes();

      expect(backupBytes, hasLength(32));
      expect(srpBytes, hasLength(32));
      expect(backupBytes, isNot(orderedEquals(srpBytes)));

      expect(
        backupBytes,
        orderedEquals(await previousBackupKey.extractBytes()),
      );
      expect(srpBytes, orderedEquals(await previousSrpInput.extractBytes()));
    },
    timeout: const Timeout(Duration(minutes: 4)),
  );
}
