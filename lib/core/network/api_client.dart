import 'package:dio/dio.dart';

const defaultApiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'http://localhost:8080',
);

/// The refresh URL signed into the device refresh proof. It must
/// equal the server's configured refresh URL exactly. On an emulator or over
/// Wi-Fi pass it with
/// --dart-define=API_REFRESH_URL=http://localhost:8080/api/v1/auth/refresh
const refreshProofUrl = bool.hasEnvironment('API_REFRESH_URL')
    ? String.fromEnvironment('API_REFRESH_URL')
    : '$defaultApiBaseUrl/api/v1/auth/refresh';

/// Shared HTTP client for all backend API classes.
/// The UI never calls Dio directly.
/// It calls feature APIs such as RegistrationApi, FolderApi, or SessionApi.

final class ApiClient {
  ApiClient({Dio? dio, String? baseUrl})
    : dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: baseUrl ?? defaultApiBaseUrl,
              headers: const {
                'Accept': 'application/json',
                'Content-Type': 'application/json',
              },
              connectTimeout: const Duration(seconds: 15),
              receiveTimeout: const Duration(seconds: 30),
              sendTimeout: const Duration(seconds: 30),
            ),
          );
  final Dio dio;
}
