import 'package:calon_mantoe/features/cashier/domain/entities/cash_movement.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cashier_session.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cashier_session_summary.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_order.dart';

class CashierSessionPrintSummary {
  const CashierSessionPrintSummary({
    required this.session,
    required this.summary,
    required this.orders,
    required this.cashMovements,
  });

  final CashierSession session;
  final CashierSessionSummary summary;
  final List<PosOrder> orders;
  final List<CashMovement> cashMovements;
}
