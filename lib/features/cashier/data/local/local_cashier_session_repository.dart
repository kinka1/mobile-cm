import 'package:calon_mantoe/core/database/local_database.dart';
import 'package:calon_mantoe/core/ids/uuid.dart';
import 'package:calon_mantoe/core/network/api_exception.dart';
import 'package:calon_mantoe/features/cashier/data/local/local_mappers.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cash_movement.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cashier_session.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cashier_session_print_summary.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cashier_session_summary.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_order.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/session_summary_calculator.dart';
import 'package:calon_mantoe/features/cashier/domain/repositories/cashier_session_repository.dart';
import 'package:calon_mantoe/features/sync/data/outbox_writer.dart';
import 'package:calon_mantoe/features/sync/domain/entities/outbox_entry.dart';
import 'package:calon_mantoe/features/sync/domain/entities/sync_state.dart';
import 'package:sqflite/sqflite.dart';

/// Whether the cashier chose to ignore the session's rejected open. The
/// server never accepted such a session, so nothing new may queue for it.
bool isIgnoredSession(Map<String, Object?> sessionRow) =>
    sessionRow['sync_state'] == SyncState.ignored.name;

/// Refuses a new order or cash movement for an ignored session (see
/// [isIgnoredSession]).
void requireSyncableSession(Map<String, Object?> sessionRow) {
  if (isIgnoredSession(sessionRow)) {
    throw const ApiException(
      'Sesi kasir ini tidak disinkronkan. Tutup kasir lalu buka kasir baru.',
    );
  }
}

/// Cashier sessions and cash movements stored in the local database.
///
/// Every write also queues an outbox entry in the same transaction, except
/// closing an ignored session (see [isIgnoredSession]).
class LocalCashierSessionRepository implements CashierSessionRepository {
  LocalCashierSessionRepository(this._db, this._now);

  final LocalDatabase _db;
  final DateTime Function() _now;

  String get _timestamp => _now().toUtc().toIso8601String();

  @override
  Future<CashierSession?> getCurrentSession({
    required int storeId,
    required int employeeId,
  }) async {
    final db = await _db.database;
    final rows = await db.query(
      'cashier_sessions',
      where: 'store_id = ? AND employee_id = ? AND status = ?',
      whereArgs: [storeId, employeeId, 'open'],
      orderBy: 'opened_at DESC, id DESC',
      limit: 1,
    );
    return rows.isEmpty ? null : sessionFromRow(rows.first);
  }

  @override
  Future<List<CashierSession>> getSessions({
    required int storeId,
    String? status,
    int perPage = 100,
  }) async {
    final db = await _db.database;
    final rows = await db.query(
      'cashier_sessions',
      where: status == null ? 'store_id = ?' : 'store_id = ? AND status = ?',
      whereArgs: [storeId, ?status],
      orderBy: 'opened_at DESC, id DESC',
      limit: perPage,
    );
    return rows.map(sessionFromRow).toList(growable: false);
  }

  @override
  Future<CashierSessionSummary> getSummary({required int sessionId}) async {
    final db = await _db.database;
    final session = await _requireSession(db, sessionId);
    return computeSessionSummary(
      session: session,
      orders: await _loadOrders(db, sessionId),
      movements: await _loadMovements(db, sessionId),
    );
  }

  @override
  Future<CashierSessionPrintSummary> getPrintSummary({
    required int sessionId,
  }) async {
    final db = await _db.database;
    final session = await _requireSession(db, sessionId);
    final orders = await _loadOrders(db, sessionId);
    final movements = await _loadMovements(db, sessionId);
    return CashierSessionPrintSummary(
      session: session,
      summary: computeSessionSummary(
        session: session,
        orders: orders,
        movements: movements,
      ),
      orders: orders,
      cashMovements: movements,
    );
  }

  @override
  Future<List<PosOrder>> getOrders({required int sessionId}) async {
    final db = await _db.database;
    return _loadOrders(db, sessionId);
  }

  @override
  Future<List<CashMovement>> getCashMovements({required int sessionId}) async {
    final db = await _db.database;
    return _loadMovements(db, sessionId);
  }

  @override
  Future<CashierSession> openSession({
    required int storeId,
    required int employeeId,
    required double openingCash,
    String? openingNotes,
    String? employeeName,
    String? storeName,
  }) {
    final notes = _normalizeText(openingNotes);
    final opening = openingCash.round();
    final openedAt = _timestamp;
    return _db.transaction((txn) async {
      final existing = await txn.query(
        'cashier_sessions',
        columns: ['id'],
        where: 'store_id = ? AND employee_id = ? AND status = ?',
        whereArgs: [storeId, employeeId, 'open'],
        limit: 1,
      );
      if (existing.isNotEmpty) {
        throw const ApiException('Masih ada sesi kasir yang terbuka.');
      }

      final localId = newUuidV4();
      final id = await txn.insert('cashier_sessions', {
        'local_id': localId,
        'sync_state': 'pending',
        'store_id': storeId,
        'store_name': storeName,
        'employee_id': employeeId,
        'employee_name': employeeName,
        'opening_cash': opening,
        'opening_notes': notes,
        'opened_at': openedAt,
        'status': 'open',
      });
      await OutboxWriter.enqueue(
        txn,
        type: SyncEntryType.sessionOpen,
        entityLocalId: localId,
        sessionLocalId: localId,
        storeId: storeId,
        payload: {
          'store_id': storeId,
          'employee_id': employeeId,
          'opening_cash': opening,
          'opening_notes': notes,
          'opened_at': openedAt,
        },
        now: _now(),
      );
      return _requireSession(txn, id);
    });
  }

  /// Stores the session the server already has open, inside [txn], unless its
  /// employee already has a local session open in the store. It is `synced`,
  /// so no outbox entry is queued. Returns the local id of the employee's
  /// open session: the one already held, or the imported one.
  Future<int> importOpenSession(Transaction txn, CashierSession session) async {
    final existing = await txn.query(
      'cashier_sessions',
      columns: ['id'],
      where: 'store_id = ? AND employee_id = ? AND status = ?',
      whereArgs: [session.storeId, session.employeeId, 'open'],
      limit: 1,
    );
    if (existing.isNotEmpty) return existing.first['id'] as int;
    final openedAt = DateTime.tryParse(session.openedAt);
    return txn.insert('cashier_sessions', {
      'local_id': newUuidV4(),
      'server_id': session.id,
      'sync_state': 'synced',
      'store_id': session.storeId,
      'store_name': session.storeName,
      'employee_id': session.employeeId,
      'employee_name': session.employeeName,
      'opening_cash': session.openingCash.round(),
      'opened_at': openedAt?.toUtc().toIso8601String() ?? session.openedAt,
      'status': 'open',
    });
  }

  @override
  Future<void> addCashMovement({
    required int sessionId,
    required String type,
    required double amount,
    String? category,
    String? description,
  }) {
    final normalizedCategory = _normalizeText(category);
    final normalizedDescription = _normalizeText(description);
    final value = amount.round();
    final createdAt = _timestamp;
    return _db.transaction((txn) async {
      final row = await _requireSessionRow(txn, sessionId);
      if (row['status'] != 'open') {
        throw const ApiException('Sesi kasir sudah ditutup.');
      }
      requireSyncableSession(row);

      final localId = newUuidV4();
      await txn.insert('cash_movements', {
        'local_id': localId,
        'sync_state': 'pending',
        'session_id': sessionId,
        'type': type,
        'amount': value,
        'category': normalizedCategory,
        'description': normalizedDescription,
        'created_at': createdAt,
      });
      await OutboxWriter.enqueue(
        txn,
        type: SyncEntryType.cashMovement,
        entityLocalId: localId,
        sessionLocalId: row['local_id'] as String,
        storeId: row['store_id'] as int,
        payload: {
          'session_local_id': row['local_id'],
          'session_server_id': row['server_id'],
          'type': type,
          'amount': value,
          'category': normalizedCategory,
          'description': normalizedDescription,
          'created_at': createdAt,
        },
        now: _now(),
      );
    });
  }

  @override
  Future<CashierSession> closeSession({
    required int sessionId,
    required double closingCash,
    String? closingNotes,
  }) {
    final notes = _normalizeText(closingNotes);
    final closing = closingCash.round();
    final closedAt = _timestamp;
    return _db.transaction((txn) async {
      final row = await _requireSessionRow(txn, sessionId);
      if (row['status'] != 'open') {
        throw const ApiException('Sesi kasir sudah ditutup.');
      }

      final summary = computeSessionSummary(
        session: sessionFromRow(row),
        orders: await _loadOrders(txn, sessionId),
        movements: await _loadMovements(txn, sessionId),
      );
      final expected = summary.expectedCash.round();
      final ignored = isIgnoredSession(row);
      await txn.update(
        'cashier_sessions',
        {
          'closing_cash': closing,
          'closing_notes': notes,
          'expected_cash': expected,
          'cash_difference': closing - expected,
          'closed_at': closedAt,
          'status': 'closed',
          if (!ignored) 'sync_state': SyncState.pending.name,
        },
        where: 'id = ?',
        whereArgs: [sessionId],
      );
      // The server never accepted an ignored session: closing it stays local.
      if (ignored) return _requireSession(txn, sessionId);
      await OutboxWriter.enqueue(
        txn,
        type: SyncEntryType.sessionClose,
        entityLocalId: newUuidV4(),
        sessionLocalId: row['local_id'] as String,
        storeId: row['store_id'] as int,
        payload: {
          'session_local_id': row['local_id'],
          'session_server_id': row['server_id'],
          'closing_cash': closing,
          'closing_notes': notes,
          'closed_at': closedAt,
          'client_summary': {
            'expected_cash': expected,
            'cash_sales': summary.cashSales.round(),
            'non_cash_sales': (summary.qrisSales + summary.transferSales)
                .round(),
            'cash_in': summary.cashIn.round(),
            'cash_out': summary.cashOut.round(),
            'order_count': summary.totalOrders,
          },
        },
        now: _now(),
      );
      return _requireSession(txn, sessionId);
    });
  }

  Future<Map<String, Object?>> _requireSessionRow(
    DatabaseExecutor executor,
    int sessionId,
  ) async {
    final rows = await executor.query(
      'cashier_sessions',
      where: 'id = ?',
      whereArgs: [sessionId],
      limit: 1,
    );
    if (rows.isEmpty) {
      throw const ApiException('Sesi kasir tidak ditemukan.');
    }
    return rows.first;
  }

  Future<CashierSession> _requireSession(
    DatabaseExecutor executor,
    int sessionId,
  ) async {
    return sessionFromRow(await _requireSessionRow(executor, sessionId));
  }

  Future<List<PosOrder>> _loadOrders(
    DatabaseExecutor executor,
    int sessionId,
  ) async {
    final orderRows = await executor.query(
      'orders',
      where: 'session_id = ?',
      whereArgs: [sessionId],
      orderBy: 'ordered_at DESC, id DESC',
    );
    final orders = <PosOrder>[];
    for (final row in orderRows) {
      final items = await executor.query(
        'order_items',
        where: 'order_id = ?',
        whereArgs: [row['id']],
        orderBy: 'id',
      );
      orders.add(orderFromRows(row, items));
    }
    return orders;
  }

  Future<List<CashMovement>> _loadMovements(
    DatabaseExecutor executor,
    int sessionId,
  ) async {
    final rows = await executor.query(
      'cash_movements',
      where: 'session_id = ?',
      whereArgs: [sessionId],
      orderBy: 'created_at DESC, id DESC',
    );
    return rows.map(cashMovementFromRow).toList(growable: false);
  }

  String? _normalizeText(String? value) {
    final text = value?.trim();
    if (text == null || text.isEmpty) return null;
    return text;
  }
}
