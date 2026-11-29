import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:om_cryfio/core/network/authenticated_api_providers.dart';
import 'package:om_cryfio/features/auth/data/datasources/sessions_api.dart';

final sessionApiProvider = Provider<SessionsApi>((ref) {
  return SessionsApi(ref.watch(authenticatedApiClientProvider));
});
