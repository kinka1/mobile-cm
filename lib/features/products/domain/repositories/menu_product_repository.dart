import 'package:calon_mantoe/features/products/domain/entities/menu_product.dart';

abstract class MenuProductRepository {
  Future<MenuProductResult> getProducts({
    required int storeId,
    int? categoryId,
    bool? isActive,
    String? search,
    int page = 1,
    int perPage = 15,
  });

  Future<MenuProduct> getProduct({required int productId});

  Future<MenuProduct> createProduct({
    required int storeId,
    required String productName,
    required int categoryId,
    required double sellingPrice,
    required String sku,
    String? description,
  });

  Future<MenuProduct> updateProduct({
    required int productId,
    required int storeId,
    required String productName,
    required int categoryId,
    required double sellingPrice,
    required bool isActive,
    String? description,
  });

  Future<void> deleteProduct({required int productId});

  /// Produk menu milik [storeId] yang sudah soft deleted.
  Future<MenuProductResult> getDeletedProducts({
    required int storeId,
    int page = 1,
    int perPage = 15,
  });

  Future<void> restoreProduct({required int productId});
}
