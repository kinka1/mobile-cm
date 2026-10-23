import 'package:calon_mantoe/core/database/local_database.dart';
import 'package:calon_mantoe/features/sync/data/outbox_writer.dart';
import 'package:calon_mantoe/features/sync/data/sqlite_outbox_repository.dart';
import 'package:calon_mantoe/features/sync/domain/batch_selector.dart';
import 'package:calon_mantoe/features/sync/domain/entities/outbox_entry.dart';
import 'package:calon_mantoe/features/sync/domain/entities/sync_result.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'test_database.dart';

final _now = DateTime.utc(2026, 10, 11, 8);

OutboxEntry _entry(
  int id,
  SyncEntryType type,
  String session, {
  OutboxState state = OutboxState.pending,
  DateTime? nextAttemptAt,
}) {
  return OutboxEntry(
    id: id,
    type: type,
    entityLocalId: 'e$id',
    sessionLocalId: session,
    storeId: 1,
    payload: const {},
    state: state,
    attempts: 0,
    nextAttemptAt: nextAttemptAt,
    createdAt: _now,
  );
}

List<int> _ids(List<OutboxEntry> entries) => entries.map((e) => e.id).toList();

Future<void> _insertSession(
  LocalDatabase local,
  String localId, {
  String status = 'open',
  String syncState = 'pending',
  String? closedAt,
}) async {
  final db = await local.database;
  await db.insert('cashier_sessions', {
    'local_id': localId,
    'sync_state': syncState,
    'store_id': 1,
    'employee_id': 7,
    'opening_cash': 100000,
    'opened_at': '2026-10-01T01:00:00.000Z',
    'closed_at': closedAt,
    'status': status,
  });
}

Future<int> _sessionRowId(LocalDatabase local, String localId) async {
  final db = await local.database;
  final rows = await db.query(
    'cashier_sessions',
    columns: ['id'],
    where: 'local_id = ?',
    whereArgs: [localId],
  );
  return rows.first['id'] as int;
}

Future<void> _insertOrder(
  LocalDatabase local,
  String localId,
  String sessionLocalId, {
  String syncState = 'pending',
}) async {
  final db = await local.database;
  final sessionId = await _sessionRowId(local, sessionLocalId);
  await db.insert('orders', {
    'local_id': localId,
    'sync_state': syncState,
    'session_id': sessionId,
    'store_id': 1,
    'employee_id': 7,
    'client_order_number': 'T1-261011-0001',
    'order_type': 'takeaway',
    'payment_method': 'cash',
    'subtotal': 10000,
    'discount': 0,
    'total': 10000,
    'ordered_at': '2026-10-01T02:00:00.000Z',
  });
  await db.insert('order_items', {
    'order_id': (await db.query(
      'orders',
      columns: ['id'],
      where: 'local_id = ?',
      whereArgs: [localId],
    )).first['id'],
    'type': 'product',
    'name': 'Nasi',
    'unit_price': 10000,
    'quantity': 1,
    'modifiers_json': '[]',
    'subtotal': 10000,
  });
}

Future<void> _insertMovement(
  LocalDatabase local,
  String localId,
  String sessionLocalId, {
  String syncState = 'pending',
}) async {
  final db = await local.database;
  await db.insert('cash_movements', {
    'local_id': localId,
    'sync_state': syncState,
    'session_id': await _sessionRowId(local, sessionLocalId),
    'type': 'cash_in',
    'amount': 5000,
    'created_at': '2026-10-01T03:00:00.000Z',
  });
}

Future<void> _enqueue(
  LocalDatabase local,
  SyncEntryType type,
  String entityLocalId,
  String sessionLocalId, {
  int storeId = 1,
}) {
  return local.transaction(
    (txn) => OutboxWriter.enqueue(
      txn,
      type: type,
      entityLocalId: entityLocalId,
      sessionLocalId: sessionLocalId,
      storeId: storeId,
      payload: {'local_id': entityLocalId},
      now: _now,
    ),
  );
}

Future<List<Map<String, Object?>>> _rows(
  LocalDatabase local,
  String table,
) async {
  final db = await local.database;
  return db.query(table, orderBy: 'id');
}

void main() {
  setUpAll(sqfliteFfiInit);

  group('selectBatch', () {
    test('selectBatch keeps FIFO and waits for the session open', () {
      final queue = [
        _entry(1, SyncEntryType.sessionOpen, 'X', state: OutboxState.failed),
        _entry(2, SyncEntryType.order, 'X'),
        _entry(3, SyncEntryType.order, 'Y'),
      ];
      expect(_ids(selectBatch(queue, now: _now)), [3]);
    });

    test(
      'selectBatch lets an order follow its session open in the same batch',
      () {
        final queue = [
          _entry(1, SyncEntryType.sessionOpen, 'X'),
          _entry(2, SyncEntryType.order, 'X'),
        ];
        expect(_ids(selectBatch(queue, now: _now)), [1, 2]);
      },
    );

    test(
      'selectBatch holds the session close until its entries are synced',
      () {
        final held = [
          _entry(
            1,
            SyncEntryType.order,
            'X',
            nextAttemptAt: _now.add(const Duration(minutes: 1)),
          ),
          _entry(2, SyncEntryType.sessionClose, 'X'),
        ];
        expect(selectBatch(held, now: _now), isEmpty);

        final alone = [_entry(2, SyncEntryType.sessionClose, 'X')];
        expect(_ids(selectBatch(alone, now: _now)), [2]);
      },
    );

    test('selectBatch sends entries in backoff only when told to', () {
      final queue = [
        _entry(
          1,
          SyncEntryType.order,
          'X',
          nextAttemptAt: _now.add(const Duration(minutes: 5)),
        ),
        _entry(2, SyncEntryType.order, 'X'),
      ];
      expect(_ids(selectBatch(queue, now: _now)), [2]);
      expect(_ids(selectBatch(queue, now: _now, ignoreBackoff: true)), [1, 2]);
    });

    test('selectBatch keeps the hold rules while ignoring backoff', () {
      final later = _now.add(const Duration(minutes: 5));
      final queue = [
        _entry(1, SyncEntryType.order, 'X', state: OutboxState.failed),
        _entry(2, SyncEntryType.sessionClose, 'X', nextAttemptAt: later),
        _entry(3, SyncEntryType.sessionOpen, 'Y', nextAttemptAt: later),
        _entry(4, SyncEntryType.order, 'Y', nextAttemptAt: later),
        _entry(5, SyncEntryType.order, 'Z', nextAttemptAt: later),
      ];
      expect(_ids(selectBatch(queue, now: _now, ignoreBackoff: true)), [5]);
    });

    test('selectBatch skips excluded entries but lets them hold others', () {
      final queue = [
        _entry(1, SyncEntryType.sessionOpen, 'X'),
        _entry(2, SyncEntryType.order, 'X'),
        _entry(3, SyncEntryType.order, 'Y'),
      ];
      expect(
        _ids(selectBatch(queue, now: _now, ignoreBackoff: true, exclude: {1})),
        [3],
      );
    });

    test('selectBatch respects the limit of 20', () {
      final queue = [
        for (var i = 1; i <= 45; i++) _entry(i, SyncEntryType.order, 'X'),
      ];
      expect(_ids(selectBatch(queue, now: _now)), [
        for (var i = 1; i <= 20; i++) i,
      ]);
    });

    test(
      'selectBatch holds a session open behind an earlier unsent session close',
      () {
        final held = [
          _entry(1, SyncEntryType.order, 'X', state: OutboxState.failed),
          _entry(2, SyncEntryType.sessionClose, 'X'),
          _entry(3, SyncEntryType.sessionOpen, 'Y'),
          _entry(4, SyncEntryType.order, 'Y'),
        ];
        expect(selectBatch(held, now: _now), isEmpty);

        final free = [
          _entry(2, SyncEntryType.sessionClose, 'X'),
          _entry(3, SyncEntryType.sessionOpen, 'Y'),
          _entry(4, SyncEntryType.order, 'Y'),
        ];
        expect(_ids(selectBatch(free, now: _now)), [2, 3, 4]);
      },
    );
  });

  group('SqliteOutboxRepository', () {
    late LocalDatabase local;
    late SqliteOutboxRepository repo;

    setUp(() async {
      local = await openTestDatabase();
      repo = SqliteOutboxRepository(local);
    });

    test(
      'applyResults ok deletes the row and stores the final order number',
      () async {
        await _insertSession(local, 'S1');
        await _insertOrder(local, 'O1', 'S1');
        await _enqueue(local, SyncEntryType.order, 'O1', 'S1');
        final batch = await repo.nextBatch(storeId: 1, now: _now);

        await repo.applyResults(batch, const [
          SyncResult(
            localId: 'O1',
            status: SyncResultStatus.ok,
            serverId: 31,
            orderNumber: 'ORD-1',
          ),
        ], now: _now);

        expect(await _rows(local, 'outbox'), isEmpty);
        final order = (await _rows(local, 'orders')).single;
        expect(order['order_number'], 'ORD-1');
        expect(order['sync_state'], 'synced');
        expect(order['server_id'], 31);
      },
    );

    test(
      'applyResults session_open stays pending while a close is queued',
      () async {
        await _insertSession(local, 'S1');
        await _enqueue(local, SyncEntryType.sessionOpen, 'S1', 'S1');
        await _enqueue(local, SyncEntryType.sessionClose, 'S1-close', 'S1');
        final batch = await repo.nextBatch(storeId: 1, now: _now);
        final open = batch.where((e) => e.type == SyncEntryType.sessionOpen);

        await repo.applyResults(open.toList(), const [
          SyncResult(localId: 'S1', status: SyncResultStatus.ok, serverId: 5),
        ], now: _now);

        final session = (await _rows(local, 'cashier_sessions')).single;
        expect(session['server_id'], 5);
        expect(session['sync_state'], 'pending');
      },
    );

    test(
      'applyResults session_close marks the session synced by session id',
      () async {
        await _insertSession(local, 'S1', status: 'closed');
        await _enqueue(local, SyncEntryType.sessionClose, 'S1-close', 'S1');
        final batch = await repo.nextBatch(storeId: 1, now: _now);

        await repo.applyResults(batch, const [
          SyncResult(
            localId: 'S1-close',
            status: SyncResultStatus.ok,
            serverId: 5,
          ),
        ], now: _now);

        final session = (await _rows(local, 'cashier_sessions')).single;
        expect(session['sync_state'], 'synced');
        expect(session['server_id'], 5);
      },
    );

    test(
      'applyResults rejected marks entity failed with the server message',
      () async {
        await _insertSession(local, 'S1');
        await _insertOrder(local, 'O1', 'S1');
        await _enqueue(local, SyncEntryType.order, 'O1', 'S1');
        final batch = await repo.nextBatch(storeId: 1, now: _now);

        await repo.applyResults(batch, const [
          SyncResult(
            localId: 'O1',
            status: SyncResultStatus.rejected,
            code: 'product_not_found',
            message: 'Produk tidak ditemukan di toko ini: 99.',
          ),
        ], now: _now);

        final outbox = (await _rows(local, 'outbox')).single;
        expect(outbox['state'], 'failed');
        expect(outbox['last_error_code'], 'product_not_found');
        final order = (await _rows(local, 'orders')).single;
        expect(order['sync_state'], 'failed');
        expect(order['sync_error'], 'Produk tidak ditemukan di toko ini: 99.');
      },
    );

    test('applyResults retry backs off', () async {
      await _insertSession(local, 'S1');
      await _insertOrder(local, 'O1', 'S1');
      await _enqueue(local, SyncEntryType.order, 'O1', 'S1');

      Future<Map<String, Object?>> runRetry() async {
        final db = await local.database;
        final rows = await db.query('outbox');
        final batch = await repo.nextBatch(storeId: 1, now: DateTime.utc(2100));
        expect(rows, hasLength(1));
        await repo.applyResults(batch, const [
          SyncResult(localId: 'O1', status: SyncResultStatus.retry),
        ], now: _now);
        return (await _rows(local, 'outbox')).single;
      }

      var row = await runRetry();
      expect(row['attempts'], 1);
      expect(
        row['next_attempt_at'],
        _now.add(const Duration(seconds: 30)).toIso8601String(),
      );
      row = await runRetry();
      expect(row['attempts'], 2);
      expect(
        row['next_attempt_at'],
        _now.add(const Duration(minutes: 1)).toIso8601String(),
      );
      row = await runRetry();
      expect(row['attempts'], 3);
      expect(
        row['next_attempt_at'],
        _now.add(const Duration(minutes: 2)).toIso8601String(),
      );
      row = await runRetry();
      row = await runRetry();
      expect(row['attempts'], 5);
      expect(
        row['next_attempt_at'],
        _now.add(const Duration(minutes: 5)).toIso8601String(),
      );
    });

    test('applyResults treats a missing result as retry', () async {
      await _insertSession(local, 'S1');
      await _insertOrder(local, 'O1', 'S1');
      await _enqueue(local, SyncEntryType.order, 'O1', 'S1');
      final batch = await repo.nextBatch(storeId: 1, now: _now);

      await repo.applyResults(batch, const [], now: _now);

      final row = (await _rows(local, 'outbox')).single;
      expect(row['state'], 'pending');
      expect(row['attempts'], 1);
    });

    /// Sends every due entry once and applies [results] to them.
    Future<void> sendOnce(List<SyncResult> results) async {
      final batch = await repo.nextBatch(storeId: 1, now: DateTime.utc(2100));
      await repo.applyResults(batch, results, now: _now);
    }

    const serverError = 'Server sedang bermasalah. Data akan dikirim ulang.';
    SyncResult retryOf(String localId) => SyncResult(
      localId: localId,
      status: SyncResultStatus.retry,
      code: 'server_error',
      message: serverError,
    );

    test('applyResults keeps the reason of a retry', () async {
      await _insertSession(local, 'S1');
      for (final id in ['O1', 'O2', 'O3']) {
        await _insertOrder(local, id, 'S1');
        await _enqueue(local, SyncEntryType.order, id, 'S1');
      }

      await sendOnce(const [
        SyncResult(
          localId: 'O1',
          status: SyncResultStatus.retry,
          code: 'session_unknown',
          message: 'Sesi kasir belum diterima server.',
        ),
        // An unknown status is parsed as a retry without a code.
        SyncResult(localId: 'O2', status: SyncResultStatus.retry),
        // O3 has no result at all.
      ]);

      final rows = await _rows(local, 'outbox');
      expect(rows.map((r) => r['state']), everyElement('pending'));
      expect(rows.map((r) => r['last_error_code']), [
        'session_unknown',
        'unknown_status',
        'missing_result',
      ]);
      expect(rows.map((r) => r['last_error']), [
        'Sesi kasir belum diterima server.',
        'Respons server tidak dikenali.',
        'Respons server tidak lengkap.',
      ]);
    });

    test('a pending entry retried 8 times needs attention', () async {
      await _insertSession(local, 'S1');
      await _insertOrder(local, 'O1', 'S1');
      await _enqueue(local, SyncEntryType.order, 'O1', 'S1');
      for (var i = 0; i < 7; i++) {
        await sendOnce([retryOf('O1')]);
      }
      expect(await repo.attention(storeId: 1), isEmpty);
      expect((await repo.counts(storeId: 1)).stuck, 0);
      expect((await repo.counts(storeId: 1)).pending, 1);

      await sendOnce([retryOf('O1')]);

      final attention = await repo.attention(storeId: 1);
      expect(attention.single.entityLocalId, 'O1');
      expect(attention.single.attempts, 8);
      expect(attention.single.lastError, serverError);
      final counts = await repo.counts(storeId: 1);
      expect(counts.stuck, 1);
      expect(counts.pending, 0);
      expect(counts.failed, 0);
      expect(counts.pendingByType, isEmpty);
      // It is still sent with the queue.
      expect(
        (await repo.nextBatch(
          storeId: 1,
          now: DateTime.utc(2100),
        )).map((e) => e.entityLocalId),
        ['O1'],
      );
    });

    test('Coba Lagi resets a stuck entry and Abaikan removes one', () async {
      await _insertSession(local, 'S1');
      for (final id in ['O1', 'O2']) {
        await _insertOrder(local, id, 'S1');
        await _enqueue(local, SyncEntryType.order, id, 'S1');
      }
      for (var i = 0; i < 8; i++) {
        await sendOnce([retryOf('O1'), retryOf('O2')]);
      }
      final stuck = await repo.attention(storeId: 1);
      expect(stuck.map((e) => e.entityLocalId), ['O1', 'O2']);

      await repo.retry(stuck[0].id);
      await repo.ignore(stuck[1].id);

      expect(await repo.attention(storeId: 1), isEmpty);
      final counts = await repo.counts(storeId: 1);
      expect(counts.stuck, 0);
      expect(counts.pending, 1);
      final row = (await _rows(local, 'outbox')).single;
      expect(row['entity_local_id'], 'O1');
      expect(row['attempts'], 0);
      expect(row['last_error_code'], isNull);
      final orders = await _rows(local, 'orders');
      expect(
        orders.where((r) => r['local_id'] == 'O2').single['sync_state'],
        'ignored',
      );
    });

    test('a failed request never makes an entry need attention', () async {
      await _insertSession(local, 'S1');
      await _insertOrder(local, 'O1', 'S1');
      await _enqueue(local, SyncEntryType.order, 'O1', 'S1');
      await sendOnce([retryOf('O1')]);
      // Then the tablet stays offline for many rounds.
      for (var i = 0; i < 10; i++) {
        final batch = await repo.nextBatch(storeId: 1, now: DateTime.utc(2100));
        await repo.markInFlight(_ids(batch));
        await repo.releaseForRetry(_ids(batch), now: _now);
      }

      expect(await repo.attention(storeId: 1), isEmpty);
      final counts = await repo.counts(storeId: 1);
      expect(counts.pending, 1);
      expect(counts.stuck, 0);
      final row = (await _rows(local, 'outbox')).single;
      expect(row['attempts'], 1);
      expect(row['last_error_code'], isNull);
      expect(row['last_error'], isNull);
    });

    test(
      'one retry after a long time offline does not need attention',
      () async {
        await _insertSession(local, 'S1');
        await _insertOrder(local, 'O1', 'S1');
        await _enqueue(local, SyncEntryType.order, 'O1', 'S1');
        for (var i = 0; i < 10; i++) {
          final batch = await repo.nextBatch(
            storeId: 1,
            now: DateTime.utc(2100),
          );
          await repo.markInFlight(_ids(batch));
          await repo.releaseForRetry(_ids(batch), now: _now);
        }

        // Back online, the server asks for the entry once more.
        await sendOnce([retryOf('O1')]);

        expect(await repo.attention(storeId: 1), isEmpty);
        expect((await repo.counts(storeId: 1)).stuck, 0);
        expect((await _rows(local, 'outbox')).single['attempts'], 1);
      },
    );

    test('a failed request backs off without counting an attempt', () async {
      await _insertSession(local, 'S1');
      await _insertOrder(local, 'O1', 'S1');
      await _enqueue(local, SyncEntryType.order, 'O1', 'S1');
      final batch = await repo.nextBatch(storeId: 1, now: _now);
      await repo.markInFlight(_ids(batch));

      await repo.releaseForRetry(_ids(batch), now: _now);

      final row = (await _rows(local, 'outbox')).single;
      expect(row['state'], 'pending');
      expect(row['attempts'], 0);
      expect(
        row['next_attempt_at'],
        _now.add(const Duration(seconds: 30)).toIso8601String(),
      );
    });

    test('resetInFlight returns stuck rows to pending', () async {
      await _insertSession(local, 'S1');
      await _insertOrder(local, 'O1', 'S1');
      await _enqueue(local, SyncEntryType.order, 'O1', 'S1');
      final batch = await repo.nextBatch(storeId: 1, now: _now);
      await repo.markInFlight(_ids(batch));
      expect((await _rows(local, 'outbox')).single['state'], 'in_flight');

      await repo.resetInFlight();

      final row = (await _rows(local, 'outbox')).single;
      expect(row['state'], 'pending');
      expect(row['attempts'], 0);
    });

    test(
      'counts and attention report pending, in flight and failed rows',
      () async {
        await _insertSession(local, 'S1');
        await _insertOrder(local, 'O1', 'S1');
        await _insertOrder(local, 'O2', 'S1');
        await _insertMovement(local, 'M1', 'S1');
        await _enqueue(local, SyncEntryType.order, 'O1', 'S1');
        await _enqueue(local, SyncEntryType.order, 'O2', 'S1');
        await _enqueue(local, SyncEntryType.cashMovement, 'M1', 'S1');
        final batch = await repo.nextBatch(storeId: 1, now: _now);
        await repo.markInFlight([batch.first.id]);
        await repo.applyResults(
          [batch[1]],
          const [
            SyncResult(
              localId: 'O2',
              status: SyncResultStatus.rejected,
              code: 'x',
              message: 'ditolak',
            ),
          ],
          now: _now,
        );

        final counts = await repo.counts(storeId: 1);
        expect(counts.pending, 2);
        expect(counts.failed, 1);
        expect(counts.pendingByType[SyncEntryType.order], 1);
        expect(counts.pendingByType[SyncEntryType.cashMovement], 1);
        expect((await repo.counts(storeId: 2)).pending, 0);

        final attention = await repo.attention(storeId: 1);
        expect(attention.map((e) => e.entityLocalId), ['O2']);
      },
    );

    test('counts and stores to send cover the other stores', () async {
      await _insertSession(local, 'S1');
      await _insertOrder(local, 'O1', 'S1');
      await _enqueue(local, SyncEntryType.order, 'O1', 'S1');
      // Queued before the account's store changed.
      await _enqueue(local, SyncEntryType.order, 'O2', 'S2', storeId: 2);
      await _enqueue(local, SyncEntryType.order, 'O3', 'S2', storeId: 2);
      await _enqueue(local, SyncEntryType.order, 'O4', 'S3', storeId: 3);
      final db = await local.database;
      await db.update(
        'outbox',
        {'state': 'failed'},
        where: 'entity_local_id = ?',
        whereArgs: ['O4'],
      );

      final counts = await repo.counts(storeId: 1);
      expect(counts.pending, 1);
      expect(counts.otherStores, 2);
      expect(await repo.otherStoresToSend(storeId: 1), [2]);
      expect(await repo.otherStoresToSend(storeId: 2), [1]);
    });

    test('retry resets the outbox row and the entity', () async {
      await _insertSession(local, 'S1');
      await _insertOrder(local, 'O1', 'S1');
      await _enqueue(local, SyncEntryType.order, 'O1', 'S1');
      final batch = await repo.nextBatch(storeId: 1, now: _now);
      await repo.applyResults(batch, const [
        SyncResult(
          localId: 'O1',
          status: SyncResultStatus.rejected,
          code: 'x',
          message: 'ditolak',
        ),
      ], now: _now);
      final failedId = (await _rows(local, 'outbox')).single['id'] as int;

      await repo.retry(failedId);

      final row = (await _rows(local, 'outbox')).single;
      expect(row['state'], 'pending');
      expect(row['attempts'], 0);
      expect(row['next_attempt_at'], isNull);
      expect(row['last_error_code'], isNull);
      expect(row['last_error'], isNull);
      final order = (await _rows(local, 'orders')).single;
      expect(order['sync_state'], 'pending');
      expect(order['sync_error'], isNull);
    });

    test('ignore keeps the order but drops it from the queue', () async {
      await _insertSession(local, 'S1');
      await _insertOrder(local, 'O1', 'S1');
      await _enqueue(local, SyncEntryType.order, 'O1', 'S1');
      final id = (await _rows(local, 'outbox')).single['id'] as int;

      await repo.ignore(id);

      expect(await _rows(local, 'outbox'), isEmpty);
      expect((await _rows(local, 'orders')).single['sync_state'], 'ignored');
    });

    test('ignore on a session open also ignores its queued entries', () async {
      await _insertSession(local, 'X');
      await _insertOrder(local, 'OX', 'X');
      await _insertMovement(local, 'MX', 'X');
      await _insertSession(local, 'Y');
      await _insertOrder(local, 'OY', 'Y');
      await _enqueue(local, SyncEntryType.sessionOpen, 'X', 'X');
      await _enqueue(local, SyncEntryType.order, 'OX', 'X');
      await _enqueue(local, SyncEntryType.cashMovement, 'MX', 'X');
      await _enqueue(local, SyncEntryType.sessionClose, 'X-close', 'X');
      await _enqueue(local, SyncEntryType.order, 'OY', 'Y');
      final db = await local.database;
      await db.update('outbox', {
        'state': 'failed',
      }, where: "type = 'session_open'");
      final openId =
          (await db.query(
                'outbox',
                where: "type = 'session_open'",
              )).single['id']
              as int;

      await repo.ignore(openId);

      final left = await _rows(local, 'outbox');
      expect(left.map((r) => r['entity_local_id']), ['OY']);
      final sessions = await _rows(local, 'cashier_sessions');
      expect(
        sessions.where((r) => r['local_id'] == 'X').single['sync_state'],
        'ignored',
      );
      expect(
        sessions.where((r) => r['local_id'] == 'Y').single['sync_state'],
        'pending',
      );
      final orders = await _rows(local, 'orders');
      expect(
        orders.where((r) => r['local_id'] == 'OX').single['sync_state'],
        'ignored',
      );
      expect(
        orders.where((r) => r['local_id'] == 'OY').single['sync_state'],
        'pending',
      );
      expect(
        (await _rows(local, 'cash_movements')).single['sync_state'],
        'ignored',
      );
    });

    test('purgeSynced keeps sessions with unsynced data', () async {
      const old = '2026-10-03T01:00:00.000Z';
      // Clean old session: deleted with its order, items and movement.
      await _insertSession(
        local,
        'CLEAN',
        status: 'closed',
        syncState: 'synced',
        closedAt: old,
      );
      await _insertOrder(local, 'O-clean', 'CLEAN', syncState: 'synced');
      await _insertMovement(local, 'M-clean', 'CLEAN', syncState: 'synced');
      // Old session with a failed order: kept.
      await _insertSession(
        local,
        'FAILED',
        status: 'closed',
        syncState: 'synced',
        closedAt: old,
      );
      await _insertOrder(local, 'O-failed', 'FAILED', syncState: 'failed');
      // Old session whose only order is ignored: kept as audit trail.
      await _insertSession(
        local,
        'IGNORED',
        status: 'closed',
        syncState: 'synced',
        closedAt: old,
      );
      await _insertOrder(local, 'O-ignored', 'IGNORED', syncState: 'ignored');
      // Old session still referenced by the outbox: kept.
      await _insertSession(
        local,
        'QUEUED',
        status: 'closed',
        syncState: 'synced',
        closedAt: old,
      );
      await _enqueue(
        local,
        SyncEntryType.sessionClose,
        'QUEUED-close',
        'QUEUED',
      );
      // Recent closed session: kept.
      await _insertSession(
        local,
        'RECENT',
        status: 'closed',
        syncState: 'synced',
        closedAt: '2026-10-10T01:00:00.000Z',
      );

      final deleted = await repo.purgeSynced(
        olderThan: DateTime.utc(2026, 10, 4),
      );

      expect(deleted, 1);
      final sessions = (await _rows(
        local,
        'cashier_sessions',
      )).map((r) => r['local_id']);
      expect(
        sessions,
        unorderedEquals(['FAILED', 'IGNORED', 'QUEUED', 'RECENT']),
      );
      final orders = (await _rows(local, 'orders')).map((r) => r['local_id']);
      expect(orders, unorderedEquals(['O-failed', 'O-ignored']));
      expect(await _rows(local, 'cash_movements'), isEmpty);
      expect(await _rows(local, 'order_items'), hasLength(2));
    });
  });
}
