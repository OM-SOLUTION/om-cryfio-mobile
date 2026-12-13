import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:om_cryfio/core/crypto/identity_crypto.dart';

/// Keeps the unlocked X25519 identity key between app starts, so files can be decrypted after a restored session without asking for the password.
///
/// The key is saved with the id of its account, and is only given back for
/// that account.
abstract interface class IdentityKeyStore {
  Future<void> saveIdentity(String accountId, IdentityKeyPair identity);

  /// The key saved for [accountId], or null when there is none or the saved
  /// key belongs to another account.
  Future<IdentityKeyPair?> readIdentity(String accountId);

  Future<void> deleteIdentity();
}

/// Keeps the identity key in Android Keystore-backed secure storage.
final class SecureIdentityKeyStore implements IdentityKeyStore {
  SecureIdentityKeyStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();
  static const _identityKey = 'auth.identity_key';

  final FlutterSecureStorage _storage;

  @override
  Future<void> saveIdentity(String accountId, IdentityKeyPair identity) {
    return _storage.write(
      key: _identityKey,
      value: jsonEncode({
        'accountId': accountId,
        'privateKey': base64UrlEncode(identity.privateKey),
        'publicKey': base64UrlEncode(identity.publicKey),
      }),
    );
  }

  @override
  Future<IdentityKeyPair?> readIdentity(String accountId) async {
    final value = await _storage.read(key: _identityKey);
    if (value == null || value.isEmpty) {
      return null;
    }
    try {
      final json = Map<String, dynamic>.from(jsonDecode(value) as Map);
      // A key saved before accounts were recorded, or for someone else.
      if (json['accountId'] != accountId) {
        return null;
      }
      final identity = IdentityKeyPair(
        privateKey: decodeBase64Url(json['privateKey']),
        publicKey: decodeBase64Url(json['publicKey']),
      );
      if (identity.privateKey.length != 32 || identity.publicKey.length != 32) {
        identity.destroy();
        return null;
      }
      return identity;
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }

  @override
  Future<void> deleteIdentity() {
    return _storage.delete(key: _identityKey);
  }
}

final class MemoryIdentityKeyStore implements IdentityKeyStore {
  String? _accountId;
  IdentityKeyPair? _identity;

  @override
  Future<void> saveIdentity(String accountId, IdentityKeyPair identity) async {
    _identity?.destroy();
    _accountId = accountId;
    _identity = IdentityKeyPair(
      privateKey: Uint8List.fromList(identity.privateKey),
      publicKey: Uint8List.fromList(identity.publicKey),
    );
  }

  @override
  Future<IdentityKeyPair?> readIdentity(String accountId) async {
    final identity = _identity;
    if (identity == null || _accountId != accountId) {
      return null;
    }
    return IdentityKeyPair(
      privateKey: Uint8List.fromList(identity.privateKey),
      publicKey: Uint8List.fromList(identity.publicKey),
    );
  }

  @override
  Future<void> deleteIdentity() async {
    _identity?.destroy();
    _identity = null;
    _accountId = null;
  }
}
