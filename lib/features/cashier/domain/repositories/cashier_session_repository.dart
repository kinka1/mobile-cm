import 'package:calon_mantoe/features/cashier/domain/entities/cash_movement.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cashier_session.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cashier_session_print_summary.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cashier_session_summary.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_order.dart';

abstract class CashierSessionRepository {
  Future<CashierSession?> getCurrentSession({required int storeId});

  Future<List<CashierSession>> getSessions({
    required int storeId,
    String? status,
    int perPage = 100,
  });

  Future<CashierSessionSummary> getSummary({required int sessionId});

  Future<CashierSessionPrintSummary> getPrintSummary({required int sessionId});

  Future<List<PosOrder>> getOrders({required int sessionId, int perPage = 100});

  Future<void> addCashMovement({
    required int sessionId,
    required String type,
    required double amount,
    String? category,
    String? description,
  });

  Future<List<CashMovement>> getCashMovements({
    required int sessionId,
    int perPage = 100,
  });

  Future<CashierSession> openSession({
    required int storeId,
    required int employeeId,
    required double openingCash,
    String? openingNotes,
    String? employeeName,
    String? storeName,
  });

  Future<CashierSession> closeSession({
    required int sessionId,
    required double closingCash,
    String? closingNotes,
  });
}
