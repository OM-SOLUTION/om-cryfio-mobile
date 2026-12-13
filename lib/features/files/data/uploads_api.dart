import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:om_cryfio/core/network/api_response.dart';

final class KeyEnvelope {
  const KeyEnvelope({
    required this.recipientAccountId,
    required this.encryptedDek,
  });

  final String recipientAccountId;
  final List<int> encryptedDek;

  Map<String, dynamic> toJson() => {
    'recipientAccountId': recipientAccountId,
    'encryptedDek': _base64UrlNoPad(encryptedDek),
  };
}

/// The body of `POST /api/v1/uploads`.
final class UploadRequest {
  const UploadRequest({
    required this.fileName,
    required this.plaintextSizeBytes,
    required this.encryptedSizeBytes,
    required this.ciphertextSha256,
    required this.chunkCount,
    required this.keyEnvelopes,
    this.parentFolderId,
  });

  final String fileName;

  /// Null for the root.
  final String? parentFolderId;
  final int plaintextSizeBytes;
  final int encryptedSizeBytes;

  /// SHA-256 of the whole encrypted output, 32 bytes.
  final List<int> ciphertextSha256;
  final int chunkCount;
  final List<KeyEnvelope> keyEnvelopes;

  Map<String, dynamic> toJson() => {
    'fileName': fileName,
    'parentFolderId': parentFolderId,
    'plaintextSizeBytes': plaintextSizeBytes,
    'encryptedSizeBytes': encryptedSizeBytes,
    'ciphertextSha256': _base64UrlNoPad(ciphertextSha256),
    'chunkCount': chunkCount,
    'keyEnvelopes': [for (final envelope in keyEnvelopes) envelope.toJson()],
  };
}

/// Where to send the encrypted bytes: an Azure SAS URL, valid for 15 min.
final class UploadTarget {
  const UploadTarget({
    required this.resourceId,
    required this.versionId,
    required this.uploadUrl,
    required this.uploadUrlExpiresAt,
    required this.blockSizeBytes,
    required this.blockCount,
    required this.storageServiceVersion,
  });

  factory UploadTarget.fromJson(Map<String, dynamic> json) => UploadTarget(
    resourceId: json['resourceId'] as String,
    versionId: json['versionId'] as String,
    uploadUrl: json['uploadUrl'] as String,
    uploadUrlExpiresAt: DateTime.parse(json['uploadUrlExpiresAt'] as String),
    blockSizeBytes: (json['blockSizeBytes'] as num).toInt(),
    blockCount: (json['blockCount'] as num).toInt(),
    storageServiceVersion: json['storageServiceVersion'] as String,
  );
  final String resourceId;
  final String versionId;
  final String uploadUrl;
  final DateTime uploadUrlExpiresAt;
  final int blockSizeBytes;
  final int blockCount;

  /// Goes in the `x-ms-version` header of every Azure call.
  final String storageServiceVersion;
}

enum UploadStatus {
  pendingUpload,
  verifying,
  active,
  failed,
  cleanupPending,
  cleaned,
  unknown,
}

UploadStatus _parseStatus(Object? value) => switch (value) {
  'PENDING_UPLOAD' => UploadStatus.pendingUpload,
  'VERIFYING' => UploadStatus.verifying,
  'ACTIVE' => UploadStatus.active,
  'FAILED' => UploadStatus.failed,
  'CLEANUP_PENDING' => UploadStatus.cleanupPending,
  'CLEANED' => UploadStatus.cleaned,
  _ => UploadStatus.unknown,
};

final class UploadState {
  const UploadState({
    required this.versionId,
    required this.status,
    this.resourceId,
  });

  factory UploadState.fromJson(Map<String, dynamic> json) => UploadState(
    resourceId: json['resourceId'] as String?,
    versionId: json['versionId'] as String,
    status: _parseStatus(json['status']),
  );

  final String? resourceId;
  final String versionId;
  final UploadStatus status;
}

/// The backend side of an upload. Give it the authenticated Dio.
/// The bytes themselves go to Azure through [AzureBlobUploader].
final class UploadsApi {
  UploadsApi(this._dio);

  final Dio _dio;

  /// Step 2: registers the upload and returns where to send the bytes.
  Future<UploadTarget> init(UploadRequest request) {
    return _call(() async {
      final response = await _dio.post<dynamic>(
        '/api/v1/uploads',
        data: request.toJson(),
      );
      return UploadTarget.fromJson(envelopeDataMap(response));
    });
  }

  Future<UploadTarget> refreshUrl(String versionId) {
    return _call(() async {
      final response = await _dio.post<dynamic>(
        '/api/v1/uploads/${Uri.encodeComponent(versionId)}/urls/refresh',
      );
      return UploadTarget.fromJson(envelopeDataMap(response));
    });
  }

  /// Keeps a long upload alive. Without activity for 30 min it is deleted.
  Future<void> heartbeat(String versionId) {
    return _call(() async {
      final response = await _dio.post<dynamic>(
        '/api/v1/uploads/${Uri.encodeComponent(versionId)}/heartbeat',
      );
      envelopeOk(response);
    });
  }

  /// Step 4: asks the server to check the bytes. Safe to call again.
  Future<UploadState> complete(String versionId) {
    return _call(() async {
      final response = await _dio.post<dynamic>(
        '/api/v1/uploads/${Uri.encodeComponent(versionId)}/complete',
      );
      return UploadState.fromJson(envelopeDataMap(response));
    });
  }

  /// Step 5: the current state, polled while it is [UploadStatus.verifying].
  Future<UploadState> status(String versionId) {
    return _call(() async {
      final response = await _dio.get<dynamic>(
        '/api/v1/uploads/${Uri.encodeComponent(versionId)}',
      );
      return UploadState.fromJson(envelopeDataMap(response));
    });
  }

  Future<T> _call<T>(Future<T> Function() request) async {
    try {
      return await request();
    } on DioException catch (error) {
      throw apiExceptionFromDio(error);
    } on FormatException catch (error) {
      throw ApiException(
        message: 'The server sent invalid upload data.',
        cause: error,
      );
    }
  }
}

String _base64UrlNoPad(List<int> bytes) =>
    base64Url.encode(bytes).replaceAll('=', '');
