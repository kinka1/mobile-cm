import 'package:calon_mantoe/core/network/api_exception.dart';
import 'package:calon_mantoe/features/cashier/application/menu_cache_refresher.dart';
import 'package:calon_mantoe/features/cashier/application/menu_providers.dart';
import 'package:calon_mantoe/features/cashier/data/local/cached_menu_repository.dart';
import 'package:calon_mantoe/features/cashier/data/local/local_mappers.dart';
import 'package:calon_mantoe/features/cashier/data/local/menu_cache_store.dart';
import 'package:calon_mantoe/features/cashier/data/repositories/api_menu_repository.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/product_category.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_database.dart';

final _now = DateTime.utc(2026, 10, 11, 8);

Map<String, dynamic> _product(
  int id,
  String name,
  int categoryId, {
  num price = 11000,
  List<Map<String, dynamic>>? modifiers,
}) {
  return {
    'id': id,
    'product_name': name,
    'category_id': categoryId,
    'selling_price': price,
    'modifiers': ?modifiers,
  };
}

const _categories = [
  ProductCategory(id: 1, storeId: 1, name: 'Minuman', description: 'Dingin'),
  ProductCategory(id: 2, storeId: 1, name: 'Makanan'),
];

class _FakeApi implements ApiMenuRepository {
  _FakeApi({this.pages = const [], this.error});

  List<List<Map<String, dynamic>>> pages;
  ApiException? error;
  int fetchCount = 0;

  @override
  Future<({List<Map<String, dynamic>> items, int lastPage})> fetchMenuPageJson({
    required int storeId,
    required int page,
  }) async {
    fetchCount++;
    final failure = error;
    if (failure != null) throw failure;
    return (items: pages[page - 1], lastPage: pages.length);
  }

  @override
  Future<List<ProductCategory>> getCategories({required int storeId}) async =>
      _categories;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ThrowingRefresher implements MenuCacheRefresher {
  @override
  Future<void> refresh(int storeId) async => throw StateError('rusak');

  @override
  Future<void> ensureFilled(int storeId) async {}
}

void main() {
  test('cached menu filters by category and search', () async {
    final store = MenuCacheStore(await openTestDatabase());
    await store.replace(
      storeId: 1,
      products: [
        _product(1, 'Kopi Original', 1),
        _product(2, 'Jus Yuzu', 1),
        _product(3, 'Nasi Goreng', 2),
      ],
      categories: _categories,
      now: _now,
    );

    expect(await store.products(storeId: 1), hasLength(3));
    final food = await store.products(storeId: 1, categoryId: 2);
    expect(food.map((p) => p.name), ['Nasi Goreng']);
    final coffee = await store.products(storeId: 1, search: 'KOPI');
    expect(coffee.map((p) => p.name), ['Kopi Original']);
    final juice = (await store.products(storeId: 1, search: 'yuzu')).single;
    expect(juice.price, 'Rp11.000');
    expect(juice.initials, 'JY');
    expect(await store.products(storeId: 2), isEmpty);
    expect((await store.categories(storeId: 1)).map((c) => c.name), [
      'Minuman',
      'Makanan',
    ]);
    expect(await store.refreshedAt(1), _now);
    expect(await store.refreshedAt(2), isNull);
  });

  test('cached menu keeps modifiers', () async {
    final store = MenuCacheStore(await openTestDatabase());
    await store.replace(
      storeId: 1,
      products: [
        _product(
          1,
          'Kopi',
          1,
          modifiers: [
            {'id': 5, 'name': 'Extra shot', 'price_delta': 3000},
          ],
        ),
      ],
      categories: _categories,
      now: _now,
    );

    final product = (await store.products(storeId: 1)).single;
    expect(product.modifiers, hasLength(1));
    expect(product.modifiers.single.priceDelta, 3000);
  });

  test('cached repository serves menu and categories from the store', () async {
    final store = MenuCacheStore(await openTestDatabase());
    await store.replace(
      storeId: 1,
      products: [_product(1, 'Kopi', 1)],
      categories: _categories,
      now: _now,
    );
    final repository = CachedMenuRepository(store);

    expect(await repository.getMenu(storeId: 1, search: 'ko'), hasLength(1));
    expect(await repository.getCategories(storeId: 1), hasLength(2));
  });

  test('refresher fetches every page and replaces the cache', () async {
    final store = MenuCacheStore(await openTestDatabase());
    final api = _FakeApi(
      pages: [
        [for (var i = 1; i <= 100; i++) _product(i, 'Menu $i', 1)],
        [for (var i = 101; i <= 103; i++) _product(i, 'Menu $i', 2)],
      ],
    );
    final refresher = MenuCacheRefresher(api, store, () => _now);

    await refresher.refresh(1);
    expect(await store.products(storeId: 1), hasLength(103));

    api.pages = [
      [_product(9, 'Satu-satunya', 1)],
    ];
    await refresher.refresh(1);
    expect((await store.products(storeId: 1)).map((p) => p.name), [
      'Satu-satunya',
    ]);
  });

  test('refresher keeps the old cache when the network fails', () async {
    final store = MenuCacheStore(await openTestDatabase());
    await store.replace(
      storeId: 1,
      products: [_product(1, 'Kopi', 1)],
      categories: _categories,
      now: _now,
    );
    final refresher = MenuCacheRefresher(
      _FakeApi(error: const ApiException('Tidak ada koneksi.')),
      store,
      () => _now,
    );

    await expectLater(refresher.refresh(1), throwsA(isA<ApiException>()));
    expect(await store.products(storeId: 1), hasLength(1));
    expect(await store.categories(storeId: 1), hasLength(2));
  });

  test('ensureFilled refreshes only an empty cache', () async {
    final store = MenuCacheStore(await openTestDatabase());
    final api = _FakeApi(
      pages: [
        [_product(1, 'Kopi', 1)],
      ],
    );
    final refresher = MenuCacheRefresher(api, store, () => _now);

    await refresher.ensureFilled(1);
    await refresher.ensureFilled(1);
    expect(api.fetchCount, 1);
    expect(await store.products(storeId: 1), hasLength(1));

    api.error = const ApiException('Tidak ada koneksi.');
    await expectLater(refresher.ensureFilled(2), throwsA(isA<ApiException>()));
  });

  test('concurrent ensureFilled calls share one refresh', () async {
    final store = MenuCacheStore(await openTestDatabase());
    final api = _FakeApi(
      pages: [
        [_product(1, 'Kopi', 1)],
      ],
    );
    final refresher = MenuCacheRefresher(api, store, () => _now);

    await Future.wait([refresher.ensureFilled(1), refresher.ensureFilled(1)]);

    expect(api.fetchCount, 1);
    await refresher.refresh(1);
    expect(api.fetchCount, 2);
  });

  test('refreshQuietly completes when the refresh throws anything', () async {
    final container = ProviderContainer(
      overrides: [
        menuCacheRefresherProvider.overrideWithValue(_ThrowingRefresher()),
      ],
    );
    addTearDown(container.dispose);

    await container
        .read(menuRefreshControllerProvider.notifier)
        .refreshQuietly();
  });

  test('formatters match the menu model output', () {
    expect(formatRupiah(1500000), 'Rp1.500.000');
    expect(formatRupiah(0), 'Rp0');
    expect(initialsOf('Kopi Susu Gula'), 'KS');
    expect(initialsOf('kopi'), 'K');
    expect(initialsOf('  '), '--');
  });
}
