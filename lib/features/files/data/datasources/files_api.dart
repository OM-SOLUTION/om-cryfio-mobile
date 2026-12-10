import 'package:dio/dio.dart';

/// Something went wrong calling the files endpoints. [code] is the backend's
/// error code (`CONFLICT`, `RESOURCE_NOT_FOUND`, ...) when it sent one.
final class FilesApiException implements Exception {
  const FilesApiException(this.message, {this.code, this.statusCode});

  final String message;
  final String? code;
  final int? statusCode;

  @override
  String toString() => 'FilesApiException($code): $message';
}

final class CreatedFolder {
  const CreatedFolder({required this.id, required this.name});
  final String id;
  final String name;
}

/// A part of an upload: where to send it and how many bytes it must have.
final class UploadPart {
  const UploadPart({
    required this.partNumber,
    required this.expectedSizeBytes,
    required this.uploadUrl,
  });
  final int partNumber;
  final int expectedSizeBytes;
  final String uploadUrl;
}

/// What the backend answers when an upload starts.
final class UploadPlan {
  const UploadPlan({
    required this.resourceId,
    required this.versionId,
    required this.multipart,
    required this.partSizeBytes,
    required this.parts,
  });
  final String resourceId;
  final String versionId;
  final bool multipart;
  final int partSizeBytes;
  final List<UploadPart> parts;
}

final class CompletedPart {
  const CompletedPart({required this.partNumber, required this.eTag});
  final int partNumber;
  final String eTag;
}

/// What the backend answers when a download is prepared.
final class DownloadPlan {
  const DownloadPlan({
    required this.encryptedDek,
    required this.plaintextSizeBytes,
    required this.encryptedSizeBytes,
    required this.chunkCount,
    required this.downloadUrl,
  });
  final String encryptedDek;
  final int plaintextSizeBytes;
  final int encryptedSizeBytes;
  final int chunkCount;
  final String downloadUrl;
}

/// One entry of a folder listing. The sizes are null for folders.
final class ResourceEntry {
  const ResourceEntry({
    required this.id,
    required this.isFolder,
    required this.name,
    this.fileExtension,
    this.plaintextSizeBytes,
    this.encryptedSizeBytes,
    this.createdAt,
    this.updatedAt,
  });
  final String id;
  final bool isFolder;
  final String name;
  final String? fileExtension;
  final int? plaintextSizeBytes;
  final int? encryptedSizeBytes;
  final DateTime? createdAt;
  final DateTime? updatedAt;
}

final class ResourcePage {
  const ResourcePage({required this.items, required this.hasNext});
  final List<ResourceEntry> items;
  final bool hasNext;
}

/// The files endpoints: folders, uploads, downloads and browsing. The [Dio]
/// given must send the signed-in user's access token. It stays pure Dart.
final class FilesApi {
  FilesApi(this._dio);

  final Dio _dio;

  Future<CreatedFolder> createFolder({
    required String name,
    String? parentFolderId,
  }) async {
    final data = await _send(
      () => _dio.post<dynamic>(
        '/api/v1/folders',
        data: {'parentFolderId': parentFolderId, 'name': name},
      ),
    );
    return CreatedFolder(
      id: data['folderId'] as String,
      name: data['name'] as String,
    );
  }

  /// Gives a file or folder a new name (the backend trims it and takes 1 to
  /// 255 characters; two items in one folder may have the same name). Returns
  /// the name the backend kept. Only the owner can rename for now.
  Future<String> renameResource({
    required String resourceId,
    required String name,
  }) async {
    final data = await _send(
      () => _dio.patch<dynamic>(
        '/api/v1/resources/$resourceId/name',
        data: {'name': name},
      ),
    );
    return data['name'] as String;
  }

  Future<UploadPlan> initializeUpload({
    String? parentFolderId,
    required String fileName,
    required int plaintextSizeBytes,
    required int encryptedSizeBytes,
    required String ciphertextSha256,
    required int chunkCount,
    required String recipientAccountId,
    required String encryptedDek,
  }) async {
    final data = await _send(
      () => _dio.post<dynamic>(
        '/api/v1/uploads',
        data: {
          'parentFolderId': parentFolderId,
          'fileName': fileName,
          'plaintextSizeBytes': plaintextSizeBytes,
          'encryptedSizeBytes': encryptedSizeBytes,
          'ciphertextSha256': ciphertextSha256,
          'chunkCount': chunkCount,
          'keyEnvelopes': [
            {
              'recipientAccountId': recipientAccountId,
              'encryptedDek': encryptedDek,
            },
          ],
        },
      ),
    );
    return UploadPlan(
      resourceId: data['resourceId'] as String,
      versionId: data['versionId'] as String,
      multipart: data['multipart'] as bool,
      partSizeBytes: (data['partSizeBytes'] as num).toInt(),
      parts: [
        for (final part in data['uploadParts'] as List)
          UploadPart(
            partNumber: ((part as Map)['partNumber'] as num).toInt(),
            expectedSizeBytes: (part['expectedSizeBytes'] as num).toInt(),
            uploadUrl: part['uploadUrl'] as String,
          ),
      ],
    );
  }

  /// Tells the backend the ciphertext is in the object store. For a single
  /// part upload [parts] is empty; for a multipart one it has every part's
  /// number and the ETag the store answered with. The backend then checks the
  /// size and SHA-256 of what was stored before the file becomes active.
  Future<void> completeUpload({
    required String versionId,
    required List<CompletedPart> parts,
  }) async {
    await _send(
      () => _dio.post<dynamic>(
        '/api/v1/uploads/$versionId/complete',
        data: {
          'parts': [
            for (final part in parts)
              {'partNumber': part.partNumber, 'eTag': part.eTag},
          ],
        },
      ),
    );
  }

  Future<DownloadPlan> prepareDownload(String resourceId) async {
    final data = await _send(
      () => _dio.get<dynamic>('/api/v1/files/$resourceId/download'),
    );
    return DownloadPlan(
      encryptedDek: data['encryptedDek'] as String,
      plaintextSizeBytes: (data['plaintextSizeBytes'] as num).toInt(),
      encryptedSizeBytes: (data['encryptedSizeBytes'] as num).toInt(),
      chunkCount: (data['chunkCount'] as num).toInt(),
      downloadUrl: data['downloadUrl'] as String,
    );
  }

  /// One page of what is in a folder (the top level when [parentFolderId] is
  /// null).
  Future<ResourcePage> browse({
    String? parentFolderId,
    int page = 0,
    int size = 50,
  }) async {
    Response<dynamic>? raw;
    final data = await _send(() async {
      raw = await _dio.get<dynamic>(
        '/api/v1/resources',
        queryParameters: {
          'parentFolderId': ?parentFolderId,
          'page': page,
          'size': size,
        },
      );
      return raw!;
    });
    return ResourcePage(
      items: [for (final item in data['__list'] as List) _entry(item as Map)],
      hasNext: raw?.headers.value('x-has-next') == 'true',
    );
  }

  ResourceEntry _entry(Map item) => ResourceEntry(
    id: item['id'] as String,
    isFolder: item['type'] == 'FOLDER',
    name: item['name'] as String,
    fileExtension: item['fileExtension'] as String?,
    plaintextSizeBytes: (item['plaintextSizeBytes'] as num?)?.toInt(),
    encryptedSizeBytes: (item['encryptedSizeBytes'] as num?)?.toInt(),
    createdAt: _time(item['createdAt']),
    updatedAt: _time(item['updatedAt']),
  );

  DateTime? _time(Object? value) =>
      value is String ? DateTime.tryParse(value) : null;

  /// Runs [call], checks the backend's `{success, data}` envelope and returns
  /// `data` as a map. A list `data` comes back as `{'__list': [...]}`.
  Future<Map<String, dynamic>> _send(
    Future<Response<dynamic>> Function() call,
  ) async {
    try {
      final response = await call();
      final body = response.data;
      if (body is! Map || body['success'] != true) {
        throw FilesApiException(
          body is Map && body['message'] is String
              ? body['message'] as String
              : 'The server sent an unexpected answer.',
          code: body is Map ? body['code'] as String? : null,
          statusCode: response.statusCode,
        );
      }
      final data = body['data'];
      if (data is List) return {'__list': data};
      if (data is Map) return Map<String, dynamic>.from(data);
      return const {};
    } on DioException catch (error) {
      final body = error.response?.data;
      throw FilesApiException(
        body is Map && body['message'] is String
            ? body['message'] as String
            : (error.message ?? 'The request failed.'),
        code: body is Map ? body['code'] as String? : null,
        statusCode: error.response?.statusCode,
      );
    }
  }
}
