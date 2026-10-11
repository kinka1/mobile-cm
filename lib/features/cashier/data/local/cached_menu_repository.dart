import 'package:calon_mantoe/features/cashier/data/local/menu_cache_store.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/product.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/product_category.dart';
import 'package:calon_mantoe/features/cashier/domain/repositories/menu_repository.dart';

/// Serves the menu from the local cache; it never touches the network.
class CachedMenuRepository implements MenuRepository {
  const CachedMenuRepository(this._store);

  final MenuCacheStore _store;

  @override
  Future<List<Product>> getMenu({
    required int storeId,
    int? categoryId,
    String? search,
    int perPage = 100,
  }) {
    return _store.products(
      storeId: storeId,
      categoryId: categoryId,
      search: search ?? '',
    );
  }

  @override
  Future<List<ProductCategory>> getCategories({required int storeId}) {
    return _store.categories(storeId: storeId);
  }
}
