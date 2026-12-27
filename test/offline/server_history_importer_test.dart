import 'package:calon_mantoe/core/database/local_database.dart';
import 'package:calon_mantoe/features/cashier/application/server_history_importer.dart';
import 'package:calon_mantoe/features/cashier/data/local/local_cashier_session_repository.dart';
import 'package:calon_mantoe/features/cashier/data/local/local_order_repository.dart';
import 'package:calon_mantoe/features/cashier/data/models/cash_movement_model.dart';
import 'package:calon_mantoe/features/cashier/data/models/cashier_session_model.dart';
import 'package:calon_mantoe/features/cashier/data/models/pos_order_model.dart';
import 'package:calon_mantoe/features/cashier/data/repositories/api_cashier_session_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import 'server_fixtures.dart';
import 'test_database.dart';

class _FakeRemote implements ApiCashierSessionRepository {
  List<Map<String, dynamic>> sessions = [serverSessionJson()];
  final askedFrom = <String>[];
  final orderReads = <int>[];

  @override
  Future<List<CashierSessionModel>> getClosedSessions({
    required int storeId,
    required String fromDate,
  }) async {
    askedFrom.add(fromDate);
    return sessions.map(CashierSessionModel.fromJson).toList();
  }

  @override
  Future<List<PosOrderModel>> getSessionOrders({required int sessionId}) async {
    orderReads.add(sessionId);
    return [PosOrderModel.fromJson(serverOrderJson())];
  }

  @override
  Future<List<CashMovementModel>> getSessionCashMovements({
    required int sessionId,
  }) async {
    return serverMovementsJson().map(CashMovementModel.fromJson).toList();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late LocalDatabase db;
  late _FakeRemote remote;
  late ServerHistoryImporter importer;
  var now = DateTime.utc(2026, 12, 27, 12);

  setUp(() async {
    now = DateTime.utc(2026, 12, 27, 12);
    db = await openTestDatabase();
    remote = _FakeRemote();
    importer = ServerHistoryImporter(db: db, remote: remote, now: () => now);
  });

  test('closed sessions the tablet lacks come in with their orders', () async {
    final imported = await importer.importRecent(storeId: 1);

    expect(imported, 1);
    final sessions = await LocalCashierSessionRepository(
      db,
      () => now,
    ).getSessions(storeId: 1);
    expect(sessions.single.serverId, 7);
    final orders = await LocalOrderRepository(
      db,
      () => now,
    ).getOrders(storeId: 1);
    expect(orders.single.orderNumber, 'ORD-20261227091500-1234');
  });

  test('a session already imported is not read again', () async {
    await importer.importRecent(storeId: 1);

    final second = await importer.importRecent(storeId: 1);

    expect(second, 0);
    expect(remote.orderReads, [7]);
  });

  test('a session the tablet opened is matched by its client id', () async {
    final local = await LocalCashierSessionRepository(
      db,
      () => now,
    ).openSession(storeId: 1, employeeId: 3, openingCash: 500000);
    remote.sessions = [serverSessionJson(id: 70, clientId: local.localId)];

    final imported = await importer.importRecent(storeId: 1);

    expect(imported, 0);
    expect(remote.orderReads, isEmpty);
  });

  test('sessions are asked from the WIB date six days ago', () async {
    // 20:00 UTC is already 28 December in WIB.
    now = DateTime.utc(2026, 12, 27, 20);

    await importer.importRecent(storeId: 1);

    expect(remote.askedFrom, ['2026-12-22']);
  });
}
