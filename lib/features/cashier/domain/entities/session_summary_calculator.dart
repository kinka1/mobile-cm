import 'package:calon_mantoe/features/cashier/domain/entities/cash_movement.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cashier_session.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cashier_session_summary.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_order.dart';

CashierSessionSummary computeSessionSummary({
  required CashierSession session,
  required List<PosOrder> orders,
  required List<CashMovement> movements,
}) {
  double salesBy(String method) => orders
      .where((order) => order.paymentMethod == method)
      .fold<double>(0, (sum, order) => sum + order.totalAmount);
  double movementsOf(String type) => movements
      .where((movement) => movement.type == type)
      .fold<double>(0, (sum, movement) => sum + movement.amount);

  final cashSales = salesBy('cash');
  final cashIn = movementsOf('cash_in');
  final cashOut = movementsOf('cash_out');
  final expectedCash = session.openingCash + cashSales + cashIn - cashOut;
  final closingCash = session.closingCash;

  return CashierSessionSummary(
    cashierSessionId: session.serverId ?? session.id,
    storeId: session.storeId,
    employeeId: session.employeeId,
    status: session.status,
    openedAt: session.openedAt,
    closedAt: session.closedAt,
    openingCash: session.openingCash,
    cashSales: cashSales,
    qrisSales: salesBy('qris'),
    transferSales: salesBy('transfer'),
    cashIn: cashIn,
    cashOut: cashOut,
    expectedCash: expectedCash,
    closingCash: closingCash,
    cashDifference: closingCash == null ? null : closingCash - expectedCash,
    totalOrders: orders.length,
  );
}
