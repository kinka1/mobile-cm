import 'package:calon_mantoe/features/sync/application/sync_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Rebuilds the calling provider whenever sync changed local data (results
/// applied, an entry retried or ignored), so views and reprints show final
/// order numbers and current sync markers. It only watches; it never
/// triggers a sync.
void watchSyncedData(Ref ref) {
  ref.watch(syncControllerProvider.select((status) => status.dataVersion));
}
