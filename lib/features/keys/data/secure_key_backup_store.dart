import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'package:om_cryfio/features/keys/data/key_backup_store.dart';

/// [KeyBackupStore] in the platform's secure storage (the Android Keystore).
/// It needs Flutter, so only the app's providers import it, never code the
/// `bin/` demos use.
final class SecureKeyBackupStore implements KeyBackupStore {
  SecureKeyBackupStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  String _key(String accountId) => 'identity.backup.$accountId';

  @override
  Future<void> save({
    required String accountId,
    required StoredKeyBackup keyBackup,
  }) {
    return _storage.write(
      key: _key(accountId),
      value: jsonEncode({
        'publicKey': keyBackup.publicKey,
        'backup': keyBackup.backup,
      }),
    );
  }

  @override
  Future<StoredKeyBackup?> load(String accountId) async {
    final text = await _storage.read(key: _key(accountId));
    if (text == null) return null;
    try {
      final json = jsonDecode(text);
      if (json is! Map ||
          json['publicKey'] is! String ||
          json['backup'] is! Map) {
        return null;
      }
      return StoredKeyBackup(
        publicKey: json['publicKey'] as String,
        backup: Map<String, dynamic>.from(json['backup'] as Map),
      );
    } on FormatException {
      return null;
    }
  }
}
