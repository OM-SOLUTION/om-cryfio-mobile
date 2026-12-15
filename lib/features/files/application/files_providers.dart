import 'dart:isolate';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:om_cryfio/core/network/authenticated_api_providers.dart';
import 'package:om_cryfio/features/files/application/download_service.dart';
import 'package:om_cryfio/features/files/data/azure_blob_downloader.dart';
import 'package:om_cryfio/features/files/data/files_api.dart';
import 'package:om_cryfio/features/files/data/files_repository.dart';
import 'package:om_cryfio/features/files/data/resources_providers.dart';
import 'package:om_cryfio/features/files/domain/file_item.dart';

final filesApiProvider = Provider<FilesApi>((ref) {
  return FilesApi(ref.watch(authenticatedApiClientProvider));
});

final azureBlobDownloadProvider = Provider<AzureBlobDownloader>((ref) {
  return AzureBlobDownloader();
});
final downloadServiceProvider = Provider<DownloadService>((ref) {
  return DownloadService(
    api: ref.watch(filesApiProvider),
    azure: ref.watch(azureBlobDownloadProvider),
    // Decrypting a big file takes a while: do it in another isolate.
    decryptWith: (encrypted, envelope, identity) => Isolate.run(
      () => DownloadService.decryptBlob(encrypted, envelope, identity),
    ),
  );
});
final recycleBinPageProvider = FutureProvider.family<RecycleBinPage, int>((
  ref,
  page,
) {
  return ref.watch(filesApiProvider).listRecycleBin(page: page);
});

/// Everything in the Recycle Bin, read page by page to the end (up to 50 pages
/// of 100). Refresh it with `ref.invalidate(recycleBinItemsProvider)` after a
/// file is moved in or out.
final recycleBinItemsProvider = FutureProvider.autoDispose<List<RecycledFile>>((
  ref,
) async {
  final api = ref.watch(filesApiProvider);
  final items = <RecycledFile>[];
  for (var page = 0; page < 50; page++) {
    final result = await api.listRecycleBin(
      page: page,
      size: FilesApi.maxPageSize,
    );
    items.addAll(result.items);
    if (!result.hasNext) break;
  }
  return items;
});

/// Where the Files screens get their items. Tests override this with a
/// repository over sample data.
final filesRepositoryProvider = Provider<FilesRepository>(
  (ref) => ApiFilesRepository(ref.watch(resourceApiProvider)),
);

/// What is in a folder: the argument is the folder's id, or null for the top
/// level. Refresh it with `ref.invalidate(folderItemsProvider(id))`.
final folderItemsProvider = FutureProvider.autoDispose
    .family<List<FileItem>, String?>(
      (ref, folderId) =>
          ref.watch(filesRepositoryProvider).list(parentFolderId: folderId),
    );
