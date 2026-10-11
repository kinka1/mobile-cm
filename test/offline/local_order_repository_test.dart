import 'dart:convert';

import 'package:calon_mantoe/core/database/local_database.dart';
import 'package:calon_mantoe/core/network/api_exception.dart';
import 'package:calon_mantoe/features/cashier/data/local/local_cashier_session_repository.dart';
import 'package:calon_mantoe/features/cashier/data/local/local_order_repository.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cart_item.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/place_order_request.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_modifier.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/product.dart';
import 'package:flutter_test/flutter_test.dart';

import 'backend_totals.dart';
import 'test_database.dart';

void main() {
  late LocalDatabase db;
  late LocalOrderRepository repository;
  late LocalCashierSessionRepository sessions;
  var now = DateTime.utc(2026, 10, 11, 3);

  setUp(() async {
    now = DateTime.utc(2026, 10, 11, 3);
    db = await openTestDatabase();
    repository = LocalOrderRepository(db, () => now);
    sessions = LocalCashierSessionRepository(db, () => now);
  });

  Future<int> openSession({int storeId = 1}) async {
    final session = await sessions.openSession(
      storeId: storeId,
      employeeId: 3,
      openingCash: 500000,
    );
    return session.id;
  }

  const extraShot = PosModifier(
    id: 5,
    name: 'Extra shot',
    priceDelta: 3000,
    quantity: 1,
  );

  CartItem jeruk({List<PosModifier> modifiers = const []}) => CartItem(
    product: const Product(
      id: 10,
      initials: 'JY',
      name: 'Jeruk Yakult',
      price: 'Rp11.000',
      priceAmount: 11000,
    ),
    quantity: 2,
    notes: 'less ice',
    modifiers: modifiers,
  );

  CartItem sambal() =>
      CartItem.custom(name: 'Tambahan sambal', unitPrice: 3000, quantity: 1);

  PlaceOrderRequest request(
    int sessionId, {
    List<CartItem>? items,
    int? savedCartId,
    int storeId = 1,
    String paymentMethod = 'cash',
  }) {
    return PlaceOrderRequest(
      storeId: storeId,
      employeeId: 3,
      sessionId: sessionId,
      orderType: 'dine_in_cashier',
      paymentMethod: paymentMethod,
      discount: 3000,
      amountPaid: paymentMethod == 'cash' ? 50000 : null,
      tableLabel: 'Meja 4',
      customerName: 'Andi',
      items: items ?? [jeruk(), sambal()],
      savedCartId: savedCartId,
    );
  }

  Future<List<Map<String, Object?>>> rows(String table) async {
    final database = await db.database;
    return database.query(table, orderBy: table == 'counters' ? 'key' : 'id');
  }

  Future<Map<String, dynamic>> lastOrderPayload() async {
    final outbox = (await rows(
      'outbox',
    )).where((row) => row['type'] == 'order');
    return jsonDecode(outbox.last['payload_json'] as String)
        as Map<String, dynamic>;
  }

  test(
    'placeOrder saves order items and queues the order atomically',
    () async {
      final sessionId = await openSession();

      final order = await repository.placeOrder(request(sessionId));

      expect(await rows('orders'), hasLength(1));
      expect(await rows('order_items'), hasLength(2));
      final outbox = (await rows(
        'outbox',
      )).where((row) => row['type'] == 'order');
      expect(outbox, hasLength(1));
      final payload = await lastOrderPayload();
      expect(payload['total'], 22000);
      expect(payload['client_order_number'], 'T1-261011-0001');
      expect(payload['subtotal'], 25000);
      expect(payload['discount'], 3000);
      expect(payload['amount_paid'], 50000);
      expect(payload['change'], 28000);
      expect(payload['employee_id'], 3);
      expect(payload['store_id'], 1);
      expect(payload['order_type'], 'dine_in_cashier');
      expect(payload['table_label'], 'Meja 4');
      expect(payload['customer_name'], 'Andi');
      expect(payload['payment_method'], 'cash');
      expect(payload['ordered_at'], now.toIso8601String());
      final session = (await rows('cashier_sessions')).single;
      expect(payload['session_local_id'], session['local_id']);
      expect(payload['session_server_id'], isNull);
      expect(outbox.single['entity_local_id'], order.localId);
      expect(outbox.single['session_local_id'], session['local_id']);

      expect(order.id, (await rows('orders')).single['id']);
      expect(order.orderNumber, 'T1-261011-0001');
      expect(order.clientOrderNumber, 'T1-261011-0001');
      expect(order.paymentStatus, 'paid');
      expect(order.orderStatus, 'preparing');
      expect(order.createdAt, now.toIso8601String());
      expect(order.totalAmount, 22000);
      expect(order.changeAmount, 28000);
    },
  );

  test('placeOrder returns details with items and modifiers', () async {
    final sessionId = await openSession();

    final order = await repository.placeOrder(
      request(
        sessionId,
        items: [
          jeruk(modifiers: [extraShot]),
          sambal(),
        ],
      ),
    );

    expect(order.details, hasLength(2));
    final menu = order.details[0];
    expect(menu.productId, 10);
    expect(menu.productName, 'Jeruk Yakult');
    expect(menu.quantity, 2);
    expect(menu.unitPrice, 11000);
    expect(menu.subtotal, 28000);
    expect(menu.notes, 'less ice');
    expect(menu.modifiers, hasLength(1));
    expect(menu.modifiers.single.id, 5);
    expect(menu.modifiers.single.name, 'Extra shot');
    expect(menu.modifiers.single.priceDelta, 3000);
    expect(menu.modifiers.single.quantity, 1);
    final custom = order.details[1];
    expect(custom.productId, 0);
    expect(custom.productName, 'Tambahan sambal');
    expect(custom.modifiers, isEmpty);
  });

  test('placeOrder numbers orders per store per WIB day', () async {
    final sessionId = await openSession();
    final first = await repository.placeOrder(request(sessionId));
    final second = await repository.placeOrder(request(sessionId));
    expect(first.clientOrderNumber, 'T1-261011-0001');
    expect(second.clientOrderNumber, 'T1-261011-0002');

    now = DateTime.utc(2026, 10, 11, 23, 30);
    final nextDay = await repository.placeOrder(request(sessionId));
    expect(nextDay.clientOrderNumber, 'T1-261012-0001');

    final otherStore = await openSession(storeId: 2);
    final other = await repository.placeOrder(request(otherStore, storeId: 2));
    expect(other.clientOrderNumber, 'T2-261012-0001');
  });

  test('placeOrder payload carries custom items and modifiers', () async {
    final sessionId = await openSession();

    await repository.placeOrder(
      request(
        sessionId,
        items: [
          jeruk(modifiers: [extraShot]),
          sambal(),
        ],
      ),
    );

    final items = (await lastOrderPayload())['items'] as List<dynamic>;
    expect(items[0]['type'], 'menu');
    expect(items[0]['product_id'], 10);
    expect(items[0]['unit_price'], 11000);
    expect(items[0]['notes'], 'less ice');
    expect(items[0]['modifiers'][0], {
      'modifier_id': 5,
      'name': 'Extra shot',
      'price_delta': 3000,
      'quantity': 1,
    });
    expect(items[1], {
      'type': 'custom',
      'product_id': null,
      'name': 'Tambahan sambal',
      'unit_price': 3000,
      'quantity': 1,
      'notes': null,
      'modifiers': <dynamic>[],
    });
  });

  test(
    'placeOrder payload with a .5 discount passes the backend check',
    () async {
      final sessionId = await openSession();

      await repository.placeOrder(
        PlaceOrderRequest(
          storeId: 1,
          employeeId: 3,
          sessionId: sessionId,
          orderType: 'takeaway',
          paymentMethod: 'cash',
          // 15% of 1250 is 187.5.
          discount: 1250 * 15 / 100,
          amountPaid: 2000,
          items: [CartItem.custom(name: 'Kopi', unitPrice: 1250, quantity: 1)],
        ),
      );

      final payload = await lastOrderPayload();
      expect(payload['subtotal'], 1250);
      expect(payload['discount'], 188);
      expect(payload['total'], 1062);
      expect(payload['amount_paid'], 2000);
      expect(payload['change'], 938);
      for (final key in ['subtotal', 'discount', 'total', 'amount_paid']) {
        expect(payload[key], isA<int>(), reason: key);
      }
      expect(payload['change'], isA<int>());
      expect(backendAcceptsTotals(payload), isTrue);
      final order = (await rows('orders')).single;
      expect(order['discount'], 188);
      expect(order['total'], 1062);
      expect(order['change_amount'], 938);
    },
  );

  test('placeOrder rounds unit prices and modifier deltas first', () async {
    final sessionId = await openSession();
    const honey = PosModifier(id: 6, name: 'Madu', priceDelta: 1500.5);

    await repository.placeOrder(
      PlaceOrderRequest(
        storeId: 1,
        employeeId: 3,
        sessionId: sessionId,
        orderType: 'takeaway',
        paymentMethod: 'cash',
        discount: 0,
        amountPaid: 30000,
        items: [
          jeruk(modifiers: [honey]),
        ],
      ),
    );

    final payload = await lastOrderPayload();
    // 11000 x 2 + 1501 x 1 x 2, as the server recomputes it.
    expect(payload['subtotal'], 25002);
    expect(payload['total'], 25002);
    expect(payload['change'], 4998);
    expect(backendAcceptsTotals(payload), isTrue);
    expect((await rows('order_items')).single['subtotal'], 25002);
  });

  test('placeOrder leaves amount_paid and change null for non-cash', () async {
    final sessionId = await openSession();

    await repository.placeOrder(request(sessionId, paymentMethod: 'qris'));

    final payload = await lastOrderPayload();
    expect(payload['amount_paid'], isNull);
    expect(payload['change'], isNull);
    expect(payload['payment_method'], 'qris');
  });

  test('placeOrder deletes the paid table cart', () async {
    final sessionId = await openSession();
    final database = await db.database;
    final cartId = await database.insert('carts', {
      'store_id': 1,
      'name': 'Meja 4',
      'created_at': now.toIso8601String(),
      'updated_at': now.toIso8601String(),
    });
    await database.insert('cart_items', {
      'cart_id': cartId,
      'position': 0,
      'type': 'custom',
      'name': 'x',
      'unit_price': 1,
      'quantity': 1,
      'modifiers_json': '[]',
    });

    await repository.placeOrder(request(sessionId, savedCartId: cartId));

    expect(await rows('carts'), isEmpty);
    expect(await rows('cart_items'), isEmpty);
  });

  test(
    'placeOrder without an open session is refused and writes nothing',
    () async {
      final sessionId = await openSession();
      await sessions.closeSession(sessionId: sessionId, closingCash: 500000);

      await expectLater(
        repository.placeOrder(request(sessionId)),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            'Buka kasir terlebih dahulu di Rekap Kas.',
          ),
        ),
      );
      await expectLater(
        repository.placeOrder(request(999)),
        throwsA(isA<ApiException>()),
      );

      expect(await rows('orders'), isEmpty);
      expect(await rows('order_items'), isEmpty);
      expect(await rows('counters'), isEmpty);
      expect(
        (await rows('outbox')).where((row) => row['type'] == 'order'),
        isEmpty,
      );
    },
  );

  test('placeOrder refuses a session of another store', () async {
    final sessionId = await openSession(storeId: 2);

    await expectLater(
      repository.placeOrder(request(sessionId, storeId: 1)),
      throwsA(isA<ApiException>()),
    );
    expect(await rows('orders'), isEmpty);
  });

  test('placeOrder refuses underpayment and writes nothing', () async {
    final sessionId = await openSession();
    final underpaid = PlaceOrderRequest(
      storeId: 1,
      employeeId: 3,
      sessionId: sessionId,
      orderType: 'takeaway',
      paymentMethod: 'cash',
      discount: 0,
      amountPaid: 1000,
      items: [jeruk()],
    );

    await expectLater(
      repository.placeOrder(underpaid),
      throwsA(
        isA<ApiException>().having(
          (e) => e.message,
          'message',
          'Pembayaran kurang',
        ),
      ),
    );
    expect(await rows('orders'), isEmpty);
    expect(await rows('counters'), isEmpty);
  });

  test('placeOrder rolls back when the outbox write fails', () async {
    final sessionId = await openSession();
    final database = await db.database;
    await database.execute(
      "CREATE TRIGGER fail_order_outbox BEFORE INSERT ON outbox "
      "WHEN NEW.type = 'order' BEGIN SELECT RAISE(ABORT, 'boom'); END",
    );

    await expectLater(
      repository.placeOrder(request(sessionId)),
      throwsA(anything),
    );

    expect(await rows('orders'), isEmpty);
    expect(await rows('order_items'), isEmpty);
    expect(await rows('counters'), isEmpty);
  });

  test('getOrders and getOrderDetail read the local orders', () async {
    final sessionId = await openSession();
    final placed = await repository.placeOrder(request(sessionId));

    final orders = await repository.getOrders(storeId: 1);
    expect(orders.single.id, placed.id);
    expect(orders.single.details, hasLength(2));
    expect(await repository.getOrders(storeId: 2), isEmpty);

    final detail = await repository.getOrderDetail(orderId: placed.id);
    expect(detail.orderNumber, 'T1-261011-0001');
    await expectLater(
      repository.getOrderDetail(orderId: 999),
      throwsA(isA<ApiException>()),
    );
  });
}
