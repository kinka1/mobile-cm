import 'package:calon_mantoe/features/cashier/domain/entities/product_category.dart';

class ProductCategoryModel {
  const ProductCategoryModel({
    required this.id,
    required this.storeId,
    required this.name,
    this.description,
  });

  final int id;
  final int storeId;
  final String name;
  final String? description;

  factory ProductCategoryModel.fromJson(Map<String, dynamic> json) {
    return ProductCategoryModel(
      id: _readInt(json['id']),
      storeId: _readInt(json['store_id']),
      name: json['category_name']?.toString() ?? '-',
      description: json['description']?.toString(),
    );
  }

  ProductCategory toEntity() {
    return ProductCategory(
      id: id,
      storeId: storeId,
      name: name,
      description: description,
    );
  }

  static int _readInt(Object? value) {
    if (value is int) return value;
    if (value is String) return int.tryParse(value) ?? 0;
    return 0;
  }
}
