import 'package:calon_mantoe/core/network/network_providers.dart';
import 'package:calon_mantoe/features/auth/application/auth_providers.dart';
import 'package:calon_mantoe/features/cashier/data/repositories/api_menu_repository.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/product.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/product_category.dart';
import 'package:calon_mantoe/features/cashier/domain/repositories/menu_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final menuRepositoryProvider = Provider<MenuRepository>((ref) {
  return ApiMenuRepository(ref.watch(apiClientProvider));
});

class PosMenuFilter {
  const PosMenuFilter({this.categoryId, this.search = ''});

  final int? categoryId;
  final String search;

  PosMenuFilter copyWith({
    int? categoryId,
    bool clearCategory = false,
    String? search,
  }) {
    return PosMenuFilter(
      categoryId: clearCategory ? null : categoryId ?? this.categoryId,
      search: search ?? this.search,
    );
  }
}

final posMenuFilterProvider =
    NotifierProvider<PosMenuFilterController, PosMenuFilter>(
      PosMenuFilterController.new,
    );

class PosMenuFilterController extends Notifier<PosMenuFilter> {
  @override
  PosMenuFilter build() => const PosMenuFilter();

  void selectCategory(int? categoryId) {
    state = state.copyWith(
      categoryId: categoryId,
      clearCategory: categoryId == null,
    );
  }

  void setSearch(String value) {
    state = state.copyWith(search: value);
  }

  void reset() {
    state = const PosMenuFilter();
  }
}

final posCategoriesProvider = FutureProvider<List<ProductCategory>>((ref) {
  final storeId = ref
      .watch(authControllerProvider)
      .when(
        data: (auth) => auth.user?.currentStoreId ?? 1,
        error: (_, _) => 1,
        loading: () => 1,
      );
  return ref.watch(menuRepositoryProvider).getCategories(storeId: storeId);
});

final posMenuProductsProvider = FutureProvider<List<Product>>((ref) {
  final filter = ref.watch(posMenuFilterProvider);
  final storeId = ref
      .watch(authControllerProvider)
      .when(
        data: (auth) => auth.user?.currentStoreId ?? 1,
        error: (_, _) => 1,
        loading: () => 1,
      );
  return ref
      .watch(menuRepositoryProvider)
      .getMenu(
        storeId: storeId,
        categoryId: filter.categoryId,
        search: filter.search.trim(),
        perPage: 100,
      );
});
