import 'package:dio/dio.dart';
import 'package:om_cryfio/core/network/api_response.dart';

final class SrpLoginChallenge {
  const SrpLoginChallenge({
    required this.challengeId,
    required this.passwordKdfSalt,
    required this.passwordKdfMemoryKiB,
    required this.passwordKdfIterations,
    required this.passwordKdfParallelism,
    required this.passwordKdfOutputBytes,
    required this.serverPublicValue,
  });

  final String challengeId;
  final String passwordKdfSalt;
  final int passwordKdfMemoryKiB;
  final int passwordKdfIterations;
  final int passwordKdfParallelism;
  final int passwordKdfOutputBytes;
  final String serverPublicValue;
}

final class SrpLoginResult {
  const SrpLoginResult({
    required this.serverProof,
    required this.accessToken,
    required this.refreshToken,
  });

  final String serverProof;
  final String accessToken;
  final String refreshToken;
}

final class AuthApiException extends ApiException {
  const AuthApiException(
    String message, {
    super.statusCode,
    super.code,
    super.errors,
    super.retryAfter,
    super.cause,
  }) : super(message: message);

  factory AuthApiException.from(ApiException error) => error is AuthApiException
      ? error
      : AuthApiException(
          error.message,
          statusCode: error.statusCode,
          code: error.code,
          errors: error.errors,
          retryAfter: error.retryAfter,
          cause: error.cause,
        );

  /// Refused because the backend is in maintenance. It answers this before it
  /// looks at the request, so nothing changed: a refresh token is still good.
  /// A 503 from anything else gives no such promise.
  bool get isMaintenance => statusCode == 503 && code == 'MAINTENANCE';

  @override
  String toString() => 'AuthApiException: $message';
}

final class RefreshedTokens {
  const RefreshedTokens({
    required this.accessToken,
    required this.refreshToken,
  });

  final String accessToken;
  final String refreshToken;
}

final class AuthApi {
  AuthApi(this._dio);

  final Dio _dio;

  Future<SrpLoginChallenge> startSrpLogin({
    required String email,
    required String clientPublicValue,
  }) async {
    try {
      final response = await _dio.post<dynamic>(
        '/api/v1/auth/srp/start',
        data: {'email': email, 'clientPublicValue': clientPublicValue},
      );
      final data = _successData(response);
      return SrpLoginChallenge(
        challengeId: data['challengeId'] as String,
        passwordKdfSalt: data['passwordKdfSalt'] as String,
        passwordKdfMemoryKiB: data['passwordKdfMemoryKiB'] as int,
        passwordKdfIterations: data['passwordKdfIterations'] as int,
        passwordKdfParallelism: data['passwordKdfParallelism'] as int,
        passwordKdfOutputBytes: data['passwordKdfOutputBytes'] as int,
        serverPublicValue: data['serverPublicValue'] as String,
      );
    } on DioException catch (error) {
      throw _dioError(error);
    }
  }

  Future<SrpLoginResult> finishSrpLogin({
    required String challengeId,
    required String clientProof,
    required String deviceName,
    String? devicePublicJwk,
    String? deviceLoginProof,
  }) async {
    try {
      final response = await _dio.post<dynamic>(
        '/api/v1/auth/srp/finish',
        data: {
          'challengeId': challengeId,
          'clientProof': clientProof,
          'deviceName': deviceName,
          'devicePublicJwk': ?devicePublicJwk,
          'deviceLoginProof': ?deviceLoginProof,
        },
      );
      final data = _successData(response);
      return SrpLoginResult(
        serverProof: data['serverProof'] as String,
        accessToken: data['accessToken'] as String,
        refreshToken: data['refreshToken'] as String,
      );
    } on DioException catch (error) {
      throw _dioError(error);
    }
  }

  Future<RefreshedTokens> refreshTokens({
    required String refreshToken,
    String? deviceRefreshProof,
  }) async {
    try {
      final response = await _dio.post<dynamic>(
        '/api/v1/auth/refresh',
        data: {
          'refreshToken': refreshToken,
          'deviceRefreshProof': ?deviceRefreshProof,
        },
      );
      final data = _successData(response);
      return RefreshedTokens(
        accessToken: data['accessToken'] as String,
        refreshToken: data['refreshToken'] as String,
      );
    } on DioException catch (error) {
      throw _dioError(error);
    }
  }

  Map<String, dynamic> _successData(Response<dynamic> response) {
    try {
      return envelopeDataMap(response);
    } on ApiException catch (error) {
      throw AuthApiException.from(error);
    }
  }

  AuthApiException _dioError(DioException error) =>
      AuthApiException.from(apiExceptionFromDio(error));
}
