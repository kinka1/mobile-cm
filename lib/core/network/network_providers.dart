import 'package:calon_mantoe/core/network/api_client.dart';
import 'package:calon_mantoe/core/storage/storage_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final apiClientProvider = Provider<ApiClient>((ref) {
  return ApiClient(tokenStorage: ref.watch(tokenStorageProvider));
});
