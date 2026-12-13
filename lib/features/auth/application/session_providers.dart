import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:om_cryfio/features/auth/application/login_flow_providers.dart';
import 'package:om_cryfio/features/auth/application/session_service.dart';
import 'package:om_cryfio/features/auth/data/services/auth_providers.dart';
import 'package:om_cryfio/features/auth/data/services/token_storage_provider.dart';
import 'package:om_cryfio/core/network/api_client.dart';
import 'package:om_cryfio/features/auth/data/services/device_key_store.dart';
import 'package:om_cryfio/features/auth/data/services/device_key_store_provider.dart';

final sessionServiceProvider = Provider<SessionService>((ref) {
  final connectivity = Connectivity();
  final service = SessionService(
      ref.watch(loginFlowProvider),
      ref.watch(tokenStorageProvider),
      ref.watch(authApiProvider),
      isNetworkAvailable: () async {
        final connections = await connectivity.checkConnectivity();
        return connections.any((connection) =>
        connection != ConnectivityResult.none);
      },
      deviceBinding: DeviceBinding(
        store: ref.watch(deviceKeyStoreProvider),
        refreshUrl: refreshProofUrl
      )
  );
  ref.onDispose(service.dispose
  );
  return
  service;
});

final sessionRestoreProvider = FutureProvider<bool>((ref) {
  final session = ref.watch(sessionServiceProvider);
  return session.restoreSession();
}, retry: (reetryCount, error) => null);

final sessionStateProvider = StreamProvider<SessionState>((ref) {
  final session = ref.watch(sessionServiceProvider);
  ref.read(sessionRestoreProvider);
  return session.watchState();
});
