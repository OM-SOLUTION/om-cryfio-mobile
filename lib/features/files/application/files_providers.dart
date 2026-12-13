import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:om_cryfio/core/network/authenticated_api_providers.dart';
import 'package:om_cryfio/features/files/application/download_service.dart';
import 'package:om_cryfio/features/files/data/azure_blob_downloader.dart';
import 'package:om_cryfio/features/files/data/files_api.dart';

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
  );
});
final recycleBinPageProvider = FutureProvider.family<RecycleBinPage, int>((
  ref,
  page,
) {
  return ref.watch(filesApiProvider).listRecycleBin(page: page);
});
