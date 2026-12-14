import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:om_cryfio/core/network/api_client.dart';
import 'package:om_cryfio/features/maintenance/application/maintenance_interceptor.dart';

/// One shared backend connection for the whole app.
final apiClientProvider = Provider<ApiClient>((ref) {
  final client = ApiClient();
  // Interceptors
  client.dio.interceptors.add(maintenanceInterceptor(ref));
  return client;
});
