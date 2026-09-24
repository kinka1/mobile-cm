import 'package:calon_mantoe/features/cashier/data/models/cash_movement_model.dart';
import 'package:calon_mantoe/features/cashier/data/models/cashier_session_model.dart';
import 'package:calon_mantoe/features/cashier/data/models/cashier_session_summary_model.dart';
import 'package:calon_mantoe/features/cashier/data/models/pos_order_model.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cashier_session_print_summary.dart';

class CashierSessionPrintSummaryModel {
  const CashierSessionPrintSummaryModel({
    required this.session,
    required this.summary,
    required this.orders,
    required this.cashMovements,
  });

  final CashierSessionModel session;
  final CashierSessionSummaryModel summary;
  final List<PosOrderModel> orders;
  final List<CashMovementModel> cashMovements;

  factory CashierSessionPrintSummaryModel.fromJson(Map<String, dynamic> json) {
    final sessionJson = _readMap(json['session']);
    final summaryJson = _readMap(json['summary']);
    return CashierSessionPrintSummaryModel(
      session: CashierSessionModel.fromJson(sessionJson),
      summary: CashierSessionSummaryModel.fromJson(
        _normalizeSummaryJson(
          sessionJson: sessionJson,
          summaryJson: summaryJson,
        ),
      ),
      orders: _readList(
        json['orders'],
      ).map(PosOrderModel.fromJson).toList(growable: false),
      cashMovements: _readList(
        json['cash_movements'],
      ).map(CashMovementModel.fromJson).toList(growable: false),
    );
  }

  CashierSessionPrintSummary toEntity() {
    return CashierSessionPrintSummary(
      session: session.toEntity(),
      summary: summary.toEntity(),
      orders: orders.map((order) => order.toEntity()).toList(growable: false),
      cashMovements: cashMovements
          .map((movement) => movement.toEntity())
          .toList(growable: false),
    );
  }

  static Map<String, dynamic> _normalizeSummaryJson({
    required Map<String, dynamic> sessionJson,
    required Map<String, dynamic> summaryJson,
  }) {
    return {
      ...summaryJson,
      'cashier_session_id':
          summaryJson['cashier_session_id'] ?? sessionJson['id'],
      'store_id': summaryJson['store_id'] ?? sessionJson['store_id'],
      'employee_id': summaryJson['employee_id'] ?? sessionJson['employee_id'],
      'status': summaryJson['status'] ?? sessionJson['status'],
      'opened_at': summaryJson['opened_at'] ?? sessionJson['opened_at'],
      'closed_at': summaryJson['closed_at'] ?? sessionJson['closed_at'],
      'expected_cash':
          summaryJson['expected_cash'] ?? summaryJson['expected_closing_cash'],
    };
  }

  static Map<String, dynamic> _readMap(Object? value) {
    if (value is Map<String, dynamic>) return value;
    return const {};
  }

  static List<Map<String, dynamic>> _readList(Object? value) {
    if (value is! List) return const [];
    return value.whereType<Map<String, dynamic>>().toList(growable: false);
  }
}
