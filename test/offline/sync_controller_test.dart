import 'dart:async';

import 'package:calon_mantoe/core/database/database_providers.dart';
import 'package:calon_mantoe/core/network/api_exception.dart';
import 'package:calon_mantoe/features/auth/application/auth_providers.dart';
import 'package:calon_mantoe/features/auth/domain/entities/auth_state.dart';
import 'package:calon_mantoe/features/auth/domain/entities/auth_user.dart';
import 'package:calon_mantoe/features/cashier/application/cart_providers.dart';
import 'package:calon_mantoe/features/cashier/application/cashier_session_providers.dart';
import 'package:calon_mantoe/features/cashier/application/menu_cache_refresher.dart';
import 'package:calon_mantoe/features/cashier/application/menu_providers.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cashier_session.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_order.dart';
import 'package:calon_mantoe/features/cashier/domain/repositories/cashier_session_repository.dart';
import 'package:calon_mantoe/features/cashier/domain/repositories/order_repository.dart';
import 'package:calon_mantoe/features/sync/application/pending_sync_guard.dart';
import 'package:calon_mantoe/features/sync/application/sync_engine.dart';
import 'package:calon_mantoe/features/sync/application/sync_providers.dart';
import 'package:calon_mantoe/features/sync/domain/entities/outbox_entry.dart';
import 'package:calon_mantoe/features/sync/domain/entities/sync_status.dart';
import 'package:calon_mantoe/features/sync/domain/repositories/outbox_repository.dart';
import 'package:calon_mantoe/features/sync/domain/repositories/sync_repository.dart';
import 'package:calon_mantoe/features/sync/domain/retry_backoff.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final _now = DateTime.utc(2026, 10, 11, 8);
const _storeId = 4;
const _offline = 'Tidak dapat terhubung ke server POS.';

const _networkFailure = SyncRoundResult(
  networkFailed: true,
  failureMessage: _offline,
);

SyncRoundResult _delivered({int sent = 1, int latencyMs = 300}) {
  return SyncRoundResult(
    sent: sent,
    ok: sent,
    latency: Duration(milliseconds: latencyMs),
  );
}

AuthState _signedInAt(int storeId, {int userId = 1}) {
  return AuthState.authenticated(
    user: AuthUser(
      id: userId,
      name: 'Kasir Test',
      username: 'operator',
      employeeId: 3,
      currentStoreId: storeId,
    ),
    token: 'test-token',
  );
}

class _FakeAuthController extends AuthController {
  @override
  Future<AuthState> build() async => _signedInAt(_storeId);

  void moveToStore(int storeId) => state = AsyncData(_signedInAt(storeId));

  void signOut() => state = const AsyncData(AuthState.unauthenticated());

  void signIn({int userId = 1}) =>
      state = AsyncData(_signedInAt(_storeId, userId: userId));
}

class _FakeOutbox implements OutboxRepository {
  int pending = 0;
  int failed = 0;
  int stuck = 0;
  int otherStores = 0;
  List<int> otherStoreIds = const [];
  Map<SyncEntryType, int> pendingByType = const {};
  List<OutboxEntry> attentionEntries = const [];
  final countedStores = <int>[];
  final purgeCutoffs = <DateTime>[];
  final retried = <int>[];
  final ignored = <int>[];

  @override
  Future<SyncCounts> counts({required int storeId}) async {
    countedStores.add(storeId);
    return SyncCounts(
      pending: pending,
      failed: failed,
      stuck: stuck,
      otherStores: otherStores,
      pendingByType: pendingByType,
    );
  }

  @override
  Future<List<int>> otherStoresToSend({required int storeId}) async {
    return otherStoreIds.where((id) => id != storeId).toList();
  }

  @override
  Future<int> purgeSynced({required DateTime olderThan}) async {
    purgeCutoffs.add(olderThan);
    return 0;
  }

  @override
  Future<List<OutboxEntry>> attention({required int storeId}) async {
    return attentionEntries.where((e) => e.storeId == storeId).toList();
  }

  @override
  Future<void> retry(int id) async {
    retried.add(id);
    pending++;
    failed--;
  }

  @override
  Future<void> ignore(int id) async {
    ignored.add(id);
    failed--;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeEngine implements SyncEngine {
  Future<SyncRoundResult> Function(int call) onRun = (_) async =>
      const SyncRoundResult();
  final stores = <int>[];
  final ignoredBackoff = <bool>[];
  bool Function()? lastKeepGoing;
  int _running = 0;
  int maxRunning = 0;

  int get calls => stores.length;

  @override
  Future<SyncRoundResult> run({
    required int storeId,
    bool ignoreBackoff = false,
    bool Function()? keepGoing,
  }) async {
    stores.add(storeId);
    lastKeepGoing = keepGoing;
    ignoredBackoff.add(ignoreBackoff);
    _running++;
    if (_running > maxRunning) maxRunning = _running;
    try {
      return await onRun(stores.length);
    } finally {
      _running--;
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeRemote implements SyncRepository {
  Future<Duration> Function() onPing = () async =>
      const Duration(milliseconds: 420);
  int pings = 0;

  @override
  Future<Duration> ping() {
    pings++;
    return onPing();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeMenuRefresher implements MenuCacheRefresher {
  final refreshed = <int>[];

  @override
  Future<void> refresh(int storeId) async => refreshed.add(storeId);

  @override
  Future<void> ensureFilled(int storeId) async {}

  @override
  Future<MenuChange> refreshIfChanged(int storeId) async =>
      MenuChange.unchanged;
}

/// Counts how often the order list is read.
class _CountingOrders implements OrderRepository {
  int reads = 0;

  @override
  Future<List<PosOrder>> getOrders({required int storeId}) async {
    reads++;
    return const [];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Counts how often the session list is read.
class _CountingSessions implements CashierSessionRepository {
  int reads = 0;

  @override
  Future<List<CashierSession>> getSessions({
    required int storeId,
    String? status,
    int perPage = 100,
  }) async {
    reads++;
    return const [];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Has one open session. Reads after the first wait for [reread] when set.
class _OpenSession implements CashierSessionRepository {
  static const open = CashierSession(
    id: 7,
    storeId: _storeId,
    employeeId: 3,
    openingCash: 500000,
    status: 'open',
    openedAt: '2026-10-11T01:00:00.000Z',
  );

  Future<CashierSession?>? reread;
  int reads = 0;
  int? closedId;

  @override
  Future<CashierSession?> getCurrentSession({
    required int storeId,
    required int employeeId,
  }) {
    reads++;
    final pending = reread;
    return reads == 1 || pending == null ? Future.value(open) : pending;
  }

  @override
  Future<CashierSession> closeSession({
    required int sessionId,
    required double closingCash,
    String? closingNotes,
  }) async {
    closedId = sessionId;
    return CashierSession(
      id: sessionId,
      storeId: _storeId,
      employeeId: 3,
      openingCash: 500000,
      status: 'closed',
      openedAt: open.openedAt,
      closingCash: closingCash,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

OutboxEntry _entry(int id, {int storeId = _storeId}) {
  return OutboxEntry(
    id: id,
    type: SyncEntryType.order,
    entityLocalId: 'o$id',
    sessionLocalId: 's1',
    storeId: storeId,
    payload: const {},
    state: OutboxState.failed,
    attempts: 1,
    createdAt: _now,
    lastError: 'Produk tidak ditemukan.',
  );
}

void main() {
  late _FakeOutbox outbox;
  late _FakeEngine engine;
  late _FakeRemote remote;
  late _FakeMenuRefresher menu;

  setUp(() {
    outbox = _FakeOutbox();
    engine = _FakeEngine();
    remote = _FakeRemote();
    menu = _FakeMenuRefresher();
  });

  /// Builds the controller for an authenticated user of store [_storeId].
  /// Containers that may still hold a timer must be disposed by the caller.
  Future<ProviderContainer> startController({
    OrderRepository? orders,
    CashierSessionRepository? sessions,
  }) async {
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(_FakeAuthController.new),
        outboxRepositoryProvider.overrideWithValue(outbox),
        syncRepositoryProvider.overrideWithValue(remote),
        syncEngineProvider.overrideWithValue(engine),
        clockProvider.overrideWithValue(() => _now),
        menuCacheRefresherProvider.overrideWithValue(menu),
        if (orders != null) orderRepositoryProvider.overrideWithValue(orders),
        if (sessions != null)
          cashierSessionRepositoryProvider.overrideWithValue(sessions),
      ],
    );
    await container.read(authControllerProvider.future);
    container.read(syncControllerProvider);
    return container;
  }

  SyncController controllerOf(ProviderContainer container) =>
      container.read(syncControllerProvider.notifier);

  test('status labels name the network state and the queue', () {
    expect(
      const SyncStatus(network: NetworkState.online).label,
      'Online · tersinkron',
    );
    expect(
      const SyncStatus(network: NetworkState.online, pending: 3).label,
      'Online · 3 menunggu',
    );
    expect(
      const SyncStatus(network: NetworkState.slow, pending: 3).label,
      'Lambat · 3 menunggu',
    );
    expect(
      const SyncStatus(network: NetworkState.offline, pending: 12).label,
      'Offline · 12 menunggu',
    );
    expect(const SyncStatus().label, 'Tersinkron');
    expect(const SyncStatus(pending: 2).label, '2 menunggu');
  });

  test('stuck entries need attention and still block leaving', () {
    const status = SyncStatus(pending: 1, failed: 1, stuck: 2);
    expect(status.attention, 3);
    expect(
      pendingSyncBlocker(const SyncStatus(pending: 1, stuck: 2)),
      'Masih ada 3 data belum terkirim. Sinkronkan dulu.',
    );
  });

  test('rejected entries block leaving too', () {
    expect(
      pendingSyncBlocker(const SyncStatus(failed: 2)),
      'Masih ada 2 data belum terkirim. Sinkronkan dulu.',
    );
    expect(
      pendingSyncBlocker(const SyncStatus(pending: 1, failed: 1, stuck: 1)),
      'Masih ada 3 data belum terkirim. Sinkronkan dulu.',
    );
    expect(pendingSyncBlocker(const SyncStatus()), isNull);
  });

  test('stuck entries reach the status and are still sent', () async {
    outbox
      ..failed = 1
      ..stuck = 2;
    engine.onRun = (_) async => const SyncRoundResult(sent: 2);
    final container = await startController();
    addTearDown(container.dispose);
    await pumpEventQueue();

    final status = container.read(syncControllerProvider);
    expect(status.pending, 0);
    expect(status.stuck, 2);
    expect(status.attention, 3);
    expect(engine.calls, 1);
  });

  test('dataVersion grows only when results were applied', () async {
    final container = await startController();
    addTearDown(container.dispose);
    final controller = controllerOf(container);
    int version() => container.read(syncControllerProvider).dataVersion;
    expect(version(), 0);

    engine.onRun = (_) async => _delivered();
    await controller.nudge();
    expect(version(), 1);

    engine.onRun = (_) async => _networkFailure;
    await controller.nudge();
    expect(version(), 1);

    // Every entry answered with retry: nothing changed locally.
    engine.onRun = (_) async => const SyncRoundResult(sent: 2);
    await controller.nudge();
    expect(version(), 1);

    engine.onRun = (_) async => const SyncRoundResult(sent: 1, rejected: 1);
    await controller.nudge();
    expect(version(), 2);

    engine.onRun = (_) async => throw StateError('database is locked');
    await controller.nudge();
    expect(version(), 2);

    outbox.failed = 2;
    await controller.retry(7);
    expect(version(), 3);
    await controller.ignore(8);
    expect(version(), 4);
  });

  test('a round with applied results re-reads cashier data', () async {
    final orders = _CountingOrders();
    final sessions = _CountingSessions();
    final container = await startController(orders: orders, sessions: sessions);
    addTearDown(container.dispose);
    container.listen(posOrdersProvider, (_, _) {});
    container.listen(cashierSessionsProvider, (_, _) {});
    await container.read(posOrdersProvider.future);
    await container.read(cashierSessionsProvider.future);
    expect(orders.reads, 1);
    expect(sessions.reads, 1);

    engine.onRun = (_) async => _networkFailure;
    await controllerOf(container).nudge();
    await container.read(posOrdersProvider.future);
    expect(orders.reads, 1);

    engine.onRun = (_) async => _delivered();
    await controllerOf(container).nudge();
    await container.read(posOrdersProvider.future);
    await container.read(cashierSessionsProvider.future);
    expect(orders.reads, 2);
    expect(sessions.reads, 2);
  });

  test('the cashier closes while a sync re-reads the session', () async {
    final sessions = _OpenSession();
    final container = await startController(sessions: sessions);
    addTearDown(container.dispose);
    container.listen(currentCashierSessionProvider, (_, _) {});
    await container.read(currentCashierSessionProvider.future);

    final reread = Completer<CashierSession?>();
    sessions.reread = reread.future;
    engine.onRun = (_) async => _delivered();
    await controllerOf(container).nudge();

    // The view keeps the session while it is read again: no spinner.
    final current = container.read(currentCashierSessionProvider);
    expect(sessions.reads, 2);
    expect(current.isLoading, isTrue);
    expect(
      current.when(
        data: (session) => session?.id,
        error: (_, _) => null,
        loading: () => null,
      ),
      7,
    );

    await container
        .read(currentCashierSessionProvider.notifier)
        .closeSession(closingCash: 500000);

    expect(sessions.closedId, 7);
    reread.complete(null);
  });

  test('Abaikan and Coba Lagi wait for the round that is sending', () async {
    final container = await startController();
    addTearDown(container.dispose);
    final controller = controllerOf(container);
    final round = Completer<SyncRoundResult>();
    engine.onRun = (_) => round.future;
    outbox.failed = 2;

    final sending = controller.nudge();
    expect(engine.calls, 1);
    final ignoring = controller.ignore(8);
    final retrying = controller.retry(9);
    await Future<void>.delayed(Duration.zero);

    // The entries may be in that round: leave them until it has finished.
    expect(outbox.ignored, isEmpty);
    expect(outbox.retried, isEmpty);

    round.complete(_delivered());
    await Future.wait([sending, ignoring, retrying]);
    expect(outbox.ignored, [8]);
    expect(outbox.retried, [9]);
  });

  test('a round also sends what other stores still have queued', () async {
    outbox
      ..otherStores = 2
      ..otherStoreIds = [9];
    engine.onRun = (_) async => _delivered();
    final container = await startController();
    addTearDown(container.dispose);
    await pumpEventQueue();

    expect(engine.stores, [_storeId, 9]);
    final status = container.read(syncControllerProvider);
    expect(status.otherStores, 2);
    expect(status.label, 'Online · 2 menunggu');
  });

  test('other stores wait while the network is down', () async {
    outbox.otherStoreIds = [9];
    final container = await startController();
    addTearDown(container.dispose);
    engine.onRun = (_) async => _networkFailure;

    await controllerOf(container).nudge();

    expect(engine.stores, [_storeId]);
  });

  test('a refused round lets the cashier leave, with a notice', () async {
    outbox.pending = 2;
    final container = await startController();
    addTearDown(container.dispose);
    final controller = controllerOf(container);
    SyncStatus status() => container.read(syncControllerProvider);

    engine.onRun = (_) async => const SyncRoundResult(
      failureMessage: 'user belum terhubung ke employee',
      failureStatus: 422,
    );
    await controller.nudge();

    expect(status().refused, isTrue);
    expect(pendingSyncBlocker(status()), isNull);
    expect(
      refusedSyncNotice(status()),
      'Server menolak data dari akun ini: user belum terhubung ke employee. '
      '2 data tetap tersimpan di tablet dan dikirim setelah kasir lain masuk.',
    );

    engine.onRun = (_) async => _delivered();
    await controller.nudge();
    expect(status().refused, isFalse);
    expect(refusedSyncNotice(status()), isNull);
    expect(pendingSyncBlocker(status()), isNotNull);
  });

  test(
    'a round with nothing to send keeps what the last one learned',
    () async {
      outbox.pending = 2;
      final container = await startController();
      addTearDown(container.dispose);
      final controller = controllerOf(container);
      SyncStatus status() => container.read(syncControllerProvider);
      engine.onRun = (_) async => const SyncRoundResult(
        failureMessage: 'user belum terhubung ke employee',
        failureStatus: 422,
      );
      await controller.nudge();
      expect(status().refused, isTrue);

      // Everything waits out its backoff, e.g. right after the app resumes.
      engine.onRun = (_) async => const SyncRoundResult();
      await controller.nudge();

      expect(status().refused, isTrue);
      expect(status().lastError, 'user belum terhubung ke employee');
      expect(pendingSyncBlocker(status()), isNull);
    },
  );

  test('nothing is sent while signed out; signing in syncs again', () async {
    outbox.pending = 1;
    final container = await startController();
    addTearDown(container.dispose);
    await pumpEventQueue();
    final auth =
        container.read(authControllerProvider.notifier) as _FakeAuthController;
    final calls = engine.calls;

    auth.signOut();
    await pumpEventQueue();
    await controllerOf(container).nudge();
    expect(engine.calls, calls);

    auth.signIn();
    await pumpEventQueue();
    expect(engine.calls, calls + 1);
  });

  testWidgets('signing out mid-round sends nothing more', (tester) async {
    final round = Completer<SyncRoundResult>();
    engine.onRun = (_) => round.future;
    outbox
      ..pending = 3
      ..otherStores = 1
      ..otherStoreIds = [9];
    final container = await startController();
    await tester.pump();
    expect(engine.stores, [_storeId]);
    expect(engine.lastKeepGoing!(), isTrue);

    final auth =
        container.read(authControllerProvider.notifier) as _FakeAuthController;
    auth.signOut();
    await tester.pump();
    // The engine stops before its next batch.
    expect(engine.lastKeepGoing!(), isFalse);

    round.complete(_delivered());
    await tester.pump();
    await tester.pump(const Duration(minutes: 6));

    // No other store, no follow-up round, no timer.
    expect(engine.stores, [_storeId]);
    container.dispose();
  });

  test('another account does not inherit a refusal', () async {
    outbox.pending = 2;
    final container = await startController();
    addTearDown(container.dispose);
    final auth =
        container.read(authControllerProvider.notifier) as _FakeAuthController;
    engine.onRun = (_) async => const SyncRoundResult(
      failureMessage: 'user belum terhubung ke employee',
      failureStatus: 422,
    );
    await controllerOf(container).nudge();
    expect(container.read(syncControllerProvider).refused, isTrue);

    engine.onRun = (_) async => const SyncRoundResult();
    auth.signOut();
    auth.signIn(userId: 2);
    await pumpEventQueue();

    final status = container.read(syncControllerProvider);
    expect(status.refused, isFalse);
    expect(status.lastError, isNull);
    expect(pendingSyncBlocker(status), isNotNull);
  });

  testWidgets('closing reports the queue as it is after the sync attempt', (
    tester,
  ) async {
    final sessions = _OpenSession();
    final container = await startController(sessions: sessions);
    addTearDown(container.dispose);
    container.listen(currentCashierSessionProvider, (_, _) {});
    await container.read(currentCashierSessionProvider.future);
    outbox
      ..pending = 2
      ..otherStoreIds = [9];
    final otherStore = Completer<SyncRoundResult>();
    engine.onRun = (_) {
      if (engine.stores.last != _storeId) return otherStore.future;
      outbox.pending = 0;
      return Future.value(_delivered(sent: 2));
    };

    final closing = container
        .read(currentCashierSessionProvider.notifier)
        .closeSession(closingCash: 500000);
    // The other store is still sending when the 10 s budget runs out.
    await tester.pump(const Duration(seconds: 11));
    final outcome = await closing;

    expect(sessions.closedId, 7);
    expect(outcome.unsent, 0);
  });

  test('only a 4xx answer to the whole request counts as refused', () async {
    outbox.pending = 1;
    final container = await startController();
    addTearDown(container.dispose);
    final controller = controllerOf(container);

    for (final result in [
      _networkFailure,
      const SyncRoundResult(
        unauthorized: true,
        failureMessage: 'Sesi login tidak valid. Silakan login ulang.',
        failureStatus: 401,
      ),
      const SyncRoundResult(failureMessage: 'Timeout', failureStatus: 408),
      const SyncRoundResult(
        networkFailed: true,
        failureMessage: 'Terlalu banyak permintaan.',
        failureStatus: 429,
      ),
    ]) {
      engine.onRun = (_) async => result;
      await controller.nudge();
      expect(
        container.read(syncControllerProvider).refused,
        isFalse,
        reason: '${result.failureStatus}',
      );
    }
  });

  test('retry backoff grows to five minutes', () {
    expect(
      [for (var attempt = 1; attempt <= 5; attempt++) retryBackoff(attempt)],
      const [
        Duration(seconds: 30),
        Duration(minutes: 1),
        Duration(minutes: 2),
        Duration(minutes: 5),
        Duration(minutes: 5),
      ],
    );
  });

  test('concurrent triggers run a single round', () async {
    final round = Completer<SyncRoundResult>();
    engine.onRun = (_) => round.future;
    final container = await startController();
    addTearDown(container.dispose);
    final controller = controllerOf(container);

    final first = controller.nudge();
    final second = controller.nudge();
    final check = controller.syncNow();
    await pumpEventQueue();

    expect(engine.calls, 1);
    expect(container.read(syncControllerProvider).syncing, isTrue);

    round.complete(_delivered(sent: 2));
    await Future.wait([first, second]);
    final outcome = await check;

    expect(engine.calls, 1);
    expect(engine.maxRunning, 1);
    expect(outcome.reachable, isTrue);
    expect(container.read(syncControllerProvider).syncing, isFalse);
  });

  test('a write during a round runs exactly one follow-up round', () async {
    final rounds = [Completer<SyncRoundResult>(), Completer<SyncRoundResult>()];
    engine.onRun = (call) => rounds[call - 1].future;
    final container = await startController();
    addTearDown(container.dispose);
    final controller = controllerOf(container);

    final first = controller.nudge();
    await pumpEventQueue();
    outbox.pending = 1;
    unawaited(controller.nudge());
    unawaited(controller.nudge());
    await pumpEventQueue();

    expect(engine.calls, 1);
    expect(container.read(syncControllerProvider).pending, 1);

    rounds[0].complete(_delivered(sent: 3));
    await pumpEventQueue();
    expect(engine.calls, 2);
    expect(engine.maxRunning, 1);

    outbox.pending = 0;
    rounds[1].complete(_delivered());
    await first;

    expect(engine.calls, 2);
    expect(container.read(syncControllerProvider).pending, 0);
  });

  test(
    'a nudge during a failing round leaves the retry to the backoff',
    () async {
      final round = Completer<SyncRoundResult>();
      engine.onRun = (_) => round.future;
      final container = await startController();
      addTearDown(container.dispose);
      final controller = controllerOf(container);

      final first = controller.nudge();
      await pumpEventQueue();
      outbox.pending = 2;
      unawaited(controller.nudge());
      round.complete(_networkFailure);
      await first;

      expect(engine.calls, 1);
      expect(
        container.read(syncControllerProvider).network,
        NetworkState.offline,
      );
    },
  );

  testWidgets(
    'Cek & Sinkronkan during a failing round runs one follow-up round',
    (tester) async {
      final rounds = [
        Completer<SyncRoundResult>(),
        Completer<SyncRoundResult>(),
      ];
      engine.onRun = (call) => rounds[call - 1].future;
      final container = await startController();
      final controller = controllerOf(container);
      unawaited(controller.nudge());
      await tester.pump();
      outbox.pending = 2;

      PingOutcome? outcome;
      unawaited(
        controller
            .syncNow(timeout: const Duration(seconds: 10))
            .then((value) => outcome = value),
      );
      await tester.pump();
      expect(
        container.read(syncControllerProvider).network,
        NetworkState.online,
      );

      rounds[0].complete(_networkFailure);
      await tester.pump();
      expect(engine.calls, 2);
      expect(engine.maxRunning, 1);
      expect(engine.ignoredBackoff, [false, true]);
      expect(outcome, isNull);

      await tester.pump(const Duration(seconds: 10));
      expect(outcome?.reachable, isTrue);
      expect(container.read(syncControllerProvider).syncing, isTrue);

      rounds[1].complete(_delivered(latencyMs: 3500));
      await tester.pump();
      final status = container.read(syncControllerProvider);
      expect(engine.calls, 2);
      expect(status.network, NetworkState.slow);
      expect(status.lastError, isNull);

      container.dispose();
    },
  );

  /// Holds a round, lets Cek & Sinkronkan reach the server and join it, fails
  /// the held round, then finishes the follow-up round with [followUp].
  Future<SyncStatus> statusAfterFollowUp(SyncRoundResult followUp) async {
    final held = Completer<SyncRoundResult>();
    engine.onRun = (call) async => call == 1 ? held.future : followUp;
    final container = await startController();
    addTearDown(container.dispose);
    final controller = controllerOf(container);

    final first = controller.nudge();
    await pumpEventQueue();
    outbox.pending = 2;
    final check = controller.syncNow();
    await pumpEventQueue();
    held.complete(_networkFailure);
    await Future.wait([first, check]);

    expect(engine.calls, 2);
    return container.read(syncControllerProvider);
  }

  test(
    'a follow-up that sends nothing keeps the reachable ping state',
    () async {
      final status = await statusAfterFollowUp(const SyncRoundResult());

      expect(status.network, NetworkState.online);
      expect(status.lastError, isNull);
    },
  );

  test('a follow-up that fails again shows offline', () async {
    final status = await statusAfterFollowUp(_networkFailure);

    expect(status.network, NetworkState.offline);
    expect(status.lastError, _offline);
  });

  testWidgets(
    'status turns offline after a network failure and retries later',
    (tester) async {
      outbox.pending = 3;
      engine.onRun = (_) async => _networkFailure;
      final container = await startController();
      await tester.pump();

      final status = container.read(syncControllerProvider);
      expect(engine.calls, 1);
      expect(engine.stores, [_storeId]);
      expect(status.network, NetworkState.offline);
      expect(status.label, 'Offline · 3 menunggu');
      expect(status.lastError, _offline);
      expect(outbox.purgeCutoffs, isEmpty);

      await tester.pump(const Duration(seconds: 29));
      expect(engine.calls, 1);
      await tester.pump(const Duration(seconds: 1));
      expect(engine.calls, 2);

      container.dispose();
    },
  );

  testWidgets('failed rounds back off and a good round polls every 30 s', (
    tester,
  ) async {
    outbox.pending = 2;
    var failuresLeft = 2;
    engine.onRun = (_) async =>
        failuresLeft-- > 0 ? _networkFailure : _delivered();
    final container = await startController();
    await tester.pump();
    expect(engine.calls, 1);

    await tester.pump(const Duration(seconds: 30));
    expect(engine.calls, 2);

    await tester.pump(const Duration(seconds: 59));
    expect(engine.calls, 2);
    await tester.pump(const Duration(seconds: 1));
    expect(engine.calls, 3);
    final status = container.read(syncControllerProvider);
    expect(status.network, NetworkState.online);
    expect(status.lastError, isNull);
    expect(status.lastSyncedAt, _now);

    await tester.pump(const Duration(seconds: 30));
    expect(engine.calls, 4);

    outbox.pending = 0;
    await tester.pump(const Duration(seconds: 30));
    expect(engine.calls, 5);
    await tester.pump(const Duration(minutes: 10));
    expect(engine.calls, 5);
    expect(engine.ignoredBackoff, everyElement(isFalse));

    container.dispose();
  });

  testWidgets('an empty queue at startup runs no round', (tester) async {
    final container = await startController();
    await tester.pump(const Duration(minutes: 10));

    expect(engine.calls, 0);
    expect(outbox.countedStores, [_storeId]);
    expect(container.read(syncControllerProvider).label, 'Tersinkron');

    container.dispose();
  });

  test('switching store loads and syncs that store queue', () async {
    engine.onRun = (_) async => _delivered();
    final container = await startController();
    addTearDown(container.dispose);
    await pumpEventQueue();
    expect(engine.calls, 0);

    outbox.pending = 2;
    (container.read(authControllerProvider.notifier) as _FakeAuthController)
        .moveToStore(5);
    await pumpEventQueue();

    expect(outbox.countedStores.last, 5);
    expect(engine.stores, [5]);
    expect(container.read(syncControllerProvider).pending, 2);
  });

  test(
    'syncNow rounds ignore backoff, nudge and resume rounds do not',
    () async {
      engine.onRun = (_) async => _delivered();
      final container = await startController();
      addTearDown(container.dispose);
      final controller = controllerOf(container);

      await controller.nudge();
      await controller.syncNow();
      controller.onResumed();
      await pumpEventQueue();

      expect(engine.ignoredBackoff, [false, true, false]);
    },
  );

  test('slow responses show Lambat', () async {
    final container = await startController();
    addTearDown(container.dispose);
    final controller = controllerOf(container);

    engine.onRun = (_) async => _delivered(latencyMs: 420);
    await controller.nudge();
    expect(container.read(syncControllerProvider).network, NetworkState.online);
    expect(container.read(syncControllerProvider).label, 'Online · tersinkron');

    engine.onRun = (_) async => _delivered(latencyMs: 3500);
    outbox.pending = 2;
    await controller.nudge();

    final status = container.read(syncControllerProvider);
    expect(status.network, NetworkState.slow);
    expect(status.lastLatency, const Duration(milliseconds: 3500));
    expect(status.label, 'Lambat · 2 menunggu');
  });

  test('a round that sends nothing keeps the network state', () async {
    final container = await startController();
    addTearDown(container.dispose);
    final controller = controllerOf(container);

    engine.onRun = (_) async => _networkFailure;
    outbox.pending = 1;
    await controller.nudge();
    engine.onRun = (_) async => const SyncRoundResult();
    await controller.nudge();

    final status = container.read(syncControllerProvider);
    expect(status.network, NetworkState.offline);
    expect(status.lastError, isNull);
  });

  test('a rejected login keeps the network state', () async {
    final container = await startController();
    addTearDown(container.dispose);
    final controller = controllerOf(container);

    engine.onRun = (_) async => _delivered();
    await controller.nudge();
    engine.onRun = (_) async => const SyncRoundResult(
      unauthorized: true,
      failureMessage: 'Sesi login tidak valid. Silakan login ulang.',
      failureStatus: 401,
    );
    await controller.nudge();

    final status = container.read(syncControllerProvider);
    expect(status.network, NetworkState.online);
    expect(status.lastError, 'Sesi login tidak valid. Silakan login ulang.');
  });

  test('engine errors are logged and count as a failed round', () async {
    final logs = <String>[];
    final originalDebugPrint = debugPrint;
    debugPrint = (message, {wrapWidth}) => logs.add(message ?? '');
    addTearDown(() => debugPrint = originalDebugPrint);
    final container = await startController();
    addTearDown(container.dispose);
    final controller = controllerOf(container);

    engine.onRun = (_) async => _delivered();
    await controller.nudge();
    engine.onRun = (_) async => throw StateError('database is locked');
    outbox.pending = 1;
    await controller.nudge();

    final status = container.read(syncControllerProvider);
    expect(status.syncing, isFalse);
    expect(status.network, NetworkState.online);
    expect(
      status.lastError,
      'Antrian sinkron di perangkat tidak dapat diproses.',
    );
    expect(outbox.purgeCutoffs, hasLength(1));
    expect(
      logs.where((line) => line.startsWith('[ERROR][SYNC]')),
      contains(contains('database is locked')),
    );
  });

  test('syncNow reports an unreachable server', () async {
    remote.onPing = () async => throw const ApiException(_offline);
    final container = await startController();
    addTearDown(container.dispose);

    final outcome = await controllerOf(container).syncNow();

    expect(outcome.reachable, isFalse);
    expect(outcome.latency, isNull);
    expect(
      container.read(syncControllerProvider).network,
      NetworkState.offline,
    );
    expect(engine.calls, 0);
    expect(menu.refreshed, isEmpty);
  });

  test('syncNow measures the server, refreshes the menu and syncs', () async {
    engine.onRun = (_) async => _delivered(sent: 2, latencyMs: 380);
    final container = await startController();
    addTearDown(container.dispose);

    final outcome = await controllerOf(container).syncNow();

    expect(outcome.reachable, isTrue);
    expect(outcome.latency, const Duration(milliseconds: 420));
    expect(remote.pings, 1);
    expect(menu.refreshed, [_storeId]);
    expect(engine.stores, [_storeId]);
    final status = container.read(syncControllerProvider);
    expect(status.network, NetworkState.online);
    expect(status.lastSyncedAt, _now);
  });

  testWidgets('syncNow returns at the timeout and leaves the round running', (
    tester,
  ) async {
    final round = Completer<SyncRoundResult>();
    engine.onRun = (_) => round.future;
    final container = await startController();
    final controller = controllerOf(container);

    PingOutcome? outcome;
    unawaited(
      controller
          .syncNow(timeout: const Duration(seconds: 10))
          .then((value) => outcome = value),
    );
    await tester.pump(const Duration(seconds: 9));
    expect(outcome, isNull);
    await tester.pump(const Duration(seconds: 1));

    expect(outcome?.reachable, isTrue);
    expect(outcome?.latency, const Duration(milliseconds: 420));
    expect(engine.calls, 1);
    expect(container.read(syncControllerProvider).syncing, isTrue);

    final again = controller.syncNow(timeout: const Duration(seconds: 10));
    await tester.pump();
    expect(engine.calls, 1);

    round.complete(_delivered());
    await tester.pump();
    expect((await again).reachable, isTrue);
    expect(engine.calls, 1);
    expect(container.read(syncControllerProvider).syncing, isFalse);

    container.dispose();
  });

  test('successful round purges week-old synced sessions', () async {
    engine.onRun = (_) async => _delivered();
    final container = await startController();
    addTearDown(container.dispose);

    await controllerOf(container).nudge();

    expect(outbox.purgeCutoffs, [_now.subtract(const Duration(days: 7))]);
  });

  test('counts follow the queue after a nudge, retry and ignore', () async {
    final round = Completer<SyncRoundResult>();
    engine.onRun = (_) => round.future;
    outbox
      ..failed = 2
      ..attentionEntries = [_entry(7), _entry(8), _entry(9, storeId: 1)];
    final container = await startController();
    addTearDown(container.dispose);
    final controller = controllerOf(container);
    SyncStatus status() => container.read(syncControllerProvider);
    await pumpEventQueue();
    expect(status().failed, 2);

    outbox
      ..pending = 3
      ..pendingByType = const {
        SyncEntryType.order: 2,
        SyncEntryType.cashMovement: 1,
      };
    unawaited(controller.nudge());
    await pumpEventQueue();
    expect(status().syncing, isTrue);
    expect(status().pending, 3);
    expect(status().pendingByType, const {
      SyncEntryType.order: 2,
      SyncEntryType.cashMovement: 1,
    });

    expect((await controller.attention()).map((e) => e.id), [7, 8]);

    // Coba Lagi and Abaikan wait for the running round.
    round.complete(_delivered());
    await pumpEventQueue();

    await controller.retry(7);
    expect(outbox.retried, [7]);
    expect(status().pending, 4);
    expect(status().failed, 1);

    await controller.ignore(8);
    expect(outbox.ignored, [8]);
    expect(status().failed, 0);
  });
}
