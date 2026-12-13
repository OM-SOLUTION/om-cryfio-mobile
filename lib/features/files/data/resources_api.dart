import 'package:dio/dio.dart';
import 'package:om_cryfio/core/network/api_response.dart';

enum ResourceType { folder, file }

/// A file or folder as `GET /api/v1/resources` lists it
final class Resource {
  const Resource({
    required this.id,
    required this.type,
    required this.name,
    required this.createdAt,
    required this.updatedAt,
    this.fileExtension,
    this.plaintextSizeBytes,
    this.encryptedSizeBytes,
  });

  factory Resource.fromJson(Map<String, dynamic> json) {
    return Resource(
      id: json['id'] as String,
      type: _parseType(json['type']),
      name: json['name'] as String,
      fileExtension: json['fileExtension'] as String?,
      plaintextSizeBytes: (json['plaintextSizeBytes'] as num?)?.toInt(),
      encryptedSizeBytes: (json['encryptedSizeBytes'] as num?)?.toInt(),
      createdAt: DateTime.parse(json['createdAt'] as String),
      updatedAt: DateTime.parse(json['updatedAt'] as String),
    );
  }

  final String id;
  final ResourceType type;
  final String name;

  /// Null for folders.
  final String? fileExtension;
  final int? plaintextSizeBytes;
  final int? encryptedSizeBytes;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isFolder => type == ResourceType.folder;
}

/// One page of a folder. There is no total count: show "load more" while
/// [hasNext] is true.
final class ResourcePage {
  const ResourcePage({
    required this.items,
    required this.page,
    required this.size,
    required this.hasNext,
  });

  final List<Resource> items;
  final int page;
  final int size;
  final bool hasNext;
}

final class CreatedFolder {
  const CreatedFolder({
    required this.folderId,
    required this.name,
    required this.createdAt,
    this.parentFolderId,
  });

  factory CreatedFolder.fromJson(Map<String, dynamic> json) => CreatedFolder(
    folderId: json['folderId'] as String,
    parentFolderId: json['parentFolderId'] as String?,
    name: json['name'] as String,
    createdAt: DateTime.parse(json['createdAt'] as String),
  );
  final String folderId;
  final String? parentFolderId;
  final String name;
  final DateTime createdAt;
}

final class RenamedResource {
  const RenamedResource({
    required this.id,
    required this.type,
    required this.name,
    required this.updatedAt,
    this.fileExtension,
  });

  factory RenamedResource.fromJson(Map<String, dynamic> json) =>
      RenamedResource(
        id: json['id'] as String,
        type: _parseType(json['type']),
        name: json['name'] as String,
        fileExtension: json['fileExtension'] as String?,
        updatedAt: DateTime.parse(json['updatedAt'] as String),
      );
  final String id;
  final ResourceType type;
  final String name;
  final String? fileExtension;
  final DateTime updatedAt;
}

final class MovedResource {
  const MovedResource({
    required this.id,
    required this.updatedAt,
    this.parentFolderId,
  });

  factory MovedResource.fromJson(Map<String, dynamic> json) => MovedResource(
    id: json['id'] as String,
    parentFolderId: json['parentFolderId'] as String?,
    updatedAt: DateTime.parse(json['updatedAt'] as String),
  );
  final String id;
  final String? parentFolderId;
  final DateTime updatedAt;
}

final class ResourcesApi {
  ResourcesApi(this._dio);

  static const defaultPageSize = 50;
  static const maxPageSize = 100;
  static const maxNameLength = 255;
  final Dio _dio;

  /// Lists a folder, folders first and then by name. Leave [parentFolderId] out for the root.
  Future<ResourcePage> listFolder({
    String? parentFolderId,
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
        '/api/v1/resources',
        queryParameters: {
          'parentFolderId': ?parentFolderId,
          'page': page,
          'size': size,
        },
      );
      final items = envelopeDataList(response).map(Resource.fromJson).toList();
      final headers = response.headers;
      return ResourcePage(
        items: List.unmodifiable(items),
        page: int.tryParse(headers.value('x-page') ?? '') ?? page,
        size: int.tryParse(headers.value('x-page-size') ?? '') ?? size,
        hasNext: headers.value('x-has-next')?.toLowerCase() == 'true',
      );
    });
  }

  /// Creates a folder. Leave [parentFolderId] out to create it at the root. Two folders with the same name in one place are allowed.
  Future<CreatedFolder> createFolder({
    required String name,
    String? parentFolderId,
  }) {
    final trimmed = _checkName(name);
    return _call(() async {
      final response = await _dio.post<dynamic>(
        '/api/v1/folders',
        data: {'name': trimmed, 'parentFolderId': parentFolderId},
      );
      return CreatedFolder.fromJson(envelopeDataMap(response));
    });
  }

  /// Renames a file or folder.
  Future<RenamedResource> rename({required String id, required String name}) {
    final trimmed = _checkName(name);
    return _call(() async {
      final response = await _dio.patch<dynamic>(
        '/api/v1/resources/${Uri.encodeComponent(id)}/name',
        data: {'name': trimmed},
      );
      return RenamedResource.fromJson(envelopeDataMap(response));
    });
  }

  /// Moves a file or folder. A null [parentFolderId] moves it to the root.
  Future<MovedResource> move({required String id, String? parentFolderId}) {
    return _call(() async {
      final response = await _dio.patch<dynamic>(
        '/api/v1/resources/${Uri.encodeComponent(id)}/parent',
        data: {'parentFolderId': parentFolderId},
      );
      return MovedResource.fromJson(envelopeDataMap(response));
    });
  }

  static String _checkName(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty || trimmed.length > maxNameLength) {
      throw ArgumentError.value(
        name,
        'name',
        'Must be 1 to $maxNameLength characters after trimming.',
      );
    }
    return trimmed;
  }

  Future<T> _call<T>(Future<T> Function() request) async {
    try {
      return await request();
    } on DioException catch (error) {
      throw apiExceptionFromDio(error);
    } on FormatException catch (error) {
      throw ApiException(
        message: 'The server sent invalid file data.',
        cause: error,
      );
    }
  }
}

ResourceType _parseType(Object? value) => switch (value) {
  'FOLDER' => ResourceType.folder,
  'FILE' => ResourceType.file,
  _ => throw FormatException('Unknown resource type: $value'),
};
