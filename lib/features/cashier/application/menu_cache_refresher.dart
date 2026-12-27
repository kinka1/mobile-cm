import 'package:calon_mantoe/core/network/api_exception.dart';
import 'package:calon_mantoe/features/cashier/data/local/menu_cache_store.dart';
import 'package:calon_mantoe/features/cashier/data/repositories/api_menu_repository.dart';

/// What checking the server's menu version gave.
enum MenuChange {
  /// The cached menu is the server's current one.
  unchanged,

  /// The menu changed and the new one is now cached.
  refreshed,

  /// The server gives no menu version, so the check could not tell.
  unsupported,
}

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
    return _share(storeId, () async {
      await _download(storeId, version: await _versionOrNull(storeId));
    });
  }

  /// Asks the server for the menu version and downloads the menu only when
  /// it differs from the cached one. A failure to ask is rethrown, and the
  /// cache stays as it was.
  Future<MenuChange> refreshIfChanged(int storeId) async {
    final version = await _api.getMenuVersion(storeId: storeId);
    if (version == null) return MenuChange.unsupported;
    final running = _inFlight[storeId];
    if (running != null) {
      // That refresh's caller reloads the menu views.
      await running;
      return MenuChange.unchanged;
    }
    if (await _store.version(storeId) == version) return MenuChange.unchanged;
    await _share(storeId, () => _download(storeId, version: version));
    return MenuChange.refreshed;
  }

  Future<void> _share(int storeId, Future<void> Function() run) {
    final running = _inFlight[storeId];
    if (running != null) return running;
    final future = run().whenComplete(() {
      _inFlight.remove(storeId);
    });
    _inFlight[storeId] = future;
    return future;
  }

  /// The version to store with a full download, taken before it so a change
  /// made while downloading shows up at the next check. Without one the
  /// next check downloads the menu again.
  Future<String?> _versionOrNull(int storeId) async {
    try {
      return await _api.getMenuVersion(storeId: storeId);
    } on ApiException {
      return null;
    }
  }

  Future<void> _download(int storeId, {required String? version}) async {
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
      version: version,
    );
  }

  /// Refreshes only when this store has never been cached.
  Future<void> ensureFilled(int storeId) async {
    if (await _store.refreshedAt(storeId) == null) await refresh(storeId);
  }
}
