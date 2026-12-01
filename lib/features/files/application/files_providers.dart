import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:om_cryfio/core/network/authenticated_api_providers.dart';
import 'package:om_cryfio/features/files/data/datasources/files_api.dart';
import 'package:om_cryfio/features/files/data/datasources/object_store_client.dart';
import 'package:om_cryfio/features/files/data/files_repository.dart';
import 'package:om_cryfio/features/files/data/services/file_transfer_service.dart';
import 'package:om_cryfio/features/files/domain/file_item.dart';

/// The files endpoints, called with the signed-in user's access token.
final filesApiProvider = Provider<FilesApi>(
  (ref) => FilesApi(ref.watch(authenticatedApiClientProvider)),
);

/// Where the Files screens get their items. Tests override this with a
/// repository over sample data.
final filesRepositoryProvider = Provider<FilesRepository>(
  (ref) => ApiFilesRepository(ref.watch(filesApiProvider)),
);

/// What is in a folder: the argument is the folder's id, or null for the top
/// level. Refresh it with `ref.invalidate(folderItemsProvider(id))`.
final folderItemsProvider = FutureProvider.autoDispose
    .family<List<FileItem>, String?>(
      (ref, folderId) =>
          ref.watch(filesRepositoryProvider).list(parentFolderId: folderId),
    );

/// Talks to the object store through pre-signed URLs. It has its own HTTP
/// client, never the one that carries the access token.
final objectStoreClientProvider = Provider<ObjectStoreClient>(
  (ref) => ObjectStoreClient(),
);

/// Encrypts, uploads, downloads and decrypts files.
final fileTransferServiceProvider = Provider<FileTransferService>(
  (ref) => FileTransferService(
    api: ref.watch(filesApiProvider),
    store: ref.watch(objectStoreClientProvider),
  ),
);
