import 'package:calon_mantoe/core/network/api_exception.dart';
import 'package:calon_mantoe/core/network/network_providers.dart';
import 'package:calon_mantoe/features/auth/application/auth_providers.dart';
import 'package:calon_mantoe/features/cashier/application/menu_providers.dart';
import 'package:calon_mantoe/features/products/data/repositories/api_menu_product_repository.dart';
import 'package:calon_mantoe/features/products/domain/entities/menu_product.dart';
import 'package:calon_mantoe/features/products/domain/repositories/menu_product_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final menuProductRepositoryProvider = Provider<MenuProductRepository>((ref) {
  return ApiMenuProductRepository(ref.watch(apiClientProvider));
});

class MenuProductFilter {
  const MenuProductFilter({
    this.categoryId,
    this.isActive,
    this.search = '',
    this.page = 1,
    this.perPage = 15,
  });

  final int? categoryId;
  final bool? isActive;
  final String search;
  final int page;
  final int perPage;

  MenuProductFilter copyWith({
    int? categoryId,
    bool clearCategory = false,
    bool? isActive,
    bool clearActive = false,
    String? search,
    int? page,
    int? perPage,
  }) {
    return MenuProductFilter(
      categoryId: clearCategory ? null : categoryId ?? this.categoryId,
      isActive: clearActive ? null : isActive ?? this.isActive,
      search: search ?? this.search,
      page: page ?? this.page,
      perPage: perPage ?? this.perPage,
    );
  }
}

final menuProductFilterProvider =
    NotifierProvider<MenuProductFilterController, MenuProductFilter>(
      MenuProductFilterController.new,
    );

class MenuProductFilterController extends Notifier<MenuProductFilter> {
  @override
  MenuProductFilter build() => const MenuProductFilter();

  void setSearch(String value) {
    state = state.copyWith(search: value, page: 1);
  }

  void setCategory(int? categoryId) {
    state = state.copyWith(
      categoryId: categoryId,
      clearCategory: categoryId == null,
      page: 1,
    );
  }

  void setActive(bool? isActive) {
    state = state.copyWith(
      isActive: isActive,
      clearActive: isActive == null,
      page: 1,
    );
  }

  void setPage(int page) {
    if (page < 1) return;
    state = state.copyWith(page: page);
  }
}

final menuProductsProvider = FutureProvider<MenuProductResult>((ref) {
  final filter = ref.watch(menuProductFilterProvider);
  final storeId = _currentStoreId(ref);
  return ref
      .watch(menuProductRepositoryProvider)
      .getProducts(
        storeId: storeId,
        categoryId: filter.categoryId,
        isActive: filter.isActive,
        search: filter.search.trim(),
        page: filter.page,
        perPage: filter.perPage,
      );
});

final deletedProductPageProvider =
    NotifierProvider<DeletedProductPageController, int>(
      DeletedProductPageController.new,
    );

class DeletedProductPageController extends Notifier<int> {
  @override
  int build() => 1;

  void setPage(int page) {
    if (page < 1) return;
    state = page;
  }

  void reset() {
    state = 1;
  }
}

final deletedMenuProductsProvider = FutureProvider<MenuProductResult>((ref) {
  final page = ref.watch(deletedProductPageProvider);
  final storeId = _currentStoreId(ref);
  return ref
      .watch(menuProductRepositoryProvider)
      .getDeletedProducts(storeId: storeId, page: page);
});

final menuProductDetailProvider = FutureProvider.family<MenuProduct, int>((
  ref,
  productId,
) {
  return ref
      .watch(menuProductRepositoryProvider)
      .getProduct(productId: productId);
});

final menuProductMutationProvider =
    AsyncNotifierProvider<MenuProductMutationController, void>(
      MenuProductMutationController.new,
    );

class MenuProductMutationController extends AsyncNotifier<void> {
  @override
  Future<void> build() async {}

  Future<void> createProduct({
    required String productName,
    required int? categoryId,
    required double? sellingPrice,
    String? description,
  }) async {
    final name = _validateName(productName);
    final category = _validateCategory(categoryId);
    final price = _validatePrice(sellingPrice);
    final storeId = _currentStoreId(ref);
    state = const AsyncLoading();
    state = await AsyncValue.guard(() {
      return ref
          .read(menuProductRepositoryProvider)
          .createProduct(
            storeId: storeId,
            productName: name,
            sku: _generateSku(name),
            categoryId: category,
            sellingPrice: price,
            description: description,
          );
    });
    if (!state.hasError) await _refreshProductData();
  }

  Future<void> updateProduct({
    required int productId,
    required String productName,
    required int? categoryId,
    required double? sellingPrice,
    required bool isActive,
    String? description,
  }) async {
    final name = _validateName(productName);
    final category = _validateCategory(categoryId);
    final price = _validatePrice(sellingPrice);
    final storeId = _currentStoreId(ref);
    state = const AsyncLoading();
    state = await AsyncValue.guard(() {
      return ref
          .read(menuProductRepositoryProvider)
          .updateProduct(
            productId: productId,
            storeId: storeId,
            productName: name,
            categoryId: category,
            sellingPrice: price,
            isActive: isActive,
            description: description,
          );
    });
    if (!state.hasError) await _refreshProductData();
  }

  Future<void> deleteProduct(int productId) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() {
      return ref
          .read(menuProductRepositoryProvider)
          .deleteProduct(productId: productId);
    });
    if (!state.hasError) await _refreshProductData();
  }

  Future<void> restoreProduct(int productId) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() {
      return ref
          .read(menuProductRepositoryProvider)
          .restoreProduct(productId: productId);
    });
    if (!state.hasError) await _refreshProductData();
  }

  Future<void> _refreshProductData() async {
    ref.invalidate(menuProductsProvider);
    ref.invalidate(deletedMenuProductsProvider);
    await ref.read(menuRefreshControllerProvider.notifier).refreshQuietly();
  }

  String _validateName(String value) {
    final name = value.trim();
    if (name.isEmpty) throw const ApiException('Nama produk wajib diisi.');
    return name;
  }

  int _validateCategory(int? value) {
    if (value == null || value <= 0) {
      throw const ApiException('Kategori wajib dipilih.');
    }
    return value;
  }

  double _validatePrice(double? value) {
    if (value == null || value < 0) {
      throw const ApiException('Harga jual wajib diisi.');
    }
    return value;
  }

  String _generateSku(String productName) {
    final slug = productName
        .toUpperCase()
        .replaceAll(RegExp('[^A-Z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '')
        .replaceAll(RegExp('-+'), '-');
    final safeSlug = slug.isEmpty ? 'MENU' : slug;
    final suffix = DateTime.now().millisecondsSinceEpoch.toString();
    return 'CM-$safeSlug-${suffix.substring(suffix.length - 8)}';
  }
}

int _currentStoreId(Ref ref) {
  return ref
      .watch(authControllerProvider)
      .when(
        data: (auth) => auth.user?.currentStoreId ?? 1,
        error: (_, _) => 1,
        loading: () => 1,
      );
}
