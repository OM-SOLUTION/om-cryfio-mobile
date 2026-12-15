import 'dart:isolate';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:om_cryfio/core/network/authenticated_api_providers.dart';
import 'package:om_cryfio/features/auth/application/identity_providers.dart';
import 'package:om_cryfio/features/auth/data/datasources/account_api.dart';
import 'package:om_cryfio/features/files/application/upload_service.dart';
import 'package:om_cryfio/features/files/data/azure_blob_uploader.dart';
import 'package:om_cryfio/features/files/data/uploads_api.dart';


final uploadsApiProviders = Provider<UploadsApi>((ref) {
  return UploadsApi(ref.watch(authenticatedApiClientProvider));
});
final azureBlobUploaderProvider = Provider<AzureBlobUploader>((ref){
  return AzureBlobUploader();
});
final uploadServiceProvider = Provider<UploadService>((ref) {
  return UploadService(
      api: ref.watch(uploadsApiProviders),
      azure: ref.watch(azureBlobUploaderProvider),
      // Encrypting a big file takes a while: do it in another isolate so the
      // screen keeps moving.
      encryptWith: (bytes, publicKey) => Isolate.run(
        () => UploadService.prepareUpload(bytes, publicKey),
      ),
  );
});
/// The signed-in account. Its `accountId` is the recipient of every upload's
/// file key.
final currentAccountProvider = FutureProvider<AccountInfo>((ref) {
  ref.watch(identityProvider);
  return ref.watch(accountApiProvider).getProfile();
});

