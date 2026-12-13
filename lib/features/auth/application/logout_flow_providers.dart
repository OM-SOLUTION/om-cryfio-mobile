import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:om_cryfio/features/auth/application/identity_providers.dart';
import 'package:om_cryfio/features/auth/application/session_providers.dart';
import 'package:om_cryfio/features/auth/application/session_service.dart';
import 'package:om_cryfio/features/auth/data/services/sessions_providers.dart';


final logoutFlowProvider = Provider<Future<LogoutResult> Function()>((ref) {
  final session = ref.watch(sessionServiceProvider);
  final sessionsApi = ref.watch(sessionApiProvider);
  final identity = ref.watch(identityServiceProvider);

  return () async {
    final result = await session.logout(
        revokeRemote: sessionsApi.logoutCurrentSession,
    );
    try{
      await identity.clear();
    } catch(_){
      // Storage failed. The next login overwrites the saved key.
    }
    return result;
  };
});
