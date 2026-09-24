import 'package:calon_mantoe/features/products/domain/entities/menu_product.dart';

class MenuProductModel {
  const MenuProductModel({
    required this.id,
    required this.storeId,
    required this.productName,
    required this.sku,
    required this.categoryId,
    required this.productType,
    required this.unitOfMeasure,
    required this.sellingPrice,
    required this.isActive,
    this.description,
    this.categoryName,
    this.createdAt,
    this.updatedAt,
    this.deletedAt,
  });

  final int id;
  final int storeId;
  final String productName;
  final String sku;
  final int categoryId;
  final String productType;
  final String unitOfMeasure;
  final double sellingPrice;
  final bool isActive;
  final String? description;
  final String? categoryName;
  final String? createdAt;
  final String? updatedAt;
  final String? deletedAt;

  factory MenuProductModel.fromJson(Map<String, dynamic> json) {
    final category = json['category'];
    return MenuProductModel(
      id: _readInt(json['id']),
      storeId: _readInt(json['store_id']),
      productName: json['product_name']?.toString() ?? '-',
      sku: json['sku']?.toString() ?? '-',
      categoryId: _readInt(json['category_id']),
      productType: json['product_type']?.toString() ?? 'menu',
      unitOfMeasure: json['unit_of_measure']?.toString() ?? 'pcs',
      sellingPrice: _readDouble(json['selling_price']),
      isActive: _readBool(json['is_active'], fallback: true),
      description: json['description']?.toString(),
      categoryName: category is Map<String, dynamic>
          ? category['category_name']?.toString()
          : json['category_name']?.toString(),
      createdAt: json['created_at']?.toString(),
      updatedAt: json['updated_at']?.toString(),
      deletedAt: json['deleted_at']?.toString(),
    );
  }

  MenuProduct toEntity() {
    return MenuProduct(
      id: id,
      storeId: storeId,
      productName: productName,
      sku: sku,
      categoryId: categoryId,
      productType: productType,
      unitOfMeasure: unitOfMeasure,
      sellingPrice: sellingPrice,
      isActive: isActive,
      description: description,
      categoryName: categoryName,
      createdAt: createdAt,
      updatedAt: updatedAt,
      deletedAt: deletedAt,
    );
  }

  static int _readInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value) ?? 0;
    return 0;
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
