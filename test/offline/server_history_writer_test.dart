import 'package:calon_mantoe/core/database/local_database.dart';
import 'package:calon_mantoe/features/cashier/data/local/local_cashier_session_repository.dart';
import 'package:calon_mantoe/features/cashier/data/local/local_order_repository.dart';
import 'package:calon_mantoe/features/cashier/data/local/server_history_writer.dart';
import 'package:calon_mantoe/features/cashier/data/models/cash_movement_model.dart';
import 'package:calon_mantoe/features/cashier/data/models/cashier_session_model.dart';
import 'package:calon_mantoe/features/cashier/data/models/pos_order_model.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cart_item.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/place_order_request.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/temp_order_number.dart';
import 'package:calon_mantoe/features/sync/domain/entities/sync_state.dart';
import 'package:flutter_test/flutter_test.dart';

import 'server_fixtures.dart';
import 'test_database.dart';

void main() {
  late LocalDatabase db;
  late LocalCashierSessionRepository sessions;
  late LocalOrderRepository orders;
  const writer = ServerHistoryWriter();
  final now = DateTime.utc(2026, 12, 27, 12);

  setUp(() async {
    db = await openTestDatabase();
    sessions = LocalCashierSessionRepository(db, () => now);
    orders = LocalOrderRepository(db, () => now);
  });

  Future<int> importClosedSession({List<Map<String, dynamic>>? orderJson}) {
    return db.transaction((txn) async {
      final sessionId = await writer.insertClosedSession(
        txn,
        CashierSessionModel.fromJson(serverSessionJson()),
      );
      await writer.insertOrders(
        txn,
        sessionId: sessionId,
        orders: (orderJson ?? [serverOrderJson()])
            .map(PosOrderModel.fromJson)
            .toList(),
      );
      await writer.insertCashMovements(
        txn,
        sessionId: sessionId,
        movements: serverMovementsJson()
            .map(CashMovementModel.fromJson)
            .toList(),
      );
      return sessionId;
    });
  }

  test(
    'a closed server session is stored with its orders and cash movements',
    () async {
      final sessionId = await importClosedSession();

      final stored = await sessions.getSessions(storeId: 1);
      expect(stored, hasLength(1));
      expect(stored.single.serverId, 7);
      expect(stored.single.status, 'closed');
      expect(stored.single.syncState, SyncState.synced);
      expect(stored.single.closingCash, 585000);
      expect(stored.single.employeeName, 'Rendra');

      final summary = await sessions.getSummary(sessionId: sessionId);
      expect(summary.openingCash, 500000);
      expect(summary.cashSales, 42000);
      expect(summary.cashIn, 100000);
      expect(summary.cashOut, 50000);
      expect(summary.expectedCash, 592000);
      expect(summary.totalOrders, 1);

      final order = (await orders.getOrders(storeId: 1)).single;
      expect(order.orderNumber, 'ORD-20261227091500-1234');
      expect(order.clientOrderNumber, 'T1-261227-0012');
      expect(order.syncState, SyncState.synced);
      expect(order.totalAmount, 42000);
      expect(order.amountPaid, 50000);
      expect(order.changeAmount, 8000);
      expect(order.tableLabel, 'Meja 5');
      expect(order.customerName, 'Nisa');
      expect(order.details, hasLength(2));
      expect(order.details.first.productName, 'Kopi Susu');
      expect(order.details.first.unitPrice, 18000);
      expect(order.details.first.modifiers.single.priceDelta, 1500);
      expect(order.details.last.productName, 'Parkir');

      final database = await db.database;
      expect(await database.query('outbox'), isEmpty);
      final types = await database.query(
        'order_items',
        columns: ['type'],
        orderBy: 'id',
      );
      expect(types.map((row) => row['type']), ['menu', 'custom']);
    },
  );

  test('an order already held by server id is not stored twice', () async {
    final sessionId = await importClosedSession();

    final added = await db.transaction(
      (txn) => writer.insertOrders(
        txn,
        sessionId: sessionId,
        orders: [PosOrderModel.fromJson(serverOrderJson())],
      ),
    );

    expect(added, 0);
    expect(await orders.getOrders(storeId: 1), hasLength(1));
  });

  test('an order the tablet made is matched by its client id', () async {
    final session = await sessions.openSession(
      storeId: 1,
      employeeId: 3,
      openingCash: 500000,
    );
    final local = await orders.placeOrder(
      PlaceOrderRequest(
        storeId: 1,
        employeeId: 3,
        sessionId: session.id,
        orderType: 'takeaway',
        paymentMethod: 'cash',
        discount: 0,
        amountPaid: 5000,
        items: [CartItem.custom(name: 'Parkir', unitPrice: 3000, quantity: 1)],
      ),
    );

    final added = await db.transaction(
      (txn) => writer.insertOrders(
        txn,
        sessionId: session.id,
        orders: [
          PosOrderModel.fromJson(serverOrderJson(clientId: local.localId)),
        ],
      ),
    );

    expect(added, 0);
    expect(await orders.getOrders(storeId: 1), hasLength(1));
  });

  test('an imported temporary number moves the day counter past it', () async {
    final session = await sessions.openSession(
      storeId: 1,
      employeeId: 3,
      openingCash: 500000,
    );
    await db.transaction(
      (txn) => writer.insertOrders(
        txn,
        sessionId: session.id,
        orders: [PosOrderModel.fromJson(serverOrderJson())],
      ),
    );

    final next = await orders.placeOrder(
      PlaceOrderRequest(
        storeId: 1,
        employeeId: 3,
        sessionId: session.id,
        orderType: 'takeaway',
        paymentMethod: 'cash',
        discount: 0,
        amountPaid: 5000,
        items: [CartItem.custom(name: 'Parkir', unitPrice: 3000, quantity: 1)],
      ),
    );

    expect(next.clientOrderNumber, 'T1-261227-0013');
  });

  test('a session is found by its server id or by its client id', () async {
    final sessionId = await db.transaction(
      (txn) => writer.insertClosedSession(
        txn,
        CashierSessionModel.fromJson(serverSessionJson(clientId: 'uuid-7')),
      ),
    );
    final database = await db.database;

    expect(await writer.findSession(database, serverId: 7), sessionId);
    expect(
      await writer.findSession(database, serverId: 99, clientId: 'uuid-7'),
      sessionId,
    );
    expect(await writer.findSession(database, serverId: 99), isNull);
  });

  group('parseTempOrderNumber', () {
    test('reads the counter key and sequence of a temporary number', () {
      final parsed = parseTempOrderNumber('T3-261227-0012');

      expect(parsed?.counterKey, 'order_seq:3:2026-12-27');
      expect(parsed?.sequence, 12);
    });

    test('ignores a server order number', () {
      expect(parseTempOrderNumber('ORD-20261227091500-1234'), isNull);
    });
  });
}
