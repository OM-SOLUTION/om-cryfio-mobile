// data/datasources/maintenance_api.dart
import 'package:dio/dio.dart';
import 'package:om_cryfio/features/maintenance/domain/maintenance_status.dart';

/// The backend's status endpoint. It needs no sign-in and stays reachable
/// during maintenance. The [Dio] given must NOT send the access token and must
/// NOT have the maintenance interceptor. It stays pure Dart.
final class MaintenanceApi {
  MaintenanceApi(this._dio);

  final Dio _dio;

  /// Asks the backend for its status. A 503 means maintenance, even with no
  /// body. Throws on network errors and on answers it cannot read.
  Future<MaintenanceStatus> fetchStatus() async {
    try {
      final response = await _dio.get<dynamic>('/api/v1/status');
      final body = response.data;
      final data = body is Map ? body['data'] : null;
      if (data is! Map) throw const FormatException('Unreadable status.');
      return MaintenanceStatus(
        active: data['maintenance'] == true,
        message: data['message'] as String?,
      );
    } on DioException catch (error) {
      if (error.response?.statusCode == 503) {
        final body = error.response?.data;
        final data = body is Map ? body['data'] : null;
        return MaintenanceStatus(
          active: true,
          message: data is Map ? data['message'] as String? : null,
        );
      }
      rethrow;
    }
  }
}
