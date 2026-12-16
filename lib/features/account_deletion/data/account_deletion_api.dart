import 'package:dio/dio.dart';

import 'package:om_cryfio/core/network/api_response.dart';

/// Deleting an account, as backend PR #42 (`feat/account-deletion`, not merged
/// yet) defines it. Both calls are public: they need no token, because the
/// same steps run on the web page for people who no longer have the app.
///
/// 1. [requestCode] emails a 6-digit code to the account. The backend always
///    answers 202, whether an account exists or not.
/// 2. [confirm] with that code schedules the deletion and signs every session
///    out. Logging in again before the returned date cancels it.
///
/// If the backend changes the paths before it merges, change them here.
final class AccountDeletionApi {
  AccountDeletionApi(this._dio);

  static const requestPath = '/api/v1/account-deletion/request';
  static const confirmPath = '/api/v1/account-deletion/confirm';

  final Dio _dio;

  /// Asks the backend to email a deletion code to [email].
  Future<void> requestCode(String email) => _call(() async {
    final response = await _dio.post<dynamic>(
      requestPath,
      data: {'email': email.trim()},
    );
    envelopeOk(response);
  });

  /// Confirms the deletion of the account [email] with the emailed [code].
  /// Returns when the backend will delete it for good.
  Future<DateTime> confirm({required String email, required String code}) =>
      _call(() async {
        final response = await _dio.post<dynamic>(
          confirmPath,
          data: {'email': email.trim(), 'code': code.trim()},
        );
        final data = envelopeDataMap(response);
        return DateTime.parse(data['purgeScheduledAt'] as String);
      });

  Future<T> _call<T>(Future<T> Function() request) async {
    try {
      return await request();
    } on DioException catch (error) {
      throw apiExceptionFromDio(error);
    } on FormatException catch (error) {
      throw ApiException(
        message: 'The server sent an unexpected answer.',
        cause: error,
      );
    } on TypeError catch (error) {
      throw ApiException(
        message: 'The server sent an unexpected answer.',
        cause: error,
      );
    }
  }
}
