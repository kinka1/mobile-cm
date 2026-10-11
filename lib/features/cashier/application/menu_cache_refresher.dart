import 'package:calon_mantoe/features/cashier/data/local/menu_cache_store.dart';
import 'package:calon_mantoe/features/cashier/data/repositories/api_menu_repository.dart';

/// Downloads the whole menu for a store and stores it in the local cache.
class MenuCacheRefresher {
  MenuCacheRefresher(this._api, this._store, this._now);

  final ApiMenuRepository _api;
  final MenuCacheStore _store;
  final DateTime Function() _now;
  final _inFlight = <int, Future<void>>{};

  /// Fetches every page and the categories first, then replaces the cache.
  /// A failure leaves the previous cache untouched and is rethrown.
  /// Callers that arrive while a refresh of the same store is running share it.
  Future<void> refresh(int storeId) {
    final running = _inFlight[storeId];
    if (running != null) return running;
    final future = _download(storeId).whenComplete(() {
      _inFlight.remove(storeId);
    });
    _inFlight[storeId] = future;
    return future;
  }

  Future<void> _download(int storeId) async {
    final products = <Map<String, dynamic>>[];
    var page = 1;
    int lastPage;
    do {
      final result = await _api.fetchMenuPageJson(storeId: storeId, page: page);
      products.addAll(result.items);
      lastPage = result.lastPage;
      page++;
    } while (page <= lastPage);
    final categories = await _api.getCategories(storeId: storeId);
    await _store.replace(
      storeId: storeId,
      products: products,
      categories: categories,
      now: _now(),
    );
  }

  /// Refreshes only when this store has never been cached.
  Future<void> ensureFilled(int storeId) async {
    if (await _store.refreshedAt(storeId) == null) await refresh(storeId);
  }
}
