import 'dart:typed_data';

import 'package:dio/dio.dart';

final class AzureDownloadException implements Exception {
  const AzureDownloadException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  bool get isAuthorizationError => statusCode == 401 || statusCode == 403;

  @override
  String toString() => 'AzureDownloadException(${statusCode ?? '-'}): $message';
}

/// Reads encrypted bytes straight from Azure Blob Storage with a read-only
/// SAS URL. It uses its own Dio, with no interceptors, so the
/// access token never reaches Azure.
final class AzureBlobDownloader {
  AzureBlobDownloader({Dio? dio})
    : _dio = dio ?? Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(minutes: 2),
        ),
      );
  final Dio _dio;

  /// Downloads the whole blob into memory.
  Future<Uint8List> download(
    String downloadUrl, {
    void Function(int receivedBytes, int totalBytes)? onProgress,
    CancelToken? cancelToken,
  }) async {
    try {
      final response = await _dio.get<List<int>>(
        downloadUrl,
        options: Options(responseType: ResponseType.bytes),
        onReceiveProgress: onProgress,
        cancelToken: cancelToken,
      );
      final data = response.data;
      if (data == null) {
        throw const AzureDownloadException('Azure sent no data.');
      }
      return data is Uint8List ? data : Uint8List.fromList(data);
    } on DioException catch (error) {
      throw AzureDownloadException(
        'Azure refused the download: ${error.type.name}',
        statusCode: error.response?.statusCode,
      );
    }
  }
}
