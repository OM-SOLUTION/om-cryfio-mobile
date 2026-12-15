/// Whether the backend is in maintenance, and what to tell the user.
final class MaintenanceStatus {
  const MaintenanceStatus({this.active = false, this.message});

  static const off = MaintenanceStatus();

  final bool active;
  final String? message;
}
