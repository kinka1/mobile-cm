import '../entities/outbox_entry.dart';
import '../entities/sync_result.dart';

abstract class SyncRepository {
  /// Sends [entries] in order and returns one result per entry, in order.
  Future<List<SyncResult>> push({
    required int storeId,
    required List<OutboxEntry> entries,
  });

  /// Measures how long a light request to the server takes.
  Future<Duration> ping();
}
