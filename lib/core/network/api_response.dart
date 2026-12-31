import 'package:dio/dio.dart';

abstract final class ApiErrorCode {
  static const validationError = 'VALIDATION_ERROR';
  static const invalidRequest = 'INVALID_REQUEST';
  static const unauthorized = 'UNAUTHORIZED';
  static const forbidden = 'FORBIDDEN';
  static const notFound = 'RESOURCE_NOT_FOUND';
  static const conflict = 'CONFLICT';
  static const emailAlreadyRegistered = 'EMAIL_ALREADY_REGISTERED';
  static const usernameAlreadyTaken = 'USERNAME_ALREADY_TAKEN';
  static const verificationCodeInvalid = 'VERIFICATION_CODE_INVALID';
  static const verificationCodeExpired = 'VERIFICATION_CODE_EXPIRED';
  static const verificationResendTooSoon = 'VERIFICATION_RESEND_TOO_SOON';
  static const verificationAttemptsExceeded = 'VERIFICATION_ATTEMPTS_EXCEEDED';
  static const registrationExpired = 'REGISTRATION_EXPIRED';
  static const registrationTokenInvalid = 'REGISTRATION_TOKEN_INVALID';
  static const loginAttemptsExceeded = 'LOGIN_ATTEMPTS_EXCEEDED';
  static const accountSuspended = 'ACCOUNT_SUSPENDED';
  static const rateLimitExceeded = 'RATE_LIMIT_EXCEEDED';
  static const rateLimitUnavailable = 'RATE_LIMIT_UNAVAILABLE';
  static const requestBodyTooLarge = 'REQUEST_BODY_TOO_LARGE';
  static const internalError = 'INTERNAL_ERROR';
}

base class ApiException implements Exception {
  const ApiException({
    required this.message,
    this.statusCode,
    this.code,
    this.errors = const [],
    this.retryAfter,
    this.cause,
  });

  final String message;
  final int? statusCode;
  final String? code;
  final List<String> errors;
  final Duration? retryAfter;
  final Object? cause;

  bool get isNetworkError => statusCode == null;

  bool get isUnauthorized => statusCode == 401;

  @override
  String toString() =>
      'ApiException(${statusCode ?? '-'} ${code ?? '-'}): $message';
}

Map<String, dynamic> envelopeDataMap(Response<dynamic> response) {
  final data = _sucessBody(response)['data'];
  if (data is! Map) {
    throw ApiException(
      message: 'The response has no data.',
      statusCode: response.statusCode,
    );
  }
  return Map<String, dynamic>.from(data);
}

List<Map<String, dynamic>> envelopeDataList(Response<dynamic> response) {
  final data = _sucessBody(response)['data'];
  if (data is! List) {
    throw ApiException(
      message: 'The response has no list.',
      statusCode: response.statusCode,
    );
  }
  return data.map((item) {
    if (item is! Map) {
      throw ApiException(
        message: 'The response list has an invalid item.',
        statusCode: response.statusCode,
      );
    }
    return Map<String, dynamic>.from(item);
  }).toList();
}

String? envelopeOk(Response<dynamic> response) =>
    _sucessBody(response)['code'] as String?;

ApiException apiExceptionFromDio(DioException error) {
  final response = error.response;
  if (response == null) {
    return ApiException(
      message: switch (error.type) {
        DioExceptionType.connectionTimeout ||
        DioExceptionType.sendTimeout ||
        DioExceptionType.receiveTimeout =>
          'The server took too long to answer.',
        DioExceptionType.cancel => 'The request was cancelled.',
        _ => 'Could not reach the server.',
      },
      cause: error.error ?? error,
    );
  }
  final status = response.statusCode;
  final body = response.data;
  if (body is Map) {
    final map = Map<String, dynamic>.from(body);
    if (map.containsKey('success')) {
      return _fromEnvelope(map, status, response.headers, error);
    }
    final text = [map['message'], map['error']].whereType<String>().firstWhere(
      (s) => s.trim().isNotEmpty,
      orElse: () => 'Request failed.',
    );
    return ApiException(message: text, statusCode: status, cause: error);
  }
  if (status == 403) {
    return ApiException(
      message: 'Not signed in.',
      statusCode: 403,
      code: ApiErrorCode.forbidden,
      cause: error,
    );
  }
  return ApiException(
    message: 'Request failed with status $status.',
    statusCode: status,
    cause: error,
  );
}

Map<String, dynamic> _sucessBody(Response<dynamic> response) {
  final data = response.data;
  if (data is! Map) {
    throw ApiException(
      message: 'The server returned an invalid response.',
      statusCode: response.statusCode,
    );
  }
  final body = Map<String, dynamic>.from(data);
  if (body['success'] != true) {
    throw _fromEnvelope(body, response.statusCode, response.headers, null);
  }
  return body;
}

ApiException _fromEnvelope(
  Map<String, dynamic> body,
  int? httpStatus,
  Headers headers,
  Object? cause,
) {
  final errors = body['errors'];
  final retryAfter = int.tryParse(headers.value('retry-after') ?? '');
  return ApiException(
    message: body['message'] as String? ?? 'Request failed.',
    statusCode: httpStatus ?? (body['status'] as num?)?.toInt(),
    code: body['code'] as String?,
    errors: errors is List ? errors.map((e) => '$e').toList() : const [],
    retryAfter: retryAfter == null ? null : Duration(seconds: retryAfter),
    cause: cause,
  );
}
