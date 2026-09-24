import 'package:calon_mantoe/features/cashier/domain/entities/cashier_session_summary.dart';

class CashierSessionSummaryModel {
  const CashierSessionSummaryModel({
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

  factory CashierSessionSummaryModel.fromJson(Map<String, dynamic> json) {
    return CashierSessionSummaryModel(
      cashierSessionId: _readInt(json['cashier_session_id']),
      storeId: _readInt(json['store_id']),
      employeeId: _readInt(json['employee_id']),
      status: json['status']?.toString() ?? '-',
      openedAt: json['opened_at']?.toString() ?? '-',
      closedAt: json['closed_at']?.toString(),
      openingCash: _readDouble(json['opening_cash']),
      cashSales: _readDouble(json['cash_sales']),
      qrisSales: _readDouble(json['qris_sales']),
      transferSales: _readDouble(json['transfer_sales']),
      cashIn: _readDouble(json['cash_in']),
      cashOut: _readDouble(json['cash_out']),
      expectedCash: _readDouble(json['expected_cash']),
      closingCash: _readNullableDouble(json['closing_cash']),
      cashDifference: _readNullableDouble(json['cash_difference']),
      totalOrders: _readInt(json['total_orders']),
    );
  }

  CashierSessionSummary toEntity() {
    return CashierSessionSummary(
      cashierSessionId: cashierSessionId,
      storeId: storeId,
      employeeId: employeeId,
      status: status,
      openedAt: openedAt,
      closedAt: closedAt,
      openingCash: openingCash,
      cashSales: cashSales,
      qrisSales: qrisSales,
      transferSales: transferSales,
      cashIn: cashIn,
      cashOut: cashOut,
      expectedCash: expectedCash,
      closingCash: closingCash,
      cashDifference: cashDifference,
      totalOrders: totalOrders,
    );
  }

  static int _readInt(Object? value) {
    if (value is int) return value;
    if (value is String) return int.tryParse(value) ?? 0;
    return 0;
  }

  static double _readDouble(Object? value) => _readNullableDouble(value) ?? 0;

  static double? _readNullableDouble(Object? value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value);
    return null;
  }
}
