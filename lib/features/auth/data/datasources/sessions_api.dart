import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:om_cryfio/core/network/api_response.dart';

final class ActiveSession {
  const ActiveSession({
    required this.sessionId,
    required this.isCurrent,
    this.deviceName,
    this.createdAt,
    this.lastActivityAt,
    this.expiresAt,
  });

  final String sessionId;
  final bool isCurrent;
  final String? deviceName;
  final String? createdAt;
  final String? lastActivityAt;
  final String? expiresAt;

  factory ActiveSession.fromJson(Map<String, dynamic> json) {
    return ActiveSession(
      sessionId: json['sessionId'] as String,
      isCurrent: json['isCurrent'] as bool,
      deviceName: json['deviceName'] as String?,
      createdAt: json['createdAt'] as String?,
      lastActivityAt: json['lastActivityAt'] as String?,
      expiresAt: json['expiresAt'] as String?,
    );
  }
}

final class SessionsApiException extends ApiException {
  const SessionsApiException(
    String message, {
    super.statusCode,
    super.code,
    super.errors,
    super.retryAfter,
    super.cause,
  }) : super(message: message);

  factory SessionsApiException.from(ApiException error) =>
      error is SessionsApiException
      ? error
      : SessionsApiException(
          error.message,
          statusCode: error.statusCode,
          code: error.code,
          errors: error.errors,
          retryAfter: error.retryAfter,
          cause: error.cause,
        );

  @override
  String toString() => 'SessionsApiException: $message';
}

final class SessionsApi {
  SessionsApi(this._dio);

  final Dio _dio;

  Future<List<ActiveSession>> listSessions() async {
    return _call(() async {
      final response = await _dio.get<dynamic>('/api/v1/account/sessions');
      return envelopeDataList(response)
          .map(ActiveSession.fromJson)
          .toList(growable: false);
    });
  }

  /// Signs another device out.
  Future<void> revokeSession(String sessionId) async {
    if (sessionId.isEmpty) {
      throw ArgumentError('Session ID cannot be empty.');
    }
    return _call(() async {
      final response = await _dio.delete<dynamic>(
        '/api/v1/account/sessions/${Uri.encodeComponent(sessionId)}',
      );
      envelopeOk(response);
    });
  }

  /// Requests revocation of the current backend session. This is logout.
  Future<void> logoutCurrentSession() async {
    return _call(() async {
      final response = await _dio.delete<dynamic>(
        '/api/v1/account/sessions/current',
      );
      envelopeOk(response);
    });
  }

  Future<T> _call<T>(Future<T> Function() request) async {
    try {
      return await request();
    } on DioException catch (error) {
      throw SessionsApiException.from(apiExceptionFromDio(error));
    } on ApiException catch (error) {
      throw SessionsApiException.from(error);
    }
  }
}
