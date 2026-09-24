import 'package:calon_mantoe/features/stock/domain/entities/stock_item.dart';

class StockItemModel {
  const StockItemModel({
    required this.productId,
    required this.productName,
    required this.stockInTotal,
    required this.stockOutTotal,
    required this.currentStock,
    this.sku,
    this.storeId,
    this.storeName,
    this.categoryId,
    this.categoryName,
    this.unitOfMeasure,
    this.minimumStock,
    this.costPrice,
    this.isActive = true,
    this.productType,
    this.isLowStock = false,
    this.lastTransactionDate,
  });

  final int productId;
  final String productName;
  final double stockInTotal;
  final double stockOutTotal;
  final double currentStock;
  final String? sku;
  final int? storeId;
  final String? storeName;
  final int? categoryId;
  final String? categoryName;
  final String? unitOfMeasure;
  final double? minimumStock;
  final double? costPrice;
  final bool isActive;
  final String? productType;
  final bool isLowStock;
  final String? lastTransactionDate;

  factory StockItemModel.fromJson(Map<String, dynamic> json) {
    return StockItemModel(
      productId: _readInt(json['product_id']),
      productName: json['product_name']?.toString() ?? '-',
      stockInTotal: _readDouble(json['stock_in_total']),
      stockOutTotal: _readDouble(json['stock_out_total']),
      currentStock: _readDouble(json['current_stock']),
      sku: json['sku']?.toString(),
      storeId: _readNullableInt(json['store_id']),
      storeName: json['store_name']?.toString(),
      categoryId: _readNullableInt(json['category_id']),
      categoryName: json['category_name']?.toString(),
      unitOfMeasure: json['unit_of_measure']?.toString(),
      minimumStock: _readDouble(json['minimum_stock']),
      costPrice: _readDouble(json['cost_price']),
      isActive: _readBool(json['is_active'], fallback: true),
      productType: json['product_type']?.toString(),
      isLowStock: _readBool(json['is_low_stock']),
      lastTransactionDate: json['last_transaction_date']?.toString(),
    );
  }

  StockItem toEntity() {
    return StockItem(
      productId: productId,
      productName: productName,
      stockInTotal: stockInTotal,
      stockOutTotal: stockOutTotal,
      currentStock: currentStock,
      sku: sku,
      storeId: storeId,
      storeName: storeName,
      categoryId: categoryId,
      categoryName: categoryName,
      unitOfMeasure: unitOfMeasure,
      minimumStock: minimumStock,
      costPrice: costPrice,
      isActive: isActive,
      productType: productType,
      isLowStock: isLowStock,
      lastTransactionDate: lastTransactionDate,
    );
  }

  static int _readInt(Object? value) {
    return _readNullableInt(value) ?? 0;
  }

  static int? _readNullableInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value) ?? 0;
    return null;
  }

  static double _readDouble(Object? value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value) ?? 0;
    return 0;
  }

  static bool _readBool(Object? value, {bool fallback = false}) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    if (value is String) {
      final normalized = value.toLowerCase();
      return normalized == '1' || normalized == 'true';
    }
    return fallback;
  }
}
