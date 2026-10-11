import 'package:calon_mantoe/core/database/database_providers.dart';
import 'package:calon_mantoe/core/debug/app_logger.dart';
import 'package:calon_mantoe/core/network/api_exception.dart';
import 'package:calon_mantoe/core/network/network_providers.dart';
import 'package:calon_mantoe/features/auth/application/auth_providers.dart';
import 'package:calon_mantoe/features/cashier/application/menu_cache_refresher.dart';
import 'package:calon_mantoe/features/cashier/data/local/cached_menu_repository.dart';
import 'package:calon_mantoe/features/cashier/data/local/menu_cache_store.dart';
import 'package:calon_mantoe/features/cashier/data/repositories/api_menu_repository.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/product.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/product_category.dart';
import 'package:calon_mantoe/features/cashier/domain/repositories/menu_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final apiMenuRepositoryProvider = Provider<ApiMenuRepository>((ref) {
  return ApiMenuRepository(ref.watch(apiClientProvider));
});

final menuCacheStoreProvider = Provider<MenuCacheStore>((ref) {
  return MenuCacheStore(ref.watch(localDatabaseProvider));
});

/// The cashier screen reads the menu from the local cache only.
final menuRepositoryProvider = Provider<MenuRepository>((ref) {
  return CachedMenuRepository(ref.watch(menuCacheStoreProvider));
});

final menuCacheRefresherProvider = Provider<MenuCacheRefresher>((ref) {
  return MenuCacheRefresher(
    ref.watch(apiMenuRepositoryProvider),
    ref.watch(menuCacheStoreProvider),
    ref.watch(clockProvider),
  );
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

int _currentStoreId(Ref ref) {
  return ref
      .watch(authControllerProvider)
      .when(
        data: (auth) => auth.user?.currentStoreId ?? 1,
        error: (_, _) => 1,
        loading: () => 1,
      );
}

final posCategoriesProvider = FutureProvider<List<ProductCategory>>((
  ref,
) async {
  final storeId = _currentStoreId(ref);
  await ref.watch(menuCacheRefresherProvider).ensureFilled(storeId);
  return ref.watch(menuRepositoryProvider).getCategories(storeId: storeId);
});

final posMenuProductsProvider = FutureProvider<List<Product>>((ref) async {
  final filter = ref.watch(posMenuFilterProvider);
  final storeId = _currentStoreId(ref);
  await ref.watch(menuCacheRefresherProvider).ensureFilled(storeId);
  return ref
      .watch(menuRepositoryProvider)
      .getMenu(
        storeId: storeId,
        categoryId: filter.categoryId,
        search: filter.search.trim(),
        perPage: 100,
      );
});

final menuRefreshControllerProvider =
    NotifierProvider<MenuRefreshController, void>(MenuRefreshController.new);

/// Re-downloads the current store's menu into the local cache and reloads the
/// cashier menu providers.
class MenuRefreshController extends Notifier<void> {
  @override
  void build() {}

  /// Throws [ApiException] when the download fails; the old cache stays.
  Future<void> refresh() async {
    final storeId = _currentStoreId(ref);
    try {
      await ref.read(menuCacheRefresherProvider).refresh(storeId);
    } finally {
      _invalidateMenu();
    }
  }

  /// For callers whose own change already succeeded: a failed refresh is only
  /// logged.
  Future<void> refreshQuietly() async {
    try {
      await refresh();
    } on ApiException catch (error) {
      AppLogger.error('MENU', 'Gagal menyegarkan cache menu', error.message);
    }
  }

  void _invalidateMenu() {
    ref.invalidate(posCategoriesProvider);
    ref.invalidate(posMenuProductsProvider);
  }
}
