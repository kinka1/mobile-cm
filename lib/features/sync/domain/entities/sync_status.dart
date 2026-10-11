import 'outbox_entry.dart';

class SyncCounts {
  const SyncCounts({
    required this.pending,
    required this.failed,
    required this.pendingByType,
  });

  final int pending;
  final int failed;
  final Map<SyncEntryType, int> pendingByType;
}
