import 'package:calon_mantoe/features/cashier/domain/entities/cashier_session.dart';

class CashierSessionModel {
  const CashierSessionModel({
    required this.id,
    required this.storeId,
    required this.employeeId,
    required this.openingCash,
    required this.status,
    required this.openedAt,
    this.storeName,
    this.employeeName,
  });

  final int id;
  final int storeId;
  final int employeeId;
  final double openingCash;
  final String status;
  final String openedAt;
  final String? storeName;
  final String? employeeName;

  factory CashierSessionModel.fromJson(Map<String, dynamic> json) {
    final store = json['store'];
    final employee = json['employee'];

    return CashierSessionModel(
      id: _readInt(json['id']),
      storeId: _readInt(json['store_id']),
      employeeId: _readInt(json['employee_id']),
      openingCash: _readDouble(json['opening_cash']),
      status: json['status']?.toString() ?? '-',
      openedAt: json['opened_at']?.toString() ?? '-',
      storeName: store is Map<String, dynamic>
          ? store['store_name']?.toString()
          : json['store_name']?.toString(),
      employeeName: employee is Map<String, dynamic>
          ? employee['full_name']?.toString()
          : json['employee_name']?.toString(),
    );
  }

  CashierSession toEntity() {
    return CashierSession(
      id: id,
      storeId: storeId,
      employeeId: employeeId,
      openingCash: openingCash,
      status: status,
      openedAt: openedAt,
      storeName: storeName,
      employeeName: employeeName,
    );
  }

  static int _readInt(Object? value) {
    if (value is int) return value;
    if (value is String) return int.tryParse(value) ?? 0;
    return 0;
  }

  static double _readDouble(Object? value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value) ?? 0;
    return 0;
  }
}
