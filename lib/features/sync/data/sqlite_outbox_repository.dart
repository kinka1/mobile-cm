import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../../../core/database/local_database.dart';
import '../domain/batch_selector.dart';
import '../domain/entities/outbox_entry.dart';
import '../domain/entities/sync_result.dart';
import '../domain/entities/sync_state.dart';
import '../domain/entities/sync_status.dart';
import '../domain/repositories/outbox_repository.dart';
import '../domain/retry_backoff.dart';

class SqliteOutboxRepository implements OutboxRepository {
  SqliteOutboxRepository(this._db);

  final LocalDatabase _db;

  static String _iso(DateTime time) => time.toUtc().toIso8601String();

  /// SQL form of [OutboxEntry.isStuck]; bind it with [_stuckArgs].
  static const _stuckCondition =
      'state = ? AND attempts >= ? AND last_error_code IS NOT NULL';
  static final _stuckArgs = [OutboxState.pending.wire, stuckAfterAttempts];

  @override
  Future<void> resetInFlight() async {
    final db = await _db.database;
    await db.update(
      'outbox',
      {'state': OutboxState.pending.wire},
      where: 'state = ?',
      whereArgs: [OutboxState.inFlight.wire],
    );
  }

  @override
  Future<List<OutboxEntry>> nextBatch({
    required int storeId,
    required DateTime now,
    int limit = 20,
    bool ignoreBackoff = false,
    Set<int> exclude = const {},
  }) async {
    final db = await _db.database;
    final rows = await db.query(
      'outbox',
      where: 'store_id = ? AND state IN (?, ?)',
      whereArgs: [storeId, OutboxState.pending.wire, OutboxState.failed.wire],
      orderBy: 'id',
    );
    return selectBatch(
      rows.map(_toEntry).toList(),
      now: now,
      limit: limit,
      ignoreBackoff: ignoreBackoff,
      exclude: exclude,
    );
  }

  @override
  Future<void> markInFlight(List<int> ids) async {
    if (ids.isEmpty) return;
    final db = await _db.database;
    await db.update(
      'outbox',
      {'state': OutboxState.inFlight.wire},
      where: 'id IN (${_marks(ids.length)})',
      whereArgs: ids,
    );
  }

  @override
  Future<void> releaseForRetry(List<int> ids, {required DateTime now}) async {
    if (ids.isEmpty) return;
    await _db.transaction((txn) async {
      final rows = await txn.query(
        'outbox',
        where: 'id IN (${_marks(ids.length)})',
        whereArgs: ids,
      );
      for (final row in rows) {
        // The whole request failed: no entry-specific reason is known.
        await _scheduleRetry(
          txn,
          row['id'] as int,
          row['attempts'] as int,
          now,
          code: null,
          message: null,
        );
      }
    });
  }

  @override
  Future<void> applyResults(
    List<OutboxEntry> batch,
    List<SyncResult> results, {
    required DateTime now,
  }) async {
    final byLocalId = {for (final r in results) r.localId: r};
    await _db.transaction((txn) async {
      for (final entry in batch) {
        final result = byLocalId[entry.entityLocalId];
        if (result == null) {
          await _scheduleRetry(
            txn,
            entry.id,
            entry.attempts,
            now,
            code: 'missing_result',
            message: 'Respons server tidak lengkap.',
          );
        } else if (result.status == SyncResultStatus.retry) {
          // An unknown status is parsed as a retry without a code.
          await _scheduleRetry(
            txn,
            entry.id,
            entry.attempts,
            now,
            code: result.code ?? 'unknown_status',
            message: result.message ?? 'Respons server tidak dikenali.',
          );
        } else if (result.status == SyncResultStatus.ok) {
          await _applyOk(txn, entry, result);
        } else {
          await _applyRejected(txn, entry, result);
        }
      }
    });
  }

  @override
  Future<SyncCounts> counts({required int storeId}) async {
    final db = await _db.database;
    final rows = await db.rawQuery(
      'SELECT type, state, ($_stuckCondition) AS stuck, COUNT(*) AS n '
      'FROM outbox WHERE store_id = ? GROUP BY type, state, stuck',
      [..._stuckArgs, storeId],
    );
    var pending = 0;
    var failed = 0;
    var stuck = 0;
    final byType = <SyncEntryType, int>{};
    for (final row in rows) {
      final n = row['n'] as int;
      if (row['state'] == OutboxState.failed.wire) {
        failed += n;
      } else if (row['stuck'] == 1) {
        stuck += n;
      } else {
        pending += n;
        final type = SyncEntryType.parse(row['type'] as String);
        byType[type] = (byType[type] ?? 0) + n;
      }
    }
    final others = await db.rawQuery(
      'SELECT COUNT(*) AS n FROM outbox WHERE store_id <> ? AND state <> ?',
      [storeId, OutboxState.failed.wire],
    );
    return SyncCounts(
      pending: pending,
      failed: failed,
      stuck: stuck,
      otherStores: others.first['n'] as int,
      pendingByType: byType,
    );
  }

  @override
  Future<List<int>> otherStoresToSend({required int storeId}) async {
    final db = await _db.database;
    final rows = await db.rawQuery(
      'SELECT DISTINCT store_id FROM outbox WHERE store_id <> ? AND state <> ? '
      'ORDER BY store_id',
      [storeId, OutboxState.failed.wire],
    );
    return [for (final row in rows) row['store_id'] as int];
  }

  @override
  Future<List<OutboxEntry>> attention({required int storeId}) async {
    final db = await _db.database;
    final rows = await db.query(
      'outbox',
      where: 'store_id = ? AND (state = ? OR ($_stuckCondition))',
      whereArgs: [storeId, OutboxState.failed.wire, ..._stuckArgs],
      orderBy: 'id',
    );
    return rows.map(_toEntry).toList();
  }

  @override
  Future<void> retry(int id) async {
    await _db.transaction((txn) async {
      final entry = await _find(txn, id);
      if (entry == null) return;
      await txn.update(
        'outbox',
        {
          'state': OutboxState.pending.wire,
          'attempts': 0,
          'next_attempt_at': null,
          'last_error_code': null,
          'last_error': null,
        },
        where: 'id = ?',
        whereArgs: [id],
      );
      await _updateEntity(txn, entry, {
        'sync_state': SyncState.pending.name,
        'sync_error': null,
      });
    });
  }

  @override
  Future<void> ignore(int id) async {
    await _db.transaction((txn) async {
      final entry = await _find(txn, id);
      if (entry == null) return;
      final cascade = entry.type == SyncEntryType.sessionOpen
          ? (await txn.query(
              'outbox',
              where: 'session_local_id = ?',
              whereArgs: [entry.sessionLocalId],
            )).map(_toEntry).toList()
          : [entry];
      for (final target in cascade) {
        await txn.delete('outbox', where: 'id = ?', whereArgs: [target.id]);
        await _updateEntity(txn, target, {
          'sync_state': SyncState.ignored.name,
        });
      }
    });
  }

  @override
  Future<int> purgeSynced({required DateTime olderThan}) async {
    return _db.transaction((txn) async {
      final synced = SyncState.synced.name;
      final sessions = await txn.rawQuery(
        'SELECT s.id FROM cashier_sessions s '
        "WHERE s.status = 'closed' AND s.sync_state = ? "
        'AND s.closed_at IS NOT NULL AND s.closed_at < ? '
        'AND NOT EXISTS (SELECT 1 FROM orders o WHERE o.session_id = s.id '
        'AND o.sync_state <> ?) '
        'AND NOT EXISTS (SELECT 1 FROM cash_movements m '
        'WHERE m.session_id = s.id AND m.sync_state <> ?) '
        'AND NOT EXISTS (SELECT 1 FROM outbox x '
        'WHERE x.session_local_id = s.local_id)',
        [synced, _iso(olderThan), synced, synced],
      );
      for (final row in sessions) {
        final id = row['id'] as int;
        // order_items go with their orders (ON DELETE CASCADE).
        await txn.delete('orders', where: 'session_id = ?', whereArgs: [id]);
        await txn.delete(
          'cash_movements',
          where: 'session_id = ?',
          whereArgs: [id],
        );
        await txn.delete('cashier_sessions', where: 'id = ?', whereArgs: [id]);
      }
      return sessions.length;
    });
  }

  Future<void> _applyOk(
    Transaction txn,
    OutboxEntry entry,
    SyncResult result,
  ) async {
    await txn.delete('outbox', where: 'id = ?', whereArgs: [entry.id]);
    final values = <String, Object?>{
      if (result.serverId != null) 'server_id': result.serverId,
      'sync_state': SyncState.synced.name,
      'sync_error': null,
    };
    if (entry.type == SyncEntryType.order && result.orderNumber != null) {
      values['order_number'] = result.orderNumber;
    }
    if (entry.type == SyncEntryType.sessionOpen) {
      final closing = await txn.query(
        'outbox',
        columns: ['id'],
        where: 'session_local_id = ? AND type = ?',
        whereArgs: [entry.sessionLocalId, SyncEntryType.sessionClose.wire],
        limit: 1,
      );
      // The session only becomes synced once its close is synced too.
      if (closing.isNotEmpty) values.remove('sync_state');
    }
    await _updateEntity(txn, entry, values);
  }

  Future<void> _applyRejected(
    Transaction txn,
    OutboxEntry entry,
    SyncResult result,
  ) async {
    await txn.update(
      'outbox',
      {
        'state': OutboxState.failed.wire,
        'last_error_code': result.code,
        'last_error': result.message,
      },
      where: 'id = ?',
      whereArgs: [entry.id],
    );
    await _updateEntity(txn, entry, {
      'sync_state': SyncState.failed.name,
      'sync_error': result.message,
    });
  }

  /// Puts an entry back to `pending` with backoff and keeps why it must be
  /// sent again. [code] is null when the whole request failed: that says
  /// nothing about the entry, so it does not count as an attempt.
  Future<void> _scheduleRetry(
    Transaction txn,
    int id,
    int attempts,
    DateTime now, {
    required String? code,
    required String? message,
  }) async {
    final next = code == null ? attempts : attempts + 1;
    await txn.update(
      'outbox',
      {
        'state': OutboxState.pending.wire,
        'attempts': next,
        'next_attempt_at': _iso(now.add(retryBackoff(next))),
        'last_error_code': code,
        'last_error': message,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Updates the entity row an outbox [entry] belongs to.
  Future<void> _updateEntity(
    Transaction txn,
    OutboxEntry entry,
    Map<String, Object?> values,
  ) async {
    final table = switch (entry.type) {
      SyncEntryType.sessionOpen ||
      SyncEntryType.sessionClose => 'cashier_sessions',
      SyncEntryType.order => 'orders',
      SyncEntryType.cashMovement => 'cash_movements',
    };
    final localId = entry.type == SyncEntryType.sessionClose
        ? entry.sessionLocalId
        : entry.entityLocalId;
    await txn.update(
      table,
      values,
      where: 'local_id = ?',
      whereArgs: [localId],
    );
  }

  Future<OutboxEntry?> _find(Transaction txn, int id) async {
    final rows = await txn.query('outbox', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : _toEntry(rows.first);
  }

  static String _marks(int count) => List.filled(count, '?').join(', ');

  static OutboxEntry _toEntry(Map<String, Object?> row) {
    final next = row['next_attempt_at'] as String?;
    return OutboxEntry(
      id: row['id'] as int,
      type: SyncEntryType.parse(row['type'] as String),
      entityLocalId: row['entity_local_id'] as String,
      sessionLocalId: row['session_local_id'] as String,
      storeId: row['store_id'] as int,
      payload:
          jsonDecode(row['payload_json'] as String) as Map<String, dynamic>,
      state: OutboxState.parse(row['state'] as String),
      attempts: row['attempts'] as int,
      lastErrorCode: row['last_error_code'] as String?,
      lastError: row['last_error'] as String?,
      nextAttemptAt: next == null ? null : DateTime.parse(next),
      createdAt: DateTime.parse(row['created_at'] as String),
    );
  }
}
