import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:om_cryfio/features/auth/application/session_providers.dart';
import 'package:om_cryfio/features/auth/application/session_service.dart';
import 'package:om_cryfio/features/auth/application/identity_providers.dart';
import 'package:om_cryfio/features/maintenance/application/maintenance_provider.dart';

/// What the app should show, worked out from the session phase.
enum AuthGate {
  /// The app is still checking whether a saved session exists.
  loading,

  /// The server could not be reached while checking the session.
  unavailable,

  /// There is no usable session: show the login screen.
  signedOut,

  /// There is a session: show the app.
  signedIn,
}

AuthGate authGateFor(SessionPhase phase) {
  return switch (phase) {
    SessionPhase.uninitialized || SessionPhase.restoring => AuthGate.loading,
    SessionPhase.temporarilyUnavailable => AuthGate.unavailable,
    // While signing in, the login screen stays up and shows its own spinner.
    SessionPhase.signedOut ||
    SessionPhase.signingIn ||
    SessionPhase.reauthenticationRequired ||
    SessionPhase.logoutIncomplete => AuthGate.signedOut,
    // While signing out, the app stays up until the logout has finished.
    SessionPhase.authenticated ||
    SessionPhase.refreshing ||
    SessionPhase.signingOut => AuthGate.signedIn,
  };
}

/// The router listens to this. Tests can override it to skip the sign-in.
final authGateProvider = Provider<AuthGate>((ref) {
  ref.listen(identityProvider, (_,_){});
  final state = ref.watch(sessionStateProvider).value;
  // A saved session that could not be checked because of maintenance is
  // checked again when it ends, without waiting for "Try again".
  ref.listen(maintenanceProvider.select((status) => status.active), (
    was,
    active,
  ) {
    if (was != true || active) return;
    final phase = ref.read(sessionServiceProvider).state.phase;
    if (phase != SessionPhase.temporarilyUnavailable) return;
    ref.invalidate(sessionRestoreProvider);
    ref.read(sessionRestoreProvider);
  });
  return authGateFor(state?.phase ?? SessionPhase.uninitialized);
});
