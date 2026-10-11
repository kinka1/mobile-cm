import 'package:calon_mantoe/core/database/local_database.dart';
import 'package:calon_mantoe/core/network/api_exception.dart';
import 'package:calon_mantoe/features/cashier/application/menu_cache_refresher.dart';
import 'package:calon_mantoe/features/cashier/application/offline_bootstrapper.dart';
import 'package:calon_mantoe/features/cashier/data/local/local_cart_repository.dart';
import 'package:calon_mantoe/features/cashier/data/repositories/api_cart_repository.dart';
import 'package:calon_mantoe/features/cashier/data/repositories/api_cashier_session_repository.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cart_item.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cashier_session.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_cart.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_modifier.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/product.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_database.dart';

class _FakeMenu implements MenuCacheRefresher {
  int refreshCalls = 0;
  Object? error;

  @override
  Future<void> refresh(int storeId) async {
    refreshCalls++;
    final failure = error;
    if (failure != null) throw failure;
  }

  @override
  Future<void> ensureFilled(int storeId) async {}
}

class _FakeRemoteSessions implements ApiCashierSessionRepository {
  CashierSession? session;
  Object? error;

  @override
  Future<CashierSession?> getCurrentSession({required int storeId}) async {
    final failure = error;
    if (failure != null) throw failure;
    return session;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeRemoteCarts implements ApiCartRepository {
  List<PosCart> carts = const [];
  Object? error;

  @override
  Future<List<PosCart>> getCarts({required int storeId}) async {
    final failure = error;
    if (failure != null) throw failure;
    return carts;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late LocalDatabase db;
  late _FakeMenu menu;
  late _FakeRemoteSessions sessions;
  late _FakeRemoteCarts carts;
  late OfflineBootstrapper bootstrapper;

  const serverSession = CashierSession(
    id: 7,
    storeId: 1,
    employeeId: 3,
    openingCash: 500000,
    status: 'open',
    openedAt: '2026-10-11T02:00:00.000000Z',
    storeName: 'Toko Satu',
    employeeName: 'Budi',
  );

  const product = Product(
    id: 7,
    initials: 'NG',
    name: 'Nasi Goreng',
    price: 'Rp20.000',
    priceAmount: 20000,
  );

  final serverCarts = [
    PosCart(
      id: 90,
      storeId: 1,
      name: 'Meja 1',
      status: 'active',
      items: [
        const CartItem(
          product: product,
          quantity: 2,
          notes: 'tanpa pedas',
          modifiers: [PosModifier(id: 1, name: 'Telur', priceDelta: 3000)],
        ),
        CartItem.custom(name: 'Es teh', unitPrice: 5000, quantity: 1),
      ],
    ),
    const PosCart(
      id: 91,
      storeId: 1,
      name: 'Meja 2',
      status: 'active',
      items: [],
    ),
  ];

  setUp(() async {
    db = await openTestDatabase();
    menu = _FakeMenu();
    sessions = _FakeRemoteSessions();
    carts = _FakeRemoteCarts();
    bootstrapper = OfflineBootstrapper(
      db: db,
      menu: menu,
      remoteSessions: sessions,
      remoteCarts: carts,
      now: () => DateTime.utc(2026, 10, 11, 3),
    );
  });

  Future<List<Map<String, Object?>>> rows(String table) async {
    final database = await db.database;
    return database.query(table);
  }

  test(
    'first run imports the open server session without queueing it',
    () async {
      sessions.session = serverSession;

      final status = await bootstrapper.ensureReady(storeId: 1, employeeId: 3);

      expect(status, BootstrapStatus.ready);
      final imported = await rows('cashier_sessions');
      expect(imported, hasLength(1));
      expect(imported.single['server_id'], 7);
      expect(imported.single['sync_state'], 'synced');
      expect(imported.single['status'], 'open');
      expect(imported.single['opening_cash'], 500000);
      expect(imported.single['opened_at'], '2026-10-11T02:00:00.000Z');
      expect(imported.single['employee_id'], 3);
      expect(imported.single['store_name'], 'Toko Satu');
      expect(imported.single['employee_name'], 'Budi');
      expect((imported.single['local_id'] as String).length, 36);
      expect(await rows('outbox'), isEmpty);
      expect(await db.kv.read('bootstrap:1'), isNotNull);
    },
  );

  test('first run imports active server carts', () async {
    carts.carts = serverCarts;

    await bootstrapper.ensureReady(storeId: 1, employeeId: 3);

    final local = await LocalCartRepository(
      db,
      () => DateTime.utc(2026, 10, 11, 3),
    ).getCarts(storeId: 1);
    expect(
      local.map((cart) => cart.name),
      unorderedEquals(['Meja 1', 'Meja 2']),
    );
    final first = local.firstWhere((cart) => cart.name == 'Meja 1');
    expect(first.items, hasLength(2));
    expect(first.items.first.product.name, 'Nasi Goreng');
    expect(first.items.first.quantity, 2);
    expect(first.items.first.notes, 'tanpa pedas');
    expect(first.items.first.modifiers.single.name, 'Telur');
    expect(first.items.first.modifiers.single.priceDelta, 3000);
    expect(first.items.last.isCustom, isTrue);
    expect(first.items.last.displayName, 'Es teh');
    expect(await rows('outbox'), isEmpty);
  });

  test(
    'offline first run reports needsConnection and retries next time',
    () async {
      menu.error = const ApiException('Tidak ada koneksi internet.');

      final first = await bootstrapper.ensureReady(storeId: 1, employeeId: 3);

      expect(first, BootstrapStatus.needsConnection);
      expect(await db.kv.read('bootstrap:1'), isNull);

      menu.error = null;
      final second = await bootstrapper.ensureReady(storeId: 1, employeeId: 3);

      expect(second, BootstrapStatus.ready);
      expect(await db.kv.read('bootstrap:1'), isNotNull);
    },
  );

  test('ready store only refreshes the menu', () async {
    await bootstrapper.ensureReady(storeId: 1, employeeId: 3);
    menu.refreshCalls = 0;
    sessions.error = const ApiException('Tidak ada koneksi internet.');
    carts.error = const ApiException('Tidak ada koneksi internet.');
    menu.error = const ApiException('Tidak ada koneksi internet.');

    final status = await bootstrapper.ensureReady(storeId: 1, employeeId: 3);
    await Future<void>.delayed(Duration.zero);

    expect(status, BootstrapStatus.ready);
    expect(menu.refreshCalls, 1);
    expect(await rows('cashier_sessions'), isEmpty);
  });

  test('retry after a partial network failure imports carts once', () async {
    carts.carts = serverCarts;
    carts.error = const ApiException('Tidak ada koneksi internet.');

    final first = await bootstrapper.ensureReady(storeId: 1, employeeId: 3);
    expect(first, BootstrapStatus.needsConnection);
    expect(await rows('carts'), isEmpty);
    expect(await db.kv.read('bootstrap:1'), isNull);

    carts.error = null;
    final second = await bootstrapper.ensureReady(storeId: 1, employeeId: 3);

    expect(second, BootstrapStatus.ready);
    final names = (await rows('carts')).map((row) => row['name']);
    expect(names, unorderedEquals(['Meja 1', 'Meja 2']));
    expect(await rows('cart_items'), hasLength(2));
  });

  test(
    'existing local open session is not replaced by the server session',
    () async {
      final database = await db.database;
      await database.insert('cashier_sessions', {
        'local_id': 'local-session',
        'sync_state': 'pending',
        'store_id': 1,
        'employee_id': 3,
        'opening_cash': 100000,
        'opened_at': '2026-10-11T01:00:00.000Z',
        'status': 'open',
      });
      sessions.session = serverSession;

      await bootstrapper.ensureReady(storeId: 1, employeeId: 3);

      final all = await rows('cashier_sessions');
      expect(all, hasLength(1));
      expect(all.single['local_id'], 'local-session');
      expect(all.single['server_id'], isNull);
    },
  );
}
