import 'package:calon_mantoe/features/cashier/domain/entities/product.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/product_category.dart';

abstract class MenuRepository {
  Future<List<Product>> getMenu({
    required int storeId,
    int? categoryId,
    String? search,
    int perPage = 100,
  });

  Future<List<ProductCategory>> getCategories({required int storeId});
}
