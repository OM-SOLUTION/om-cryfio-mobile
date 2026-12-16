import 'package:dio/dio.dart';

/// The deployed backend. The app talks to it over any internet connection
/// (Wi-Fi or mobile data), with nothing to set up.
const productionApiBaseUrl = 'https://api.omcryfio.online';

// True in release builds. Read from the compiler, like Flutter's kReleaseMode,
// so this file stays free of Flutter imports.
const _releaseBuild = bool.fromEnvironment('dart.vm.product');

/// The server the app talks to: [productionApiBaseUrl], unless a debug build
/// is pointed elsewhere for development, for example a backend running on the
/// computer: `--dart-define=API_BASE_URL=http://<computer address>:8080` (see
/// the README). Release builds always use production; they also refuse plain
/// HTTP.
const defaultApiBaseUrl = _releaseBuild
    ? productionApiBaseUrl
    : String.fromEnvironment(
        'API_BASE_URL',
        defaultValue: productionApiBaseUrl,
      );

/// The refresh URL signed into the device refresh proof. It must equal the
/// server's configured refresh URL exactly; production's is the address below.
/// A debug build whose server expects another one (a local backend reached
/// through `adb reverse` still expects `http://localhost:8080/...`) can pass
/// it with `--dart-define=API_REFRESH_URL=<url>`.
const refreshProofUrl = !_releaseBuild && bool.hasEnvironment('API_REFRESH_URL')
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
