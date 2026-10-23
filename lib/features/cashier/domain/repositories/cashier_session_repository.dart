import 'package:calon_mantoe/features/cashier/domain/entities/cash_movement.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cashier_session.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cashier_session_print_summary.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cashier_session_summary.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_order.dart';

abstract class CashierSessionRepository {
  /// The open session of [employeeId] in [storeId], if any.
  Future<CashierSession?> getCurrentSession({
    required int storeId,
    required int employeeId,
  });

  Future<List<CashierSession>> getSessions({
    required int storeId,
    String? status,
    int perPage = 100,
  });

  Future<CashierSessionSummary> getSummary({required int sessionId});

  Future<CashierSessionPrintSummary> getPrintSummary({required int sessionId});

  /// Every order of the session, newest first.
  Future<List<PosOrder>> getOrders({required int sessionId});

  Future<void> addCashMovement({
    required int sessionId,
    required String type,
    required double amount,
    String? category,
    String? description,
  });

  /// Every cash movement of the session, newest first.
  Future<List<CashMovement>> getCashMovements({required int sessionId});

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
