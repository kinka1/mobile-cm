import 'package:calon_mantoe/core/database/local_database.dart';
import 'package:calon_mantoe/core/network/api_exception.dart';
import 'package:calon_mantoe/features/cashier/data/local/local_cashier_session_repository.dart';
import 'package:calon_mantoe/features/cashier/data/local/local_order_repository.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cart_item.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/place_order_request.dart';
import 'package:calon_mantoe/features/sync/application/sync_engine.dart';
import 'package:calon_mantoe/features/sync/data/outbox_writer.dart';
import 'package:calon_mantoe/features/sync/data/sqlite_outbox_repository.dart';
import 'package:calon_mantoe/features/sync/domain/entities/outbox_entry.dart';
import 'package:calon_mantoe/features/sync/domain/entities/sync_result.dart';
import 'package:calon_mantoe/features/sync/domain/entities/sync_state.dart';
import 'package:calon_mantoe/features/sync/domain/repositories/sync_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_database.dart';

class _FakeSyncRepository implements SyncRepository {
  _FakeSyncRepository(this.onPush);

  final List<SyncResult> Function(List<OutboxEntry> entries) onPush;
  final List<List<String>> calls = [];

  @override
  Future<List<SyncResult>> push({
    required int storeId,
    required List<OutboxEntry> entries,
  }) async {
    calls.add(entries.map((e) => e.entityLocalId).toList());
    return onPush(entries);
  }

  @override
  Future<Duration> ping() async => Duration.zero;
}

SyncResult _ok(OutboxEntry e) =>
    SyncResult(localId: e.entityLocalId, status: SyncResultStatus.ok);

void main() {
  late LocalDatabase local;
  late SqliteOutboxRepository outbox;
  var clock = DateTime.utc(2026, 10, 11, 8);
  DateTime now() => clock;

  setUp(() async {
    clock = DateTime.utc(2026, 10, 11, 8);
    local = await openTestDatabase();
    outbox = SqliteOutboxRepository(local);
  });

  tearDown(() async => (await local.database).close());

  Future<void> enqueue(String id) async {
    final db = await local.database;
    await db.transaction((txn) async {
      await OutboxWriter.enqueue(
        txn,
        type: SyncEntryType.order,
        entityLocalId: id,
        sessionLocalId: 's1',
        storeId: 1,
        payload: {'id': id},
        now: now(),
      );
    });
  }

  Future<List<Map<String, Object?>>> rows() async {
    final db = await local.database;
    return db.query('outbox', orderBy: 'id');
  }

  SyncEngine engineFor(_FakeSyncRepository remote) =>
      SyncEngine(outbox: outbox, remote: remote, now: now);

  test('engine drains a 45-entry backlog in FIFO batches of 20', () async {
    for (var i = 0; i < 45; i++) {
      await enqueue('e${i.toString().padLeft(2, '0')}');
    }
    final remote = _FakeSyncRepository((entries) => entries.map(_ok).toList());

    final result = await engineFor(remote).run(storeId: 1);

    expect(remote.calls.map((c) => c.length), [20, 20, 5]);
    expect(remote.calls.expand((c) => c).toList(), [
      for (var i = 0; i < 45; i++) 'e${i.toString().padLeft(2, '0')}',
    ]);
    expect(result.sent, 45);
    expect(result.ok, 45);
    expect(result.rejected, 0);
    expect(result.networkFailed, isFalse);
    expect(result.unauthorized, isFalse);
    expect(result.latency, isNotNull);
    expect((await outbox.counts(storeId: 1)).pending, 0);
  });

  test('engine stops before the next batch once told to', () async {
    for (var i = 0; i < 25; i++) {
      await enqueue('e${i.toString().padLeft(2, '0')}');
    }
    final remote = _FakeSyncRepository((entries) => entries.map(_ok).toList());

    // E.g. the cashier signed out while the first batch was on its way.
    final result = await engineFor(
      remote,
    ).run(storeId: 1, keepGoing: () => remote.calls.isEmpty);

    expect(remote.calls.map((c) => c.length), [20]);
    expect(result.sent, 20);
    expect((await outbox.counts(storeId: 1)).pending, 5);
  });

  test('engine sends nothing when told to stop from the start', () async {
    await enqueue('a');
    final remote = _FakeSyncRepository((entries) => entries.map(_ok).toList());

    final result = await engineFor(
      remote,
    ).run(storeId: 1, keepGoing: () => false);

    expect(remote.calls, isEmpty);
    expect(result.sent, 0);
    expect((await rows()).single['state'], 'pending');
  });

  test('engine stops and releases the batch on network failure', () async {
    await enqueue('a');
    await enqueue('b');
    final remote = _FakeSyncRepository(
      (_) => throw const ApiException('Tidak dapat terhubung ke server POS.'),
    );

    final result = await engineFor(remote).run(storeId: 1);

    expect(result.networkFailed, isTrue);
    expect(result.unauthorized, isFalse);
    expect(result.sent, 0);
    expect(result.failureMessage, 'Tidak dapat terhubung ke server POS.');
    expect(result.failureStatus, isNull);
    expect(result.latency, isNull);
    final all = await rows();
    expect(all.map((r) => r['state']), ['pending', 'pending']);
    expect(all.map((r) => r['attempts']), [0, 0]);
    expect(all.map((r) => r['next_attempt_at']), everyElement(isNotNull));
  });

  test('engine treats 1xx-3xx, 5xx and 429 as network failure', () async {
    for (final code in [500, 503, 429, 302]) {
      final db = await local.database;
      await db.delete('outbox');
      await enqueue('a');
      final remote = _FakeSyncRepository(
        (_) => throw ApiException('x', statusCode: code),
      );
      final result = await engineFor(remote).run(storeId: 1);
      expect(result.networkFailed, isTrue, reason: '$code');
      expect(result.unauthorized, isFalse, reason: '$code');
    }
  });

  test('engine stops on 401 without dropping entries', () async {
    await enqueue('a');
    final remote = _FakeSyncRepository(
      (_) => throw const ApiException('Sesi', statusCode: 401),
    );

    final result = await engineFor(remote).run(storeId: 1);

    expect(result.unauthorized, isTrue);
    expect(result.failureStatus, 401);
    expect(result.failureMessage, 'Sesi');
    expect(result.networkFailed, isFalse);
    final all = await rows();
    expect(all, hasLength(1));
    expect(all.single['state'], 'pending');
    expect(all.single['attempts'], 0);
    expect(all.single['next_attempt_at'], isNotNull);
  });

  test('engine keeps entries pending on 4xx without network failure', () async {
    await enqueue('a');
    final remote = _FakeSyncRepository(
      (_) => throw const ApiException('Data tidak valid.', statusCode: 422),
    );

    final result = await engineFor(remote).run(storeId: 1);

    expect(result.failureStatus, 422);
    expect(result.failureMessage, 'Data tidak valid.');
    expect(result.networkFailed, isFalse);
    expect(result.unauthorized, isFalse);
    final all = await rows();
    expect(all.single['state'], 'pending');
    expect(all.single['attempts'], 0);
    expect(all.single['next_attempt_at'], isNotNull);
  });

  test('engine treats a non-ApiException error as network failure', () async {
    await enqueue('a');
    final remote = _FakeSyncRepository((_) => throw const FormatException('x'));

    final result = await engineFor(remote).run(storeId: 1);

    expect(result.networkFailed, isTrue);
    expect(result.failureMessage, 'Respons sinkron tidak valid.');
    expect(result.failureStatus, isNull);
    final all = await rows();
    expect(all.single['state'], 'pending');
    expect(all.single['attempts'], 0);
    expect(all.single['next_attempt_at'], isNotNull);
  });

  test('engine applies per-entry results', () async {
    await enqueue('a');
    await enqueue('b');
    await enqueue('c');
    final remote = _FakeSyncRepository(
      (entries) => [
        _ok(entries[0]),
        SyncResult(
          localId: entries[1].entityLocalId,
          status: SyncResultStatus.rejected,
          code: 'product_not_found',
          message: 'Produk tidak ditemukan.',
        ),
        SyncResult(
          localId: entries[2].entityLocalId,
          status: SyncResultStatus.retry,
          code: 'session_unknown',
        ),
      ],
    );

    final result = await engineFor(remote).run(storeId: 1);

    expect(remote.calls, hasLength(1));
    expect(result.sent, 3);
    expect(result.ok, 1);
    expect(result.rejected, 1);
    expect(result.networkFailed, isFalse);
    final counts = await outbox.counts(storeId: 1);
    expect(counts.failed, 1);
    expect(counts.pending, 1);
    expect(await outbox.attention(storeId: 1), hasLength(1));
  });

  test(
    'engine sends entries in backoff on request, each once per round',
    () async {
      await enqueue('a');
      await enqueue('b');
      await enqueue('c');
      final offline = _FakeSyncRepository(
        (_) => throw const ApiException('Tidak dapat terhubung ke server POS.'),
      );
      await engineFor(offline).run(storeId: 1);
      final remote = _FakeSyncRepository(
        (entries) => [
          for (final e in entries)
            e.entityLocalId == 'a'
                ? SyncResult(
                    localId: e.entityLocalId,
                    status: SyncResultStatus.retry,
                  )
                : _ok(e),
        ],
      );

      final waiting = await engineFor(remote).run(storeId: 1);
      expect(remote.calls, isEmpty);
      expect(waiting.sent, 0);

      final result = await engineFor(
        remote,
      ).run(storeId: 1, ignoreBackoff: true);

      expect(remote.calls, [
        ['a', 'b', 'c'],
      ]);
      expect(result.sent, 3);
      expect(result.ok, 2);
      expect(result.networkFailed, isFalse);
      expect((await outbox.counts(storeId: 1)).pending, 1);
    },
  );

  test('an ignored session open takes no new synced writes', () async {
    final sessions = LocalCashierSessionRepository(local, now);
    final orders = LocalOrderRepository(local, now);
    PlaceOrderRequest orderOn(int sessionId) => PlaceOrderRequest(
      storeId: 1,
      employeeId: 3,
      sessionId: sessionId,
      orderType: 'takeaway',
      paymentMethod: 'cash',
      discount: 0,
      amountPaid: 10000,
      items: [CartItem.custom(name: 'Teh', unitPrice: 10000, quantity: 1)],
    );
    const refusal =
        'Sesi kasir ini tidak disinkronkan. Tutup kasir lalu buka kasir baru.';
    Matcher refused() => throwsA(
      isA<ApiException>().having((e) => e.message, 'message', refusal),
    );

    // 1. The server rejects session X's open and the cashier ignores it.
    final x = await sessions.openSession(
      storeId: 1,
      employeeId: 3,
      openingCash: 100000,
    );
    final rejectAll = _FakeSyncRepository(
      (entries) => [
        for (final e in entries)
          SyncResult(
            localId: e.entityLocalId,
            status: SyncResultStatus.rejected,
            code: 'session_conflict',
            message: 'Masih ada sesi kasir lain yang terbuka.',
          ),
      ],
    );
    await engineFor(rejectAll).run(storeId: 1);
    final rejected = await outbox.attention(storeId: 1);
    expect(rejected.single.type, SyncEntryType.sessionOpen);
    await outbox.ignore(rejected.single.id);

    // 2. Session X takes no new orders or cash movements.
    await expectLater(orders.placeOrder(orderOn(x.id)), refused());
    await expectLater(
      sessions.addCashMovement(sessionId: x.id, type: 'cash_in', amount: 5000),
      refused(),
    );

    // 3. Closing X keeps the recap locally and queues nothing.
    final closed = await sessions.closeSession(
      sessionId: x.id,
      closingCash: 100000,
    );
    expect(closed.status, 'closed');
    expect(closed.syncState, SyncState.ignored);
    expect(await rows(), isEmpty);
    final db = await local.database;
    final xRow = (await db.query(
      'cashier_sessions',
      where: 'id = ?',
      whereArgs: [x.id],
    )).single;
    expect(xRow['expected_cash'], 100000);
    expect(xRow['cash_difference'], 0);
    expect(xRow['closed_at'], clock.toIso8601String());

    // 4. A new session Y opens and its order syncs.
    final y = await sessions.openSession(
      storeId: 1,
      employeeId: 3,
      openingCash: 50000,
    );
    await orders.placeOrder(orderOn(y.id));
    final remote = _FakeSyncRepository((entries) => entries.map(_ok).toList());

    final result = await engineFor(remote).run(storeId: 1);

    expect(remote.calls.single, hasLength(2));
    expect(result.ok, 2);
    expect(await rows(), isEmpty);
  });

  test('engine resets entries left in flight by a crash', () async {
    await enqueue('a');
    final db = await local.database;
    await db.update('outbox', {'state': 'in_flight'});
    final remote = _FakeSyncRepository((entries) => entries.map(_ok).toList());

    final result = await engineFor(remote).run(storeId: 1);

    expect(result.ok, 1);
  });
}
