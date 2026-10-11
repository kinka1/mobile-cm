import 'package:calon_mantoe/features/cashier/domain/entities/cart_item.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cash_movement.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cashier_session.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/order_totals.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_order.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/session_summary_calculator.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/temp_order_number.dart';
import 'package:calon_mantoe/features/sync/domain/entities/sync_state.dart';
import 'package:flutter_test/flutter_test.dart';

import 'backend_totals.dart';

PosOrder _order(String method, double total) => PosOrder(
  id: 1,
  orderNumber: 'X',
  subtotal: total,
  discount: 0,
  totalAmount: total,
  paymentMethod: method,
  paymentStatus: 'paid',
  orderStatus: 'preparing',
  details: const [],
);

CashMovement _move(String type, double amount) =>
    CashMovement(id: 1, cashierSessionId: 1, type: type, amount: amount);

void main() {
  final items = [
    CartItem.custom(name: 'A', unitPrice: 10000, quantity: 2),
    CartItem.custom(name: 'B', unitPrice: 5000, quantity: 1),
  ];

  test('order totals clamp discount and compute change', () {
    final totals = OrderTotals.compute(
      items: items,
      discount: 30000,
      paymentMethod: 'cash',
      amountPaid: 0,
    );
    expect(totals.subtotal, 25000);
    expect(totals.discount, 25000);
    expect(totals.total, 0);
    expect(totals.changeAmount, 0);
  });

  test('order totals mirror the backend check in whole rupiah', () {
    final kopi = CartItem.custom(name: 'Kopi', unitPrice: 1250, quantity: 1);
    final totals = OrderTotals.compute(
      items: [kopi],
      // 15% of 1250 is 187.5.
      discount: 1250 * 15 / 100,
      paymentMethod: 'cash',
      amountPaid: 2000,
    );

    expect(totals.subtotal, 1250);
    expect(totals.discount, 188);
    expect(totals.total, 1062);
    expect(totals.amountPaid, 2000);
    expect(totals.changeAmount, 938);
    expect(
      backendAcceptsTotals({
        'payment_method': 'cash',
        'subtotal': totals.subtotal,
        'discount': totals.discount,
        'total': totals.total,
        'amount_paid': totals.amountPaid,
        'change': totals.changeAmount,
        'items': [
          {'unit_price': 1250, 'quantity': 1, 'modifiers': <dynamic>[]},
        ],
      }),
      isTrue,
    );
  });

  test('order totals use the rounded unit price of each line', () {
    // The payload carries unit_price 1000, so the server counts 5 x 1000.
    final totals = OrderTotals.compute(
      items: [CartItem.custom(name: 'Es', unitPrice: 1000.4, quantity: 5)],
      discount: 0,
      paymentMethod: 'qris',
    );

    expect(totals.subtotal, 5000);
    expect(totals.total, 5000);
  });

  test('order totals preview never throws and flags underpayment', () {
    final totals = OrderTotals.preview(
      items: items,
      discount: 3000,
      paymentMethod: 'cash',
      amountPaid: 20000,
    );

    expect(totals.total, 22000);
    expect(totals.changeAmount, -2000);
    expect(totals.isUnderpaid, isTrue);
  });

  test('cash payment below total throws', () {
    expect(
      () => OrderTotals.compute(
        items: items,
        discount: 3000,
        paymentMethod: 'cash',
        amountPaid: 20000,
      ),
      throwsArgumentError,
    );
  });

  test('non cash payment has no amount paid', () {
    final totals = OrderTotals.compute(
      items: items,
      discount: 0,
      paymentMethod: 'qris',
      amountPaid: 30000,
    );
    expect(totals.amountPaid, isNull);
    expect(totals.changeAmount, isNull);
    expect(totals.total, 25000);
  });

  test('temp order number uses the WIB date', () {
    final at = DateTime.utc(2026, 10, 11, 23, 30);
    expect(
      formatTempOrderNumber(storeId: 1, orderedAtUtc: at, sequence: 1),
      'T1-261012-0001',
    );
    expect(
      tempOrderCounterKey(storeId: 1, orderedAtUtc: at),
      'order_seq:1:2026-10-12',
    );
  });

  test('sync state parse falls back to pending', () {
    expect(SyncState.parse('failed'), SyncState.failed);
    expect(SyncState.parse('???'), SyncState.pending);
  });

  test('session summary follows the expected cash formula', () {
    const session = CashierSession(
      id: 4,
      serverId: 99,
      storeId: 1,
      employeeId: 2,
      openingCash: 500000,
      status: 'open',
      openedAt: '2026-10-11T01:00:00Z',
    );
    final summary = computeSessionSummary(
      session: session,
      orders: [
        _order('cash', 22000),
        _order('cash', 10000),
        _order('qris', 15000),
        _order('transfer', 5000),
      ],
      movements: [_move('cash_in', 50000), _move('cash_out', 20000)],
    );
    expect(summary.cashierSessionId, 4);
    expect(summary.cashSales, 32000);
    expect(summary.qrisSales, 15000);
    expect(summary.transferSales, 5000);
    expect(summary.cashIn, 50000);
    expect(summary.cashOut, 20000);
    expect(summary.expectedCash, 562000);
    expect(summary.totalOrders, 4);
    expect(summary.cashDifference, isNull);
  });
}
