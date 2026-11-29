import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:om_cryfio/features/auth/application/session_providers.dart';
import 'package:om_cryfio/features/auth/application/session_service.dart';
import 'package:om_cryfio/features/auth/data/services/sessions_providers.dart';

final logoutFlowProvider = Provider<Future<LogoutResult> Function()>((ref) {
  final session = ref.watch(sessionServiceProvider);
  final sessionsApi = ref.watch(sessionApiProvider);

  return () => session.logout(revokeRemote: sessionsApi.logoutCurrentSession);
});
