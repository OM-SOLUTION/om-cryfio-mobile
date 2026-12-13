import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

final class AzureUploadException implements Exception {
  const AzureUploadException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  /// The SAS URL expired or was refused: get a new one and try again.
  bool get isAuthorizationError => statusCode == 401 || statusCode == 403;

  @override
  String toString() => 'AzureUploadException(${statusCode ?? '-'}): $message';
}

/// Sends encrypted bytes straight to Azure Blob Storage with a SAS URL
/// It uses its own Dio, with no interceptors, so theaccess token never reaches Azure.
final class AzureBlobUploader {
  AzureBlobUploader({Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 15),
              sendTimeout: const Duration(minutes: 2),
              receiveTimeout: const Duration(seconds: 30),
            ),
          );
  final Dio _dio;

  /// The id of block [index]. Azure needs base64 ids of one length.
  static String blockId(int index) =>
      base64.encode(utf8.encode(index.toString().padLeft(6, '0')));

  /// Uploads one block. Nothing is visible until [commitBlockList].
  Future<void> putBlock({
    required String uploadUrl,
    required String storageServiceVersion,
    required String blockId,
    required Uint8List bytes,
  }) async {
    await _put(
      '$uploadUrl&comp=block&blockid=${Uri.encodeQueryComponent(blockId)}',
      storageServiceVersion: storageServiceVersion,
      contentType: 'application/octet-stream',
      body: bytes,
    );
  }

  Future<void> commitBlockList({
    required String uploadUrl,
    required String storageServiceVersion,
    required List<String> blockIds,
  }) async {
    final xml = StringBuffer('<?xml version="1.0" encoding="utf-8"?>')
      ..write('<BlockList>');
    for (final id in blockIds) {
      xml.write('<Latest>$id</Latest>');
    }
    xml.write('</BlockList>');
    await _put(
      '$uploadUrl&comp=blocklist',
      storageServiceVersion: storageServiceVersion,
      contentType: 'application/xml',
      body: Uint8List.fromList(utf8.encode(xml.toString())),
    );
  }

  Future<void> _put(
    String url, {
    required String storageServiceVersion,
    required String contentType,
    required Uint8List body,
  }) async {
    try {
      await _dio.put<dynamic>(
        url,
        data: Stream<List<int>>.value(body),
        options: Options(
          headers: {
            'x-ms-version': storageServiceVersion,
            Headers.contentTypeHeader: contentType,
            Headers.contentLengthHeader: body.length,
          },
          responseType: ResponseType.plain,
        ),
      );
    } on DioException catch (error) {
      throw AzureUploadException(
        'Azure refused the upload: ${error.type.name}',
        statusCode: error.response?.statusCode,
      );
    }
  }
}
