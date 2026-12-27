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
    this.clientId,
    this.closingCash,
    this.closedAt,
    this.closingNotes,
  });

  final int id;
  final int storeId;
  final int employeeId;
  final double openingCash;
  final String status;
  final String openedAt;
  final String? storeName;
  final String? employeeName;

  /// The tablet's `local_id` for a session the tablet opened, if any.
  final String? clientId;
  final double? closingCash;
  final String? closedAt;
  final String? closingNotes;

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
      clientId: _readText(json['client_id']),
      closingCash: json['closing_cash'] == null
          ? null
          : _readDouble(json['closing_cash']),
      closedAt: _readText(json['closed_at']),
      closingNotes: _readText(json['closing_notes']),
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
      closedAt: closedAt,
      closingCash: closingCash,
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

  static String? _readText(Object? value) {
    final text = value?.toString().trim();
    return text == null || text.isEmpty ? null : text;
  }
}
