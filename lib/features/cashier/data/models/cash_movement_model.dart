import 'package:calon_mantoe/features/cashier/domain/entities/cash_movement.dart';

class CashMovementModel {
  const CashMovementModel({
    required this.id,
    required this.cashierSessionId,
    required this.type,
    required this.amount,
    this.category,
    this.description,
    this.createdAt,
  });

  final int id;
  final int cashierSessionId;
  final String type;
  final double amount;
  final String? category;
  final String? description;
  final String? createdAt;

  factory CashMovementModel.fromJson(Map<String, dynamic> json) {
    return CashMovementModel(
      id: _readInt(json['id']),
      cashierSessionId: _readInt(json['cashier_session_id']),
      type: json['type']?.toString() ?? '-',
      amount: _readDouble(json['amount']),
      category: json['category']?.toString(),
      description: json['description']?.toString(),
      createdAt: json['created_at']?.toString(),
    );
  }

  CashMovement toEntity() {
    return CashMovement(
      id: id,
      cashierSessionId: cashierSessionId,
      type: type,
      amount: amount,
      category: category,
      description: description,
      createdAt: createdAt,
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
