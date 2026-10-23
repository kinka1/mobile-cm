import 'dart:convert';

import 'package:calon_mantoe/core/database/local_database.dart';
import 'package:calon_mantoe/core/network/api_exception.dart';
import 'package:calon_mantoe/features/cashier/data/local/local_cashier_session_repository.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cashier_session.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_database.dart';

void main() {
  late LocalDatabase db;
  late LocalCashierSessionRepository repository;
  final now = DateTime.utc(2026, 10, 11, 3);

  setUp(() async {
    db = await openTestDatabase();
    repository = LocalCashierSessionRepository(db, () => now);
  });

  Future<List<Map<String, Object?>>> outbox() async {
    final database = await db.database;
    return database.query('outbox', orderBy: 'id');
  }

  Future<void> insertCashOrder(int sessionId, int total) async {
    final database = await db.database;
    await database.insert('orders', {
      'local_id': 'order-$total',
      'session_id': sessionId,
      'store_id': 1,
      'employee_id': 3,
      'client_order_number': 'T1-261011-0001',
      'order_type': 'takeaway',
      'payment_method': 'cash',
      'subtotal': total,
      'discount': 0,
      'total': total,
      'amount_paid': total,
      'change_amount': 0,
      'ordered_at': now.toIso8601String(),
    });
  }

  Future<int> openSession() async {
    final session = await repository.openSession(
      storeId: 1,
      employeeId: 3,
      openingCash: 500000,
    );
    return session.id;
  }

  test('open session writes the session and queues session_open', () async {
    final session = await repository.openSession(
      storeId: 1,
      employeeId: 3,
      openingCash: 500000,
      openingNotes: 'Shift pagi',
      employeeName: 'Rina',
      storeName: 'Outlet A',
    );

    expect(session.status, 'open');
    expect(session.openingCash, 500000);
    expect(session.employeeName, 'Rina');
    final database = await db.database;
    expect(await database.query('cashier_sessions'), hasLength(1));
    final rows = await outbox();
    expect(rows, hasLength(1));
    expect(rows.single['type'], 'session_open');
    expect(rows.single['entity_local_id'], session.localId);
    expect(rows.single['session_local_id'], session.localId);
    final payload =
        jsonDecode(rows.single['payload_json'] as String)
            as Map<String, dynamic>;
    expect(payload['opening_cash'], 500000);
    expect(payload['opening_notes'], 'Shift pagi');
    expect(payload['store_id'], 1);
    expect(payload['employee_id'], 3);
    expect(payload['opened_at'], now.toIso8601String());
  });

  test('second open session for the same employee is refused', () async {
    await openSession();

    await expectLater(
      openSession(),
      throwsA(
        isA<ApiException>().having(
          (e) => e.message,
          'message',
          'Masih ada sesi kasir yang terbuka.',
        ),
      ),
    );
    expect(await outbox(), hasLength(1));
  });

  test('session survives reopening the database', () async {
    final id = await openSession();

    final reopened = LocalCashierSessionRepository(db, () => now);
    final current = await reopened.getCurrentSession(storeId: 1, employeeId: 3);

    expect(current?.id, id);
    expect(current?.isOpen, isTrue);
  });

  test('the current session is the signed-in employee\'s own', () async {
    final id = await openSession();

    expect(
      await repository.getCurrentSession(storeId: 1, employeeId: 4),
      isNull,
    );
    expect(
      (await repository.getCurrentSession(storeId: 1, employeeId: 3))?.id,
      id,
    );
  });

  test('another employee\'s open session does not block an import', () async {
    await openSession();

    await db.transaction(
      (txn) => repository.importOpenSession(
        txn,
        const CashierSession(
          id: 90,
          storeId: 1,
          employeeId: 4,
          openingCash: 200000,
          status: 'open',
          openedAt: '2026-10-11T02:00:00.000Z',
        ),
      ),
    );

    final imported = await repository.getCurrentSession(
      storeId: 1,
      employeeId: 4,
    );
    expect(imported?.serverId, 90);
    expect(imported?.openingCash, 200000);
  });

  test('cash movement into closed session is refused', () async {
    final id = await openSession();
    await repository.closeSession(sessionId: id, closingCash: 500000);

    await expectLater(
      repository.addCashMovement(sessionId: id, type: 'cash_in', amount: 1000),
      throwsA(
        isA<ApiException>().having(
          (e) => e.message,
          'message',
          'Sesi kasir sudah ditutup.',
        ),
      ),
    );
  });

  test('cash movement is stored and queued', () async {
    final id = await openSession();
    await repository.addCashMovement(
      sessionId: id,
      type: 'cash_in',
      amount: 50000,
      category: ' Deposit ',
      description: '',
    );

    final movements = await repository.getCashMovements(sessionId: id);
    expect(movements.single.amount, 50000);
    expect(movements.single.category, 'Deposit');
    expect(movements.single.description, isNull);
    final last = (await outbox()).last;
    expect(last['type'], 'cash_movement');
    final payload =
        jsonDecode(last['payload_json'] as String) as Map<String, dynamic>;
    expect(payload['amount'], 50000);
    expect(payload['type'], 'cash_in');
    expect(payload['session_server_id'], isNull);
  });

  test(
    'close session stores the local summary and queues session_close last',
    () async {
      final id = await openSession();
      await insertCashOrder(id, 22000);
      await repository.addCashMovement(
        sessionId: id,
        type: 'cash_out',
        amount: 20000,
      );

      final closed = await repository.closeSession(
        sessionId: id,
        closingCash: 500000,
        closingNotes: 'Selesai',
      );

      expect(closed.status, 'closed');
      final database = await db.database;
      final row = (await database.query('cashier_sessions')).single;
      expect(row['expected_cash'], 502000);
      expect(row['cash_difference'], -2000);
      expect(row['closing_cash'], 500000);
      expect(row['status'], 'closed');
      expect(row['sync_state'], 'pending');
      expect(row['closed_at'], now.toIso8601String());
      final last = (await outbox()).last;
      expect(last['type'], 'session_close');
      expect(last['entity_local_id'], isNot(row['local_id']));
      expect(last['session_local_id'], row['local_id']);
      final payload =
          jsonDecode(last['payload_json'] as String) as Map<String, dynamic>;
      final summary = payload['client_summary'] as Map<String, dynamic>;
      expect(summary['order_count'], 1);
      expect(summary['expected_cash'], 502000);
      expect(summary['cash_sales'], 22000);
      expect(summary['non_cash_sales'], 0);
      expect(summary['cash_out'], 20000);
      expect(payload['closing_cash'], 500000);
    },
  );

  test('print summary uses local orders and movements', () async {
    final id = await openSession();
    await insertCashOrder(id, 22000);
    await repository.addCashMovement(
      sessionId: id,
      type: 'cash_in',
      amount: 5000,
    );

    final printSummary = await repository.getPrintSummary(sessionId: id);

    expect(printSummary.session.id, id);
    expect(printSummary.orders, hasLength(1));
    expect(printSummary.orders.single.orderNumber, 'T1-261011-0001');
    expect(printSummary.cashMovements, hasLength(1));
    expect(printSummary.summary.expectedCash, 527000);
    expect(printSummary.summary.totalOrders, 1);
  });

  test('a long shift lists every order and cash movement', () async {
    final id = await openSession();
    for (var i = 0; i < 120; i++) {
      await insertCashOrder(id, 1000 + i);
      await repository.addCashMovement(
        sessionId: id,
        type: 'cash_in',
        amount: 500,
      );
    }

    expect(await repository.getOrders(sessionId: id), hasLength(120));
    expect(await repository.getCashMovements(sessionId: id), hasLength(120));
  });

  test('sessions list is newest first and filtered by status', () async {
    final first = await openSession();
    await repository.closeSession(sessionId: first, closingCash: 500000);
    final later = LocalCashierSessionRepository(
      db,
      () => now.add(const Duration(hours: 1)),
    );
    final second = await later.openSession(
      storeId: 1,
      employeeId: 3,
      openingCash: 1000,
    );

    final all = await repository.getSessions(storeId: 1);
    expect(all.map((s) => s.id), [second.id, first]);
    final open = await repository.getSessions(storeId: 1, status: 'open');
    expect(open.map((s) => s.id), [second.id]);
    expect(await repository.getSessions(storeId: 2), isEmpty);
  });
}
