import 'package:dio/dio.dart';
import 'package:om_cryfio/features/auth/application/access_token.dart';
import 'package:om_cryfio/features/auth/application/session_service.dart';

const _snapshotKey = 'cryfio.auth.snapshot';
const _retriedKey = 'cryfio.auth.retried';

/// How long before it expires an access token is replaced, so that it does
/// not run out while a request is on its way.
const accessTokenRenewalMargin = Duration(seconds: 30);

/// Whether the token of [snapshot] should be replaced before it is sent.
///
/// The token's lifetime (`exp` minus `iat`, both by the server's clock) is
/// counted from when this phone received it, so a phone clock that is off
/// does not matter. A token without `iat` falls back to its `exp` by the
/// phone's clock, and one without `exp` is never replaced in advance.
bool accessTokenNeedsRenewal(SessionSnapshot snapshot, DateTime now) {
  final expiresAt = accessTokenExpiry(snapshot.accessToken);
  if (expiresAt == null) return false;
  final issuedAt = accessTokenIssueTime(snapshot.accessToken);
  final renewAt = issuedAt != null && expiresAt.isAfter(issuedAt)
      ? snapshot.receivedAt.add(expiresAt.difference(issuedAt))
      : expiresAt;
  return !now.isBefore(renewAt.subtract(accessTokenRenewalMargin));
}

/// The Dio client for the backend's protected endpoints.
///
/// With a [session] it attaches the current access token, replaces a token
/// that has expired or is about to before sending, and when the backend still
/// refuses the token (401, or 403, which the backend answers to a missing or
/// expired token) it refreshes once. A GET or HEAD is then sent again; any
/// other request is not, because it may already have taken effect, but the
/// next one goes out with the new token.
Dio createAuthenticatedApiClient({
  required String baseUrl,
  required String? Function() getAccessToken,
  SessionService? session,
  DateTime Function()? clock,
}) {
  final now = clock ?? DateTime.now;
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
      onRequest: (options, handler) async {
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
          var snapshot = sessionService.captureSession();
          if (snapshot == null) {
            handler.reject(
              DioException(
                requestOptions: options,
                error: StateError('No access token. Please log in.'),
              ),
            );
            return;
          }
          if (accessTokenNeedsRenewal(snapshot, now())) {
            try {
              // Requests sent together share one refresh: the session
              // service replaces the token only if it is still this one.
              snapshot = await sessionService.refreshAfterUnauthorized(
                snapshot,
              );
            } catch (refreshError, stackTrace) {
              handler.reject(
                DioException(
                  requestOptions: options,
                  error: refreshError,
                  stackTrace: stackTrace,
                ),
              );
              return;
            }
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
        final status = error.response?.statusCode;
        final method = request.method.toUpperCase();
        final canResend =
            (method == 'GET' || method == 'HEAD') && request.data == null;

        if (sessionService == null ||
            (status != 401 && status != 403) ||
            request.extra[_retriedKey] == true ||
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

          if (!canResend) {
            // It may already have taken effect: report the refusal, and let
            // the next request go out with the new token.
            handler.next(error);
            return;
          }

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
