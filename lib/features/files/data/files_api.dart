import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:om_cryfio/core/crypto/identity_crypto.dart';
import 'package:om_cryfio/core/network/api_response.dart';

/// What `GET /api/v1/files/{id}/download` returns.

final class FileDownloadInfo {
  const FileDownloadInfo({
    required this.encryptedDek,
    required this.plaintextSizeBytes,
    required this.encryptedSizeBytes,
    required this.chunkCount,
    required this.downloadUrl,
    required this.downloadUrlExpiresAt,
  });

  factory FileDownloadInfo.fromJson(Map<String, dynamic> json) {
    return FileDownloadInfo(
      encryptedDek: decodeBase64Url(json['encryptedDek'] as String),
      plaintextSizeBytes: (json['plaintextSizeBytes'] as num).toInt(),
      encryptedSizeBytes: (json['encryptedSizeBytes'] as num).toInt(),
      chunkCount: (json['chunkCount'] as num).toInt(),
      downloadUrl: json['downloadUrl'] as String,
      downloadUrlExpiresAt: DateTime.parse(json['downloadUrlExpiresAt'] as String),
    );
  }

  final Uint8List encryptedDek;
  final int plaintextSizeBytes;
  final int encryptedSizeBytes;
  final int chunkCount;
  final String downloadUrl;
  final DateTime downloadUrlExpiresAt;
}

/// A file in the recycle bin.
final class RecycledFile {
  const RecycledFile({
    required this.id,
    required this.name,
    required this.deletedAt,
    this.fileExtension,
    this.parentFolderId,
  });

  factory RecycledFile.fromJson(Map<String, dynamic> json) =>
      RecycledFile(
        id: json['id'] as String,
        name: json['name'] as String,
        fileExtension: json['fileExtension'] as String?,
        parentFolderId: json['parentFolderId'] as String?,
        deletedAt: DateTime.parse(json['deletedAt'] as String),
      );

  /// Files in the bin are deleted for good this long after [deletedAt].
  static const retention = Duration(days: 7);
  final String id;
  final String name;
  final String? fileExtension;
  final String? parentFolderId;
  final DateTime deletedAt;

  DateTime get purgeAt => deletedAt.add(retention);

  /// Whole days left before the file is deleted for good, for
  /// "deleted in X days". Never below 0.
  int daysLeft(DateTime now) {
    final left = purgeAt.difference(now);
    if (left.isNegative) return 0;
    return (left.inHours + 23) ~/ 24;
  }
}

final class RecycleBinPage {
  const RecycleBinPage({
    required this.items,
    required this.page,
    required this.size,
    required this.hasNext,
  });

  final List<RecycledFile> items;
  final int page;
  final int size;
  final bool hasNext;
}

final class FilesApi {
  FilesApi(this._dio);

  static const defaultPageSize = 50;
  static const maxPageSize = 100;
  final Dio _dio;

  Future<FileDownloadInfo> getDownload(String fileId) {
    return _call(() async {
      final response = await _dio.get<dynamic>(
          '/api/v1/files/${Uri.encodeComponent(fileId)}/download'
      );
      return FileDownloadInfo.fromJson(envelopeDataMap(response));
    });
  }

  /// Moves a file to the recycle bin. 409 if it's already there, 400 for a folder.
  Future<void> moveToRecycleBin(String fileId) {
    return _call(() async {
      final response = await _dio.delete<dynamic>(
          '/api/v1/files/${Uri.encodeComponent(fileId)}'
      );
      envelopeOk(response);
    });
  }

  Future<RecycleBinPage> listRecycleBin({
    int page = 0,
    int size = defaultPageSize,
  }) {
    if (page < 0) {
      throw ArgumentError.value(page, 'page', 'Must be 0 or more.');
    }
    if (size < 1 || size > maxPageSize) {
      throw ArgumentError.value(size, 'size', 'Must be 1 to $maxPageSize.');
    }
    return _call(() async {
      final response = await _dio.get<dynamic>(
          '/api/v1/files/recycle-bin',
          queryParameters: {'page': page, 'size': size}
      );
      final items = envelopeDataList(response)
          .map(RecycledFile.fromJson)
          .toList();
      final headers = response.headers;
      return RecycleBinPage(
          items: List.unmodifiable(items),
          page: int.tryParse(headers.value('x-page') ?? '') ?? page,
          size: int.tryParse(headers.value('x-page-size') ?? '') ?? size,
          hasNext: headers.value('x-has-next')?.toLowerCase() == 'true'
      );
    });
  }

  Future<void> restore(String fileId) {
    return _call(() async {
      final response = await _dio.post<dynamic>(
          '/api/v1/files/${Uri.encodeComponent(fileId)}/restore');
      envelopeOk(response);
    });
  }

  Future<void> deletePermanently(String fileId) {
    return _call(() async {
      final response = await _dio.delete<dynamic>(
          '/api/v1/files/${Uri.encodeComponent(fileId)}/permanent'
      );
      envelopeOk(response);
    });
  }

  Future<T> _call<T>(Future<T> Function() request) async {
    try {
      return await request();
    } on DioException catch (error) {
      throw apiExceptionFromDio(error);
    } on FormatException catch (error) {
      throw ApiException(
        message: 'The server sent invalid file data.', cause: error,);
    } on TypeError catch (error) {
      throw ApiException(
        message: 'The server sent invalid file data.', cause: error,);
    }
  }
}
