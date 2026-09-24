class CashierSessionSummary {
  const CashierSessionSummary({
    required this.cashierSessionId,
    required this.storeId,
    required this.employeeId,
    required this.status,
    required this.openedAt,
    required this.openingCash,
    required this.cashSales,
    required this.qrisSales,
    required this.transferSales,
    required this.cashIn,
    required this.cashOut,
    required this.expectedCash,
    required this.totalOrders,
    this.closedAt,
    this.closingCash,
    this.cashDifference,
  });

  final int cashierSessionId;
  final int storeId;
  final int employeeId;
  final String status;
  final String openedAt;
  final String? closedAt;
  final double openingCash;
  final double cashSales;
  final double qrisSales;
  final double transferSales;
  final double cashIn;
  final double cashOut;
  final double expectedCash;
  final double? closingCash;
  final double? cashDifference;
  final int totalOrders;
}
