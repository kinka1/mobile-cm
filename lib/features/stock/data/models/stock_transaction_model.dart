import 'package:calon_mantoe/features/stock/domain/entities/stock_transaction.dart';

class StockTransactionModel {
  const StockTransactionModel({
    required this.id,
    required this.storeId,
    required this.productId,
    required this.transactionType,
    required this.quantity,
    required this.referenceType,
    this.referenceId,
    this.employeeId,
    this.notes,
    this.transactionDate,
    this.createdAt,
  });

  final int id;
  final int storeId;
  final int productId;
  final String transactionType;
  final double quantity;
  final String referenceType;
  final int? referenceId;
  final int? employeeId;
  final String? notes;
  final String? transactionDate;
  final String? createdAt;

  factory StockTransactionModel.fromJson(Map<String, dynamic> json) {
    return StockTransactionModel(
      id: _readInt(json['id']),
      storeId: _readInt(json['store_id']),
      productId: _readInt(json['product_id']),
      transactionType: json['transaction_type']?.toString() ?? '-',
      quantity: _readDouble(json['quantity']),
      referenceType: json['reference_type']?.toString() ?? '-',
      referenceId: _readNullableInt(json['reference_id']),
      employeeId: _readNullableInt(json['employee_id']),
      notes: json['notes']?.toString(),
      transactionDate: json['transaction_date']?.toString(),
      createdAt: json['created_at']?.toString(),
    );
  }

  StockTransaction toEntity() {
    return StockTransaction(
      id: id,
      storeId: storeId,
      productId: productId,
      transactionType: transactionType,
      quantity: quantity,
      referenceType: referenceType,
      referenceId: referenceId,
      employeeId: employeeId,
      notes: notes,
      transactionDate: transactionDate,
      createdAt: createdAt,
    );
  }

  static int _readInt(Object? value) {
    if (value is int) return value;
    if (value is String) return int.tryParse(value) ?? 0;
    return 0;
  }

  static int? _readNullableInt(Object? value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is String) return int.tryParse(value);
    return null;
  }

  static double _readDouble(Object? value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value) ?? 0;
    return 0;
  }
}
