import '../entities/outbox_entry.dart';
import '../entities/sync_result.dart';
import '../entities/sync_status.dart';

abstract class OutboxRepository {
  /// Moves rows left `in_flight` by a crash back to `pending`.
  Future<void> resetInFlight();

  /// See `selectBatch` for [ignoreBackoff] and [exclude].
  Future<List<OutboxEntry>> nextBatch({
    required int storeId,
    required DateTime now,
    int limit = 20,
    bool ignoreBackoff = false,
    Set<int> exclude = const {},
  });

  Future<void> markInFlight(List<int> ids);

  /// Puts rows back to `pending` with backoff after the whole request failed.
  /// It does not count as an attempt.
  Future<void> releaseForRetry(List<int> ids, {required DateTime now});

  Future<void> applyResults(
    List<OutboxEntry> batch,
    List<SyncResult> results, {
    required DateTime now,
  });

  /// The queue of [storeId], and what the other stores still have to send.
  Future<SyncCounts> counts({required int storeId});

  /// Stores other than [storeId] that still have entries to send, in id
  /// order.
  Future<List<int>> otherStoresToSend({required int storeId});

  /// Entries that need the cashier's attention: rejected ones and stuck
  /// ones (see `OutboxEntry.isStuck`).
  Future<List<OutboxEntry>> attention({required int storeId});

  Future<void> retry(int id);

  Future<void> ignore(int id);

  /// Deletes fully synced, closed sessions older than [olderThan].
  /// Returns the number of sessions deleted.
  Future<int> purgeSynced({required DateTime olderThan});
}
