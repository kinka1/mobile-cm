import 'package:calon_mantoe/features/sync/application/sync_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Refreshes the calling provider whenever sync changed local data (results
/// applied, an entry retried or ignored), so views and reprints show final
/// order numbers and current sync markers. It only listens; it never
/// triggers a sync.
///
/// It refreshes rather than reloads: the provider keeps its value while it
/// reads again, so views do not flash a spinner and actions that read the
/// value (such as closing the cashier) still find it.
void watchSyncedData(Ref ref) {
  ref.listen(
    syncControllerProvider.select((status) => status.dataVersion),
    (_, _) => ref.invalidateSelf(),
  );
}
