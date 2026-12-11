import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:om_cryfio/features/auth/data/services/device_key_store.dart';

final deviceKeyStoreProvider = Provider<DeviceKeyStore>((ref) {
  return SecureDeviceKeyStore();
});
