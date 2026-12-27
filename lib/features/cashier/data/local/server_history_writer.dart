import 'dart:convert';
import 'dart:math' as math;

import 'package:calon_mantoe/core/ids/uuid.dart';
import 'package:calon_mantoe/features/cashier/data/models/cash_movement_model.dart';
import 'package:calon_mantoe/features/cashier/data/models/cashier_session_model.dart';
import 'package:calon_mantoe/features/cashier/data/models/pos_order_model.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/temp_order_number.dart';
import 'package:sqflite/sqflite.dart';

/// Copies sessions, orders and cash movements the server already has into
/// the local tables as synced rows, so Riwayat, Rekap Kas and Detail Kas
/// show them, also offline. A row the tablet already holds, matched by its
/// server id or by the server's `client_id` (the tablet's `local_id`), is
/// left as it is. Nothing here queues an outbox entry.
class ServerHistoryWriter {
  const ServerHistoryWriter();

  /// The local id of the session the server knows as [serverId], or whose
  /// `local_id` is [clientId]; null when the tablet does not hold it.
  Future<int?> findSession(
    DatabaseExecutor db, {
    required int serverId,
    String? clientId,
  }) {
    return _findId(db, 'cashier_sessions', serverId, clientId);
  }

  /// Stores a closed server session and returns its local id.
  Future<int> insertClosedSession(
    Transaction txn,
    CashierSessionModel session,
  ) {
    return txn.insert('cashier_sessions', {
      'local_id': session.clientId ?? newUuidV4(),
      'server_id': session.id,
      'sync_state': 'synced',
      'store_id': session.storeId,
      'store_name': session.storeName,
      'employee_id': session.employeeId,
      'employee_name': session.employeeName,
      'opening_cash': session.openingCash.round(),
      'opened_at': _utc(session.openedAt) ?? session.openedAt,
      'closing_cash': session.closingCash?.round(),
      'closing_notes': session.closingNotes,
      'closed_at': _utc(session.closedAt),
      'status': session.status,
    });
  }

  /// Stores the [orders] the tablet does not hold yet under the local
  /// session [sessionId] and returns how many it stored. A temporary number
  /// among them moves that day's counter past it, so the tablet never
  /// gives a number out twice.
  Future<int> insertOrders(
    Transaction txn, {
    required int sessionId,
    required List<PosOrderModel> orders,
  }) async {
    final session = await _sessionRow(txn, sessionId);
    var stored = 0;
    for (final order in orders) {
      if (await _findId(txn, 'orders', order.id, order.clientId) != null) {
        continue;
      }
      final clientOrderNumber = order.clientOrderNumber ?? order.orderNumber;
      final orderId = await txn.insert('orders', {
        'local_id': order.clientId ?? newUuidV4(),
        'server_id': order.id,
        'sync_state': 'synced',
        'session_id': sessionId,
        'store_id': order.storeId ?? session['store_id'],
        'employee_id': order.employeeId ?? session['employee_id'],
        'client_order_number': clientOrderNumber,
        'order_number': order.orderNumber,
        'order_type': order.orderType ?? 'takeaway',
        'table_label': order.tableLabel,
        'customer_name': order.customerName,
        'payment_method': order.paymentMethod,
        'subtotal': order.subtotal.round(),
        'discount': order.discount.round(),
        'total': order.totalAmount.round(),
        'amount_paid': order.amountPaid?.round(),
        'change_amount': order.changeAmount?.round(),
        'ordered_at': _utc(order.createdAt) ?? session['opened_at'],
      });
      for (final item in order.details) {
        await txn.insert('order_items', {
          'order_id': orderId,
          'type': item.isCustom ? 'custom' : 'menu',
          'product_id': item.isCustom || item.productId == 0
              ? null
              : item.productId,
          'name': item.productName,
          'unit_price': item.unitPrice.round(),
          'quantity': item.quantity,
          'notes': item.notes,
          'modifiers_json': jsonEncode([
            for (final modifier in item.modifiers)
              {
                'modifier_id': modifier.id,
                'name': modifier.name,
                'price_delta': modifier.priceDelta.round(),
                'quantity': modifier.quantity,
              },
          ]),
          'subtotal': item.subtotal.round(),
        });
      }
      await _raiseCounter(txn, clientOrderNumber);
      stored++;
    }
    return stored;
  }

  /// Stores the [movements] the tablet does not hold yet under the local
  /// session [sessionId] and returns how many it stored.
  Future<int> insertCashMovements(
    Transaction txn, {
    required int sessionId,
    required List<CashMovementModel> movements,
  }) async {
    final session = await _sessionRow(txn, sessionId);
    var stored = 0;
    for (final movement in movements) {
      if (await _findId(
            txn,
            'cash_movements',
            movement.id,
            movement.clientId,
          ) !=
          null) {
        continue;
      }
      await txn.insert('cash_movements', {
        'local_id': movement.clientId ?? newUuidV4(),
        'server_id': movement.id,
        'sync_state': 'synced',
        'session_id': sessionId,
        'type': movement.type,
        'amount': movement.amount.round(),
        'category': movement.category,
        'description': movement.description,
        'created_at': _utc(movement.createdAt) ?? session['opened_at'],
      });
      stored++;
    }
    return stored;
  }

  Future<int?> _findId(
    DatabaseExecutor db,
    String table,
    int serverId,
    String? clientId,
  ) async {
    final rows = await db.query(
      table,
      columns: ['id'],
      where: clientId == null
          ? 'server_id = ?'
          : 'server_id = ? OR local_id = ?',
      whereArgs: clientId == null ? [serverId] : [serverId, clientId],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first['id'] as int;
  }

  Future<Map<String, Object?>> _sessionRow(
    Transaction txn,
    int sessionId,
  ) async {
    final rows = await txn.query(
      'cashier_sessions',
      columns: ['store_id', 'employee_id', 'opened_at'],
      where: 'id = ?',
      whereArgs: [sessionId],
      limit: 1,
    );
    if (rows.isEmpty) {
      throw StateError('Sesi kasir lokal $sessionId tidak ditemukan.');
    }
    return rows.first;
  }

  Future<void> _raiseCounter(Transaction txn, String number) async {
    final parsed = parseTempOrderNumber(number);
    if (parsed == null) return;
    final rows = await txn.query(
      'counters',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [parsed.counterKey],
    );
    if (rows.isEmpty) {
      await txn.insert('counters', {
        'key': parsed.counterKey,
        'value': parsed.sequence,
      });
      return;
    }
    final current = rows.first['value'] as int;
    await txn.update(
      'counters',
      {'value': math.max(current, parsed.sequence)},
      where: 'key = ?',
      whereArgs: [parsed.counterKey],
    );
  }

  /// [value] as ISO-8601 UTC, the form every local time is stored in.
  String? _utc(String? value) {
    if (value == null) return null;
    return DateTime.tryParse(value)?.toUtc().toIso8601String();
  }
}
