import 'package:dio/dio.dart';
import 'package:om_cryfio/features/auth/application/session_service.dart';

const _snapshotKey = 'cryfio.auth.snapshot';
const _retriedKey = 'cryfio.auth.retried';

Dio createAuthenticatedApiClient({
  required String baseUrl,
  required String? Function() getAccessToken,
  SessionService? session,
}) {
  final backendUri = Uri.parse(baseUrl);
  final dio = Dio(
    BaseOptions(
      baseUrl: baseUrl,
      headers: {
        'Accept': 'application/json',
        'Content-type': 'application/json',
      },
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 30),
      sendTimeout: const Duration(seconds: 30),

      followRedirects: false,
    ),
  );
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        final requestUri = options.uri;
        if (requestUri.scheme != backendUri.scheme ||
            requestUri.host != backendUri.host ||
            requestUri.port != backendUri.port) {
          handler.reject(
            DioException(
              requestOptions: options,
              error: StateError('Request is outside the backend origin.'),
            ),
          );
          return;
        }
        String? token;
        final sessionService = session;
        if (sessionService != null) {
          final previousSnapshot = options.extra[_snapshotKey];
          if (previousSnapshot is SessionSnapshot &&
              !sessionService.isCurrentSession(previousSnapshot)) {
            handler.reject(
              DioException(
                requestOptions: options,
                error: const SessionChangedException(),
              ),
            );
            return;
          }
          final snapshot = sessionService.captureSession();
          if (snapshot == null) {
            handler.reject(
              DioException(
                requestOptions: options,
                error: StateError('No access token. Please log in.'),
              ),
            );
            return;
          }
          options.extra[_snapshotKey] = snapshot;
          token = snapshot.accessToken;
        } else {
          token = getAccessToken();
        }
        if (token == null || token.isEmpty) {
          handler.reject(
            DioException(
              requestOptions: options,
              error: StateError('No access token. Please log in.'),
            ),
          );
          return;
        }
        options.headers['Authorization'] = 'Bearer $token';
        handler.next(options);
      },
      onError: (error, handler) async {
        final sessionService = session;
        final request = error.requestOptions;
        final method = request.method.toUpperCase();
        final isReadRequest = method == 'GET' || method == 'HEAD';

        if (sessionService == null ||
            error.response?.statusCode != 401 ||
            request.extra[_retriedKey] == true ||
            !isReadRequest ||
            request.data != null ||
            request.cancelToken?.isCancelled == true) {
          handler.next(error);
          return;
        }

        final snapshot = request.extra[_snapshotKey];

        if (snapshot is! SessionSnapshot) {
          handler.next(error);
          return;
        }

        try {
          // The session service coordinates concurrent refreshes and rejects
          // snapshots belonging to an old session.
          final refreshed = await sessionService.refreshAfterUnauthorized(
            snapshot,
          );

          if (request.cancelToken?.isCancelled == true) {
            handler.reject(
              DioException(
                requestOptions: request,
                type: DioExceptionType.cancel,
                error: 'Request was cancelled.',
              ),
            );
            return;
          }

          if (!sessionService.isCurrentSession(refreshed)) {
            throw const SessionChangedException();
          }

          final retry = request.copyWith(
            extra: {
              ...request.extra,
              _retriedKey: true,
              _snapshotKey: refreshed,
            },
          );

          final response = await dio.fetch<dynamic>(retry);
          handler.resolve(response);
        } on DioException catch (retryError) {
          handler.next(retryError);
        } catch (refreshError, stackTrace) {
          handler.next(
            DioException(
              requestOptions: request,
              error: refreshError,
              stackTrace: stackTrace,
            ),
          );
        }
      },
    ),
  );
  return dio;
}
