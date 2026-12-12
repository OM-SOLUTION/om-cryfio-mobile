import 'dart:typed_data';

import 'package:dio/dio.dart';

/// Sending to or reading from the object store failed.
final class ObjectStoreException implements Exception {
  const ObjectStoreException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => 'ObjectStoreException($statusCode): $message';
}

/// Talks to the object store through the pre-signed URLs the backend hands
/// out, and only through them.
///
/// It must use its own [Dio], never the one that carries the user's access
/// token: the URL already holds the permission, and the token must not be sent
/// to the store. The URLs are single use and last 15 minutes. Pure Dart.
class ObjectStoreClient {
  ObjectStoreClient({Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 15),
              receiveTimeout: const Duration(minutes: 5),
              sendTimeout: const Duration(minutes: 5),
              // Accept every answer here so a store error keeps its body.
              validateStatus: (_) => true,
            ),
          );

  final Dio _dio;

  /// Sends [bytes] to [url] and returns the ETag the store answered with, which
  /// a multipart upload needs to finish. The size must be exactly the part's.
  /// [onProgress] gets how many bytes have gone out so far.
  Future<String> putPart(
    String url,
    Uint8List bytes, {
    void Function(int sentBytes)? onProgress,
  }) async {
    final Response<dynamic> response;
    try {
      response = await _dio.put<dynamic>(
        url,
        // In small pieces, so progress moves instead of jumping.
        data: Stream.fromIterable(_pieces(bytes)),
        options: Options(
          headers: {Headers.contentLengthHeader: bytes.length},
          responseType: ResponseType.plain,
        ),
        onSendProgress: onProgress == null
            ? null
            : (sent, total) => onProgress(sent),
      );
    } on DioException catch (error) {
      throw ObjectStoreException(error.message ?? 'The upload failed.');
    }
    _check(response, 'upload');
    final eTag = response.headers.value('etag');
    if (eTag == null || eTag.isEmpty) {
      throw const ObjectStoreException('The store sent no ETag for the part.');
    }
    return eTag;
  }

  static Iterable<Uint8List> _pieces(Uint8List bytes) sync* {
    const size = 64 * 1024;
    if (bytes.isEmpty) yield bytes;
    for (var start = 0; start < bytes.length; start += size) {
      final end = start + size < bytes.length ? start + size : bytes.length;
      yield Uint8List.sublistView(bytes, start, end);
    }
  }

  /// Reads the whole object at [url]. [onProgress] gets the bytes received so
  /// far and the total (which is -1 if the store did not say).
  Future<Uint8List> get(
    String url, {
    void Function(int receivedBytes, int totalBytes)? onProgress,
  }) async {
    final Response<dynamic> response;
    try {
      response = await _dio.get<dynamic>(
        url,
        options: Options(responseType: ResponseType.bytes),
        onReceiveProgress: onProgress,
      );
    } on DioException catch (error) {
      throw ObjectStoreException(error.message ?? 'The download failed.');
    }
    _check(response, 'download');
    final body = response.data;
    if (body is! List<int>) {
      throw const ObjectStoreException('The store sent no data.');
    }
    return body is Uint8List ? body : Uint8List.fromList(body);
  }

  void _check(Response<dynamic> response, String what) {
    final status = response.statusCode ?? 0;
    if (status < 200 || status >= 300) {
      throw ObjectStoreException(
        'The $what was refused by the store (HTTP $status).',
        statusCode: status,
      );
    }
  }
}
