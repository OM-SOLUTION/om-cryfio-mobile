import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:om_cryfio/core/network/api_client.dart';
import 'package:om_cryfio/features/maintenance/data/datasources/maintenance_api.dart';
import 'package:om_cryfio/features/maintenance/data/service/maintenance_service.dart';
import 'package:om_cryfio/features/maintenance/domain/maintenance_status.dart';

/// The status check, on its own client: no access token (the endpoint is
/// public) and no maintenance interceptor. `main` uses it before the app runs.
MaintenanceService createMaintenanceService() =>
    MaintenanceService(api: MaintenanceApi(ApiClient().dio));

final maintenanceServiceProvider = Provider<MaintenanceService>(
  (ref) => createMaintenanceService(),
);

/// The status found at startup: `main` overrides it before the first screen.
final initialMaintenanceProvider = Provider<MaintenanceStatus>(
  (_) => MaintenanceStatus.off,
);

/// Holds the app back while the backend is in maintenance, and lets it back
/// in when maintenance ends.
class MaintenanceNotifier extends Notifier<MaintenanceStatus> {
  static const _pollEvery = Duration(seconds: 45);
  Timer? _timer;

  @override
  MaintenanceStatus build() {
    ref.onDispose(() => _timer?.cancel());
    final initial = ref.read(initialMaintenanceProvider);
    if (initial.active) _startPolling();
    return initial;
  }

  /// For the API client to call when any request answers 503.
  void enter([String? message]) {
    state = MaintenanceStatus(active: true, message: message);
    _startPolling();
  }

  void _startPolling() => _timer ??= Timer.periodic(_pollEvery, (_) => check());

  Future<void> check() async {
    final status = await ref.read(maintenanceServiceProvider).check();
    if (!ref.mounted) return;
    if (status.active) {
      enter(status.message);
    } else if (state.active) {
      _timer?.cancel();
      _timer = null;
      state = MaintenanceStatus.off;
    }
  }
}

final maintenanceProvider =
    NotifierProvider<MaintenanceNotifier, MaintenanceStatus>(
      MaintenanceNotifier.new,
    );
