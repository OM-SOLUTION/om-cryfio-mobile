import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:om_cryfio/core/network/authenticated_api_providers.dart';
import 'package:om_cryfio/features/files/data/resources_api.dart';

final resourceApiProvider = Provider<ResourcesApi>((ref) {
  return ResourcesApi(ref.watch(authenticatedApiClientProvider));
});
