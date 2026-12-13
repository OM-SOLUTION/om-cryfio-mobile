import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:om_cryfio/core/crypto/device_key.dart';
import 'package:om_cryfio/core/crypto/device_proofs.dart';

/// Keeps the login's device key, which signs every refresh proof.
abstract interface class DeviceKeyStore {
  Future<void> saveDeviceKey(DeviceKey key);

  Future<DeviceKey?> readDeviceKey();

  Future<void> deleteDeviceKey();
}

/// Keeps the device key in Android Keystore-backed secure storage.
final class SecureDeviceKeyStore implements DeviceKeyStore {
  SecureDeviceKeyStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();
  static const _deviceKeyKey = 'auth.device_key';
  final FlutterSecureStorage _storage;

  @override
  Future<void> saveDeviceKey(DeviceKey key) {
    return _storage.write(
      key: _deviceKeyKey,
      value: base64UrlNoPad(key.privateKeyBytes),
    );
  }

  @override
  Future<DeviceKey?> readDeviceKey() async {
    final value = await _storage.read(key: _deviceKeyKey);
    if (value == null || value.isEmpty) {
      return null;
    }
    try {
      return DeviceKey.fromPrivateKeyBytes(
        base64Url.decode(base64Url.normalize(value)),
      );
    } on FormatException {
      return null;
    } on ArgumentError {
      return null;
    }
  }

  @override
  Future<void> deleteDeviceKey() {
    return _storage.delete(key: _deviceKeyKey);
  }
}

/// Keeps the device key in memory only. For tests and the bin/ demos.
final class MemoryDeviceKeyStore implements DeviceKeyStore {
  MemoryDeviceKeyStore([this._key]);

  DeviceKey? _key;

  @override
  Future<void> saveDeviceKey(DeviceKey key) async {
    _key = key;
  }

  @override
  Future<DeviceKey?> readDeviceKey() async => _key;

  @override
  Future<void> deleteDeviceKey() async {
    _key = null;
  }
}

final class DeviceBinding {
  DeviceBinding({
    required this.store,
    required this.refreshUrl,
    DeviceProofs? proofs,
  }) : proofs = proofs ?? DeviceProofs();

  final DeviceKeyStore store;
  final String refreshUrl;
  final DeviceProofs proofs;
}
