import 'dart:async';

import 'package:calon_mantoe/core/database/database_providers.dart';
import 'package:calon_mantoe/core/debug/app_logger.dart';
import 'package:calon_mantoe/core/network/network_providers.dart';
import 'package:calon_mantoe/features/auth/application/auth_providers.dart';
import 'package:calon_mantoe/features/auth/domain/entities/auth_state.dart';
import 'package:calon_mantoe/features/cashier/application/menu_providers.dart';
import 'package:calon_mantoe/features/sync/application/sync_engine.dart';
import 'package:calon_mantoe/features/sync/data/api_sync_repository.dart';
import 'package:calon_mantoe/features/sync/data/sqlite_outbox_repository.dart';
import 'package:calon_mantoe/features/sync/domain/entities/outbox_entry.dart';
import 'package:calon_mantoe/features/sync/domain/entities/sync_status.dart';
import 'package:calon_mantoe/features/sync/domain/repositories/outbox_repository.dart';
import 'package:calon_mantoe/features/sync/domain/repositories/sync_repository.dart';
import 'package:calon_mantoe/features/sync/domain/retry_backoff.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final outboxRepositoryProvider = Provider<OutboxRepository>((ref) {
  return SqliteOutboxRepository(ref.watch(localDatabaseProvider));
});

final syncRepositoryProvider = Provider<SyncRepository>((ref) {
  return ApiSyncRepository(
    ref.watch(apiClientProvider),
    now: ref.watch(clockProvider),
  );
});

final syncEngineProvider = Provider<SyncEngine>((ref) {
  return SyncEngine(
    outbox: ref.watch(outboxRepositoryProvider),
    remote: ref.watch(syncRepositoryProvider),
    now: ref.watch(clockProvider),
  );
});

final syncControllerProvider = NotifierProvider<SyncController, SyncStatus>(
  SyncController.new,
);

/// Result of the server check behind Cek & Sinkronkan.
class PingOutcome {
  const PingOutcome({required this.reachable, this.latency});

  final bool reachable;
  final Duration? latency;
}

int _storeIdOf(AsyncValue<AuthState> auth) {
  return auth.when(
    data: (auth) => auth.user?.currentStoreId ?? 1,
    error: (_, _) => 1,
    loading: () => 1,
  );
}

/// The signed-in account and its active store; the user is null when
/// nobody is signed in.
({int? userId, int storeId}) _accountOf(AsyncValue<AuthState> auth) {
  final user = auth.value?.isAuthenticated == true ? auth.value?.user : null;
  return (userId: user?.id, storeId: _storeIdOf(auth));
}

/// Decides when sync rounds run, keeps at most one running at a time, and
/// exposes the queue and network state of the active store.
///
/// The provider watches nothing, so this notifier lives as long as the app:
/// a rebuild would lose track of a round that is still running.
class SyncController extends Notifier<SyncStatus> {
  static const _pollInterval = Duration(seconds: 30);
  static const _slowFrom = Duration(seconds: 3);
  static const _retention = Duration(days: 7);
  static const _localFailure =
      'Antrian sinkron di perangkat tidak dapat diproses.';

  /// The rounds in progress, including a follow-up round; null when idle.
  Future<void>? _rounds;
  bool _triggeredDuringRound = false;

  /// Cek & Sinkronkan reached the server while the round was running.
  bool _serverReachedDuringRound = false;
  Timer? _timer;
  int _consecutiveFailures = 0;

  @override
  SyncStatus build() {
    ref.onDispose(_cancelTimer);
    ref.listen(authControllerProvider.select(_accountOf), (previous, next) {
      if (previous == next) return;
      if (previous?.userId != next.userId) _forgetAccount();
      unawaited(_syncIfPending());
    });
    unawaited(_syncIfPending());
    return const SyncStatus();
  }

  /// Starts a sync round, or joins the one in progress. Writers call it after
  /// they queue data. It never throws.
  Future<void> nudge() => _trigger();

  /// Cek & Sinkronkan: pings the server, refreshes the menu, then runs or
  /// joins a round. Returns within [timeout]; a round still running then
  /// continues in the background.
  Future<PingOutcome> syncNow({
    Duration timeout = const Duration(seconds: 10),
  }) async {
    var outcome = const PingOutcome(reachable: false);
    try {
      await _pingThenSync(
        onReachable: (reached) => outcome = reached,
      ).timeout(timeout);
    } on TimeoutException {
      AppLogger.info('SYNC', 'cek & sinkronkan melewati batas waktu');
    }
    return outcome;
  }

  /// Waits for a running round first, like [ignore].
  Future<void> retry(int entryId) async {
    await _roundsFinished();
    await ref.read(outboxRepositoryProvider).retry(entryId);
    _localDataChanged();
    await _loadCounts();
    unawaited(_startOrJoinRound());
  }

  /// Ignoring an entry can release a session close that waited for it.
  ///
  /// A stuck entry is still sent, so a running round may be sending it: the
  /// entry is only changed once that round has applied its results.
  Future<void> ignore(int entryId) async {
    await _roundsFinished();
    await ref.read(outboxRepositoryProvider).ignore(entryId);
    _localDataChanged();
    await _loadCounts();
    unawaited(_startOrJoinRound());
  }

  /// Reads the active store's queue counts into the state again.
  Future<void> refreshCounts() => _loadCounts();

  /// Entries that need the cashier's attention (rejected or stuck), for the
  /// active store.
  Future<List<OutboxEntry>> attention() {
    return ref.read(outboxRepositoryProvider).attention(storeId: _storeId);
  }

  void onResumed() => unawaited(nudge());

  int get _storeId => _storeIdOf(ref.read(authControllerProvider));

  bool get _signedIn =>
      _accountOf(ref.read(authControllerProvider)).userId != null;

  /// For a round in progress: stop sending once the cashier signed out.
  bool _stillSignedIn() => ref.mounted && _signedIn;

  /// What the last rounds learned belongs to the account that ran them, so
  /// another account starts clean. Nothing is sent while nobody is signed in.
  void _forgetAccount() {
    _cancelTimer();
    _consecutiveFailures = 0;
    if (ref.mounted) {
      state = state.copyWith(refused: false, clearLastError: true);
    }
  }

  DateTime _now() => ref.read(clockProvider)();

  Future<void> _syncIfPending() async {
    final counts = await _loadCounts();
    if (counts != null && _queued(counts) > 0) await _startOrJoinRound();
  }

  /// Everything still to send, other stores included. Stuck entries are
  /// sent too.
  int _queued(SyncCounts counts) =>
      counts.pending + counts.stuck + counts.otherStores;

  Future<void> _pingThenSync({
    required void Function(PingOutcome outcome) onReachable,
  }) async {
    final Duration latency;
    try {
      latency = await ref.read(syncRepositoryProvider).ping();
    } catch (error) {
      AppLogger.info('SYNC', 'server tidak terjangkau: $error');
      if (ref.mounted) state = state.copyWith(network: NetworkState.offline);
      return;
    }
    onReachable(PingOutcome(reachable: true, latency: latency));
    if (!ref.mounted) return;
    state = state.copyWith(network: _networkFor(latency), lastLatency: latency);
    unawaited(
      ref.read(menuRefreshControllerProvider.notifier).refreshQuietly(),
    );
    await _trigger(serverReached: true);
  }

  /// Completes when no round is running.
  Future<void> _roundsFinished() async {
    while (_rounds != null) {
      await _rounds;
    }
  }

  Future<void> _trigger({bool serverReached = false}) {
    unawaited(_loadCounts());
    return _startOrJoinRound(serverReached: serverReached);
  }

  /// Joining callers wait for the follow-up round their trigger causes.
  Future<void> _startOrJoinRound({bool serverReached = false}) {
    final running = _rounds;
    // Nothing new starts while nobody is signed in.
    if (!ref.mounted || !_signedIn) return running ?? Future.value();
    if (running != null) {
      _triggeredDuringRound = true;
      _serverReachedDuringRound |= serverReached;
      return running;
    }
    return _rounds = _runRounds(ignoreBackoff: serverReached);
  }

  /// Runs a round, then one follow-up round when a trigger arrived during it
  /// and data is still pending, so data written mid-round does not wait for
  /// the timer. After a failed round only Cek & Sinkronkan that reached the
  /// server gets a follow-up; for other triggers the backoff timer takes over.
  ///
  /// Rounds started or forced by Cek & Sinkronkan also send entries that are
  /// waiting in backoff.
  Future<void> _runRounds({required bool ignoreBackoff}) async {
    try {
      var ignore = ignoreBackoff;
      bool again;
      do {
        _triggeredDuringRound = false;
        _serverReachedDuringRound = false;
        final round = await _runRound(ignoreBackoff: ignore);
        again =
            ref.mounted &&
            _signedIn &&
            _triggeredDuringRound &&
            round.pending > 0 &&
            (!round.failed || _serverReachedDuringRound);
        ignore = _serverReachedDuringRound;
      } while (again);
    } finally {
      _rounds = null;
    }
  }

  /// Runs one engine round and applies its outcome.
  Future<({bool failed, int pending})> _runRound({
    required bool ignoreBackoff,
  }) async {
    _cancelTimer();
    state = state.copyWith(syncing: true);
    SyncRoundResult? result;
    try {
      result = await ref
          .read(syncEngineProvider)
          .run(
            storeId: _storeId,
            ignoreBackoff: ignoreBackoff,
            keepGoing: _stillSignedIn,
          );
    } catch (error) {
      AppLogger.error('SYNC', 'putaran sinkron gagal', error);
    }
    if (result != null &&
        !result.networkFailed &&
        !result.unauthorized &&
        _stillSignedIn()) {
      await _sendOtherStores(ignoreBackoff: ignoreBackoff);
    }
    if (!ref.mounted) return (failed: true, pending: 0);

    final failed = result == null || result.failureMessage != null;
    // A round with nothing to send cannot tell whether the server still
    // refuses this account, so a refusal and its reason stand.
    final keepRefusal = !failed && result.sent == 0 && state.refused;
    final applied = result != null && result.ok + result.rejected > 0;
    _consecutiveFailures = failed ? _consecutiveFailures + 1 : 0;
    if (result != null && !result.networkFailed) await _purgeOldSessions();
    final counts = await _loadCounts();
    if (!ref.mounted) return (failed: true, pending: 0);

    state = state.copyWith(
      syncing: false,
      network: result == null ? null : _networkAfter(result),
      lastLatency: result?.latency,
      lastSyncedAt: result != null && result.sent > 0 ? _now() : null,
      lastError: failed ? result?.failureMessage ?? _localFailure : null,
      clearLastError: !failed && !keepRefusal,
      refused: keepRefusal ? null : _refused(result),
      dataVersion: applied ? state.dataVersion + 1 : null,
    );
    final pending = counts == null
        ? state.pending + state.stuck + state.otherStores
        : _queued(counts);
    _scheduleNextRound(pending: pending, failed: failed);
    return (failed: failed, pending: pending);
  }

  /// Sends what other stores still have queued, e.g. from before the
  /// account's store changed. The status describes the active store, so
  /// their outcome only shows in the counts.
  Future<void> _sendOtherStores({required bool ignoreBackoff}) async {
    try {
      final others = await ref
          .read(outboxRepositoryProvider)
          .otherStoresToSend(storeId: _storeId);
      for (final storeId in others) {
        if (!_stillSignedIn()) return;
        final result = await ref
            .read(syncEngineProvider)
            .run(
              storeId: storeId,
              ignoreBackoff: ignoreBackoff,
              keepGoing: _stillSignedIn,
            );
        if (result.networkFailed || result.unauthorized) return;
      }
    } catch (error) {
      AppLogger.error('SYNC', 'gagal mengirim antrian toko lain', error);
    }
  }

  /// The server answered the whole request with a 4xx other than 401, 408
  /// and 429: it refuses this account's data, e.g. an account without an
  /// employee.
  bool _refused(SyncRoundResult? result) {
    final status = result?.failureStatus;
    return status != null &&
        status >= 400 &&
        status < 500 &&
        status != 401 &&
        status != 408 &&
        status != 429;
  }

  /// A round that sent nothing, or was refused for the login, says nothing
  /// about the network. When Cek & Sinkronkan reached the server during a
  /// round that then hit a network failure, the ping's state stands and the
  /// follow-up round decides.
  NetworkState _networkAfter(SyncRoundResult result) {
    if (result.unauthorized) return state.network;
    if (result.networkFailed) {
      return _serverReachedDuringRound ? state.network : NetworkState.offline;
    }
    final latency = result.latency;
    return latency == null ? state.network : _networkFor(latency);
  }

  NetworkState _networkFor(Duration latency) {
    return latency >= _slowFrom ? NetworkState.slow : NetworkState.online;
  }

  /// Tells the views of local data to read it again.
  void _localDataChanged() {
    if (ref.mounted) {
      state = state.copyWith(dataVersion: state.dataVersion + 1);
    }
  }

  void _scheduleNextRound({required int pending, required bool failed}) {
    _cancelTimer();
    if (pending == 0 || !_signedIn) return;
    final delay = failed ? retryBackoff(_consecutiveFailures) : _pollInterval;
    _timer = Timer(delay, () => unawaited(nudge()));
  }

  void _cancelTimer() {
    _timer?.cancel();
    _timer = null;
  }

  /// Reads the active store's queue counts into the state. Returns null when
  /// they could not be read.
  Future<SyncCounts?> _loadCounts() async {
    if (!ref.mounted) return null;
    try {
      final counts = await ref
          .read(outboxRepositoryProvider)
          .counts(storeId: _storeId);
      if (ref.mounted) {
        state = state.copyWith(
          pending: counts.pending,
          failed: counts.failed,
          stuck: counts.stuck,
          otherStores: counts.otherStores,
          pendingByType: counts.pendingByType,
        );
      }
      return counts;
    } catch (error) {
      AppLogger.error('SYNC', 'gagal membaca jumlah antrian', error);
      return null;
    }
  }

  Future<void> _purgeOldSessions() async {
    try {
      final purged = await ref
          .read(outboxRepositoryProvider)
          .purgeSynced(olderThan: _now().subtract(_retention));
      if (purged > 0) {
        AppLogger.info('SYNC', 'hapus $purged sesi lama yang tersinkron');
      }
    } catch (error) {
      AppLogger.error('SYNC', 'gagal menghapus sesi lama', error);
    }
  }
}
