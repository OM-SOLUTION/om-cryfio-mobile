import 'package:om_cryfio/features/maintenance/data/datasources/maintenance_api.dart';
import 'package:om_cryfio/features/maintenance/domain/maintenance_status.dart';

/// Tells whether the app should be held back for maintenance.
///
/// It fails open: a timeout, no network or an unreadable answer counts as "not
/// in maintenance", so a network problem never locks users out. The API's own
/// 503 is the real enforcement.
final class MaintenanceService {
  MaintenanceService({
    required this.api,
    this.timeout = const Duration(seconds: 3),
  });

  final MaintenanceApi api;
  final Duration timeout;

  Future<MaintenanceStatus> check() async {
    try {
      return await api.fetchStatus().timeout(timeout);
    } catch (_) {
      return MaintenanceStatus.off;
    }
  }
}
