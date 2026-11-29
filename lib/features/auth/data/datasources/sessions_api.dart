import 'package:dio/dio.dart';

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

final class SessionsApiException implements Exception {
  const SessionsApiException(this.message);
  final String message;
  @override
  String toString() => 'SessionApiException: $message';
}

final class SessionsApi {
  SessionsApi(this._dio);

  final Dio _dio;
  Future<List<ActiveSession>> listSessions() async {
    try {
      final response = await _dio.get<dynamic>('/api/v1/account/sessions');
      if (response.data is! Map) {
        throw const SessionsApiException(
          'Backend returned an invalid response.',
        );
      }
      final body = Map<String, dynamic>.from(response.data as Map);
      if (body['success'] != true) {
        throw SessionsApiException(
          body['message'] as String? ?? 'Could not list sessions.',
        );
      }
      if (body['data'] is! List) {
        throw const SessionsApiException(
          'Backend response does not contain a session list.',
        );
      }
      return (body['data'] as List)
          .map((item) {
            if (item is! Map) {
              throw const SessionsApiException('Invalid session data.');
            }
            return ActiveSession.fromJson(Map<String, dynamic>.from(item));
          })
          .toList(growable: false);
    } on DioException catch (error) {
      final body = error.response?.data;
      if (body is Map && body['message'] is String) {
        throw SessionsApiException(body['message'] as String);
      }
      throw SessionsApiException('Session request failed: ${error.message}');
    }
  }

  Future<void> revokeSession(String sessionId) async {
    if (sessionId.isEmpty) {
      throw ArgumentError('Session ID cannot be empty.');
    }
    try {
      final response = await _dio.delete<dynamic>(
        '/api/v1/account/sessions/${Uri.encodeComponent(sessionId)}',
      );
      if (response.data is! Map) {
        throw const SessionsApiException(
          'Backend returned an invalid response.',
        );
      }
      final body = Map<String, dynamic>.from(response.data as Map);
      if (body['success'] != true) {
        throw SessionsApiException(
          body['message'] as String? ?? 'Could not revoke session.',
        );
      }
    } on DioException catch (error) {
      final body = error.response?.data;
      if (body is Map && body['message'] is String) {
        throw SessionsApiException(body['message'] as String);
      }
      throw SessionsApiException('Session request failed: ${error.message}');
    }
  }

  /// Requests revocation of the current backend session.
  Future<void> logoutCurrentSession() async {
    try {
      final response = await _dio.delete<dynamic>(
        '/api/v1/account/sessions/current',
      );
      if (response.data is! Map) {
        throw const SessionsApiException(
          'Backend returned an invalid response.',
        );
      }
      final body = Map<String, dynamic>.from(response.data as Map);
      if (body['success'] != true) {
        throw SessionsApiException(
          body['message'] as String? ?? 'Could not log out.',
        );
      }
    } on DioException catch (error) {
      final body = error.response?.data;
      if (body is Map && body['message'] is String) {
        throw SessionsApiException(body['message'] as String);
      }
      throw SessionsApiException('Logout request failed: ${error.message}');
    }
  }
}
