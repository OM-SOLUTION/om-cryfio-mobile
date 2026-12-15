// features/maintenance/application/maintenance_interceptor.dart
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:om_cryfio/features/maintenance/application/maintenance_provider.dart';

/// Switches the app to the maintenance screen when any request answers 503.
Interceptor maintenanceInterceptor(Ref ref) => InterceptorsWrapper(
  onError: (error, handler) {
    if (error.response?.statusCode == 503) {
      final body = error.response?.data;
      final data = body is Map ? body['data'] : null;
      ref
          .read(maintenanceProvider.notifier)
          .enter(data is Map ? data['message'] as String? : null);
    }
    handler.next(error);
  },
);
