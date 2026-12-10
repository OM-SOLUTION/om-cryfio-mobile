import 'package:om_cryfio/features/files/data/datasources/files_api.dart';
import 'package:om_cryfio/features/files/domain/file_item.dart';
import 'package:om_cryfio/ui/file_activity.dart';
import 'package:om_cryfio/ui/file_kind.dart';
import 'package:om_cryfio/ui/storage_size.dart';

/// Where the Files screens get their items and make folders. The real one talks
/// to the backend; tests use one over sample data.
abstract interface class FilesRepository {
  /// Everything in a folder (the top level when [parentFolderId] is null).
  Future<List<FileItem>> list({String? parentFolderId});

  Future<FileItem> createFolder({required String name, String? parentFolderId});

  /// Gives the file or folder with [id] the new [name].
  Future<void> rename({required String id, required String name});
}

/// [FilesRepository] over the backend's files endpoints.
final class ApiFilesRepository implements FilesRepository {
  ApiFilesRepository(this._api);

  final FilesApi _api;

  // The backend answers a page at a time (100 at most). A folder is read to the
  // end, up to this many pages, so one huge folder cannot loop forever.
  static const _pageSize = 100;
  static const _maxPages = 50;

  @override
  Future<List<FileItem>> list({String? parentFolderId}) async {
    final items = <FileItem>[];
    for (var page = 0; page < _maxPages; page++) {
      final result = await _api.browse(
        parentFolderId: parentFolderId,
        page: page,
        size: _pageSize,
      );
      items.addAll(result.items.map(toItem));
      if (!result.hasNext) break;
    }
    return items;
  }

  @override
  Future<FileItem> createFolder({
    required String name,
    String? parentFolderId,
  }) async {
    final folder = await _api.createFolder(
      name: name,
      parentFolderId: parentFolderId,
    );
    return FileItem(
      id: folder.id,
      name: folder.name,
      kind: FileKind.folder,
      details: '',
      activity: FileActivity(FileActivityKind.created, DateTime.now()),
    );
  }

  @override
  Future<void> rename({required String id, required String name}) =>
      _api.renameResource(resourceId: id, name: name);

  /// How an entry from the backend looks on the Files screens. The backend
  /// gives no file count for a folder, no sharing and no activity log yet, so a
  /// folder has no details and the activity is worked out from the dates.
  static FileItem toItem(ResourceEntry entry) {
    final created = entry.createdAt?.toLocal();
    final updated = (entry.updatedAt ?? entry.createdAt)?.toLocal();
    final edited =
        created != null &&
        updated != null &&
        updated.difference(created).inSeconds > 2;

    return FileItem(
      id: entry.id,
      name: entry.name,
      kind: entry.isFolder ? FileKind.folder : fileKindForName(entry.name),
      details: entry.isFolder
          ? ''
          : formatStorageSize(entry.plaintextSizeBytes ?? 0),
      activity: updated == null
          ? null
          : FileActivity(
              entry.isFolder
                  ? (edited
                        ? FileActivityKind.edited
                        : FileActivityKind.created)
                  : (edited
                        ? FileActivityKind.edited
                        : FileActivityKind.uploaded),
              updated,
            ),
    );
  }
}
