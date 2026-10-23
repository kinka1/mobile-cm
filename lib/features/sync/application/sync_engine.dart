import '../../../core/debug/app_logger.dart';
import '../../../core/network/api_exception.dart';
import '../domain/entities/sync_result.dart';
import '../domain/repositories/outbox_repository.dart';
import '../domain/repositories/sync_repository.dart';

class SyncRoundResult {
  const SyncRoundResult({
    this.sent = 0,
    this.ok = 0,
    this.rejected = 0,
    this.networkFailed = false,
    this.unauthorized = false,
    this.latency,
    this.failureMessage,
    this.failureStatus,
  });

  final int sent;
  final int ok;
  final int rejected;

  /// The server could not be reached or answered with a server-side error.
  final bool networkFailed;

  /// The server rejected the login token.
  final bool unauthorized;

  /// Duration of the last successful push, or null when nothing was sent.
  final Duration? latency;

  /// Why the round stopped on a whole-request failure; null otherwise.
  final String? failureMessage;

  /// HTTP status of that failure, or null when there was none.
  final int? failureStatus;
}

/// Runs one sync round: sends the outbox in FIFO batches until it is empty or
/// a whole request fails. It has no timers and does not guard concurrency.
///
/// A round sends each entry at most once. With `ignoreBackoff` it also sends
/// pending entries whose next attempt time has not come yet. It stops before
/// the next batch once `keepGoing` returns false, e.g. after a sign-out.
class SyncEngine {
  SyncEngine({required this.outbox, required this.remote, required this.now});

  static const _batchSize = 20;

  final OutboxRepository outbox;
  final SyncRepository remote;
  final DateTime Function() now;

  Future<SyncRoundResult> run({
    required int storeId,
    bool ignoreBackoff = false,
    bool Function()? keepGoing,
  }) async {
    await outbox.resetInFlight();

    var sent = 0;
    var ok = 0;
    var rejected = 0;
    Duration? latency;
    final sentIds = <int>{};

    while (keepGoing == null || keepGoing()) {
      final batch = await outbox.nextBatch(
        storeId: storeId,
        now: now(),
        limit: _batchSize,
        ignoreBackoff: ignoreBackoff,
        exclude: sentIds,
      );
      if (batch.isEmpty) break;

      final ids = [for (final entry in batch) entry.id];
      sentIds.addAll(ids);
      await outbox.markInFlight(ids);

      final List<SyncResult> results;
      final started = now();
      try {
        results = await remote.push(storeId: storeId, entries: batch);
      } catch (error) {
        await outbox.releaseForRetry(ids, now: now());
        final status = error is ApiException ? error.statusCode : null;
        final unauthorized = status == 401;
        // A 400-499 status other than 401/429 means the server answered, so it is
        // reachable. Everything else (no status, 5xx, 429, unparseable
        // responses) counts as a network problem.
        final serverReachable =
            error is ApiException &&
            status != null &&
            status >= 400 &&
            status < 500 &&
            status != 429;
        AppLogger.info('SYNC', 'stop: ${_reason(error)} batch=${batch.length}');
        return SyncRoundResult(
          sent: sent,
          ok: ok,
          rejected: rejected,
          networkFailed: !unauthorized && !serverReachable,
          unauthorized: unauthorized,
          latency: latency,
          failureMessage: error is ApiException
              ? error.message
              : 'Respons sinkron tidak valid.',
          failureStatus: status,
        );
      }
      latency = now().difference(started);

      await outbox.applyResults(batch, results, now: now());

      final batchOk = _count(results, SyncResultStatus.ok);
      final batchRejected = _count(results, SyncResultStatus.rejected);
      sent += batch.length;
      ok += batchOk;
      rejected += batchRejected;
      AppLogger.info(
        'SYNC',
        'batch size=${batch.length} ok=$batchOk rejected=$batchRejected '
            'retry=${batch.length - batchOk - batchRejected}',
      );

      if (batchOk == 0 && batchRejected == 0) {
        AppLogger.info('SYNC', 'stop: semua entri minta dikirim ulang');
        break;
      }
    }

    return SyncRoundResult(
      sent: sent,
      ok: ok,
      rejected: rejected,
      latency: latency,
    );
  }

  int _count(List<SyncResult> results, SyncResultStatus status) =>
      results.where((result) => result.status == status).length;

  String _reason(Object error) {
    if (error is ApiException) {
      return error.statusCode == null
          ? 'tidak terhubung'
          : 'http ${error.statusCode}';
    }
    return 'respons tidak terbaca (${error.runtimeType})';
  }
}
