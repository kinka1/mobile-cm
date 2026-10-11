import 'dart:convert';

import 'package:calon_mantoe/core/database/local_database.dart';
import 'package:calon_mantoe/core/ids/uuid.dart';
import 'package:calon_mantoe/core/network/api_exception.dart';
import 'package:calon_mantoe/features/cashier/data/local/local_cashier_session_repository.dart';
import 'package:calon_mantoe/features/cashier/data/local/local_mappers.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cart_item.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/order_totals.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/place_order_request.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_order.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/temp_order_number.dart';
import 'package:calon_mantoe/features/cashier/domain/repositories/order_repository.dart';
import 'package:calon_mantoe/features/sync/data/outbox_writer.dart';
import 'package:calon_mantoe/features/sync/domain/entities/outbox_entry.dart';
import 'package:sqflite/sqflite.dart';

/// Orders stored in the local database.
///
/// [placeOrder] writes the order, its items and the outbox entry in one
/// transaction, so a paid order is never half-saved.
class LocalOrderRepository implements OrderRepository {
  LocalOrderRepository(this._db, this._now);

  /// Older orders stay in history only while they are unsynced.
  static const _historyWindow = Duration(days: 7);

  final LocalDatabase _db;
  final DateTime Function() _now;

  @override
  Future<PosOrder> placeOrder(PlaceOrderRequest request) {
    final now = _now().toUtc();
    final orderedAt = now.toIso8601String();
    return _db.transaction((txn) async {
      final session = await _requireOpenSession(txn, request);
      final totals = _computeTotals(request);

      final sequence = await _nextSequence(
        txn,
        tempOrderCounterKey(storeId: request.storeId, orderedAtUtc: now),
      );
      final clientOrderNumber = formatTempOrderNumber(
        storeId: request.storeId,
        orderedAtUtc: now,
        sequence: sequence,
      );

      final localId = newUuidV4();
      final amountPaid = totals.amountPaid?.round();
      final change = totals.changeAmount?.round();
      final tableLabel = _normalizeText(request.tableLabel);
      final customerName = _normalizeText(request.customerName);
      final orderId = await txn.insert('orders', {
        'local_id': localId,
        'sync_state': 'pending',
        'session_id': request.sessionId,
        'store_id': request.storeId,
        'employee_id': request.employeeId,
        'client_order_number': clientOrderNumber,
        'order_type': request.orderType,
        'table_label': tableLabel,
        'customer_name': customerName,
        'payment_method': request.paymentMethod,
        'subtotal': totals.subtotal.round(),
        'discount': totals.discount.round(),
        'total': totals.total.round(),
        'amount_paid': amountPaid,
        'change_amount': change,
        'ordered_at': orderedAt,
      });

      final itemPayloads = <Map<String, dynamic>>[];
      for (final item in request.items) {
        final modifiers = _modifiersJson(item);
        final productId = item.isCustom ? null : item.product.id;
        await txn.insert('order_items', {
          'order_id': orderId,
          'type': item.type,
          'product_id': productId,
          'name': item.displayName,
          'unit_price': item.unitPriceAmount.round(),
          'quantity': item.quantity,
          'notes': item.notes,
          'modifiers_json': jsonEncode(modifiers),
          'subtotal': item.subtotal.round(),
        });
        itemPayloads.add({
          'type': item.type,
          'product_id': productId,
          'name': item.displayName,
          'unit_price': item.unitPriceAmount.round(),
          'quantity': item.quantity,
          'notes': item.notes,
          'modifiers': modifiers,
        });
      }

      final savedCartId = request.savedCartId;
      if (savedCartId != null) {
        await txn.delete('carts', where: 'id = ?', whereArgs: [savedCartId]);
      }

      await OutboxWriter.enqueue(
        txn,
        type: SyncEntryType.order,
        entityLocalId: localId,
        sessionLocalId: session['local_id'] as String,
        storeId: request.storeId,
        payload: {
          'session_local_id': session['local_id'],
          'session_server_id': session['server_id'],
          'store_id': request.storeId,
          'employee_id': request.employeeId,
          'client_order_number': clientOrderNumber,
          'ordered_at': orderedAt,
          'order_type': request.orderType,
          'table_label': tableLabel,
          'customer_name': customerName,
          'payment_method': request.paymentMethod,
          'subtotal': totals.subtotal.round(),
          'discount': totals.discount.round(),
          'total': totals.total.round(),
          'amount_paid': amountPaid,
          'change': change,
          'items': itemPayloads,
        },
        now: now,
      );
      return _loadOrder(txn, orderId);
    });
  }

  @override
  Future<List<PosOrder>> getOrders({required int storeId}) async {
    final db = await _db.database;
    final since = _now().toUtc().subtract(_historyWindow).toIso8601String();
    final rows = await db.query(
      'orders',
      where: "store_id = ? AND (ordered_at >= ? OR sync_state != 'synced')",
      whereArgs: [storeId, since],
      orderBy: 'ordered_at DESC, id DESC',
    );
    final orders = <PosOrder>[];
    for (final row in rows) {
      orders.add(orderFromRows(row, await _itemRows(db, row['id'] as int)));
    }
    return orders;
  }

  @override
  Future<PosOrder> getOrderDetail({required int orderId}) async {
    final db = await _db.database;
    return _loadOrder(db, orderId);
  }

  Future<Map<String, Object?>> _requireOpenSession(
    Transaction txn,
    PlaceOrderRequest request,
  ) async {
    final rows = await txn.query(
      'cashier_sessions',
      where: 'id = ? AND store_id = ? AND status = ?',
      whereArgs: [request.sessionId, request.storeId, 'open'],
      limit: 1,
    );
    if (rows.isEmpty) {
      throw const ApiException('Buka kasir terlebih dahulu di Rekap Kas.');
    }
    requireSyncableSession(rows.first);
    return rows.first;
  }

  OrderTotals _computeTotals(PlaceOrderRequest request) {
    try {
      return OrderTotals.compute(
        items: request.items,
        discount: request.discount,
        paymentMethod: request.paymentMethod,
        amountPaid: request.amountPaid,
      );
    } on ArgumentError catch (error) {
      throw ApiException(
        error.message?.toString() ?? 'Pembayaran tidak valid.',
      );
    }
  }

  Future<int> _nextSequence(Transaction txn, String key) async {
    final rows = await txn.query(
      'counters',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [key],
    );
    if (rows.isEmpty) {
      await txn.insert('counters', {'key': key, 'value': 1});
      return 1;
    }
    final next = (rows.first['value'] as int) + 1;
    await txn.update(
      'counters',
      {'value': next},
      where: 'key = ?',
      whereArgs: [key],
    );
    return next;
  }

  List<Map<String, Object?>> _modifiersJson(CartItem item) {
    if (item.isCustom) return const [];
    return [
      for (final modifier in item.modifiers)
        {
          'modifier_id': modifier.id,
          'name': modifier.name,
          'price_delta': modifier.priceDelta.round(),
          'quantity': modifier.quantity,
        },
    ];
  }

  Future<PosOrder> _loadOrder(DatabaseExecutor executor, int orderId) async {
    final rows = await executor.query(
      'orders',
      where: 'id = ?',
      whereArgs: [orderId],
      limit: 1,
    );
    if (rows.isEmpty) {
      throw const ApiException('Pesanan tidak ditemukan.');
    }
    return orderFromRows(rows.first, await _itemRows(executor, orderId));
  }

  Future<List<Map<String, Object?>>> _itemRows(
    DatabaseExecutor executor,
    int orderId,
  ) {
    return executor.query(
      'order_items',
      where: 'order_id = ?',
      whereArgs: [orderId],
      orderBy: 'id',
    );
  }

  String? _normalizeText(String? value) {
    final text = value?.trim();
    if (text == null || text.isEmpty) return null;
    return text;
  }
}
