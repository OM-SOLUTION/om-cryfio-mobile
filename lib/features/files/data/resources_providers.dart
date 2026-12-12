import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:om_cryfio/core/network/authenticated_api_providers.dart';
import 'package:om_cryfio/features/files/data/resources_api.dart';

final resourceApiProvider = Provider<ResourcesApi>((ref) {
  return ResourcesApi(ref.watch(authenticatedApiClientProvider));
});
/// One page of a folder. A null `folderId` is the root.
///
/// After a create, rename or move, call `ref.invalidate(folderPageProvider)` so every open folder loads again.
final folderPageProvider = FutureProvider.family<ResourcePage,({String? folderId,int page})>((ref,key){
  return ref.watch(resourceApiProvider).listFolder(parentFolderId: key.folderId,page: key.page);
});