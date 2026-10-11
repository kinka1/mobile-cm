import 'package:calon_mantoe/core/database/local_database.dart';
import 'package:calon_mantoe/core/network/api_exception.dart';
import 'package:calon_mantoe/features/cashier/data/local/local_cart_repository.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cart_item.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_modifier.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/product.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_database.dart';

void main() {
  late LocalDatabase db;
  late LocalCartRepository repository;
  var clock = DateTime.utc(2026, 10, 11, 3);

  const product = Product(
    id: 7,
    initials: 'NG',
    name: 'Nasi Goreng',
    price: 'Rp20.000',
    priceAmount: 20000,
  );

  setUp(() async {
    clock = DateTime.utc(2026, 10, 11, 3);
    db = await openTestDatabase();
    repository = LocalCartRepository(db, () => clock);
  });

  CartItem menuItem({int quantity = 2, String? notes = 'tanpa pedas'}) {
    return CartItem(
      product: product,
      quantity: quantity,
      notes: notes,
      modifiers: const [
        PosModifier(id: 1, name: 'Telur', priceDelta: 3000),
        PosModifier(id: 2, name: 'Keju', priceDelta: 2500, quantity: 2),
      ],
    );
  }

  test('saved cart round-trips menu and custom items', () async {
    final cart = await repository.createCart(storeId: 1, name: 'Meja 4');
    final items = [
      menuItem(),
      CartItem.custom(
        name: 'Kopi susu',
        unitPrice: 18000,
        quantity: 3,
        notes: 'less sugar',
      ),
    ];

    await repository.syncItems(cartId: cart.id, items: items);
    final loaded = await repository.getCart(cartId: cart.id);

    expect(loaded.status, 'active');
    expect(loaded.name, 'Meja 4');
    expect(loaded.items, hasLength(2));
    for (var i = 0; i < items.length; i++) {
      expect(loaded.items[i].sameLineAs(items[i]), isTrue);
      expect(loaded.items[i].quantity, items[i].quantity);
      expect(loaded.items[i].id, isNotNull);
    }
    expect(loaded.items.first.product.initials, 'NG');
    expect(loaded.items.first.product.price, 'Rp20.000');
    expect(loaded.items.last.isCustom, isTrue);
    expect(loaded.items.last.displayName, 'Kopi susu');
    expect(loaded.totalAmount, items.fold<double>(0, (t, i) => t + i.subtotal));
  });

  test('syncItems replaces previous items', () async {
    final cart = await repository.createCart(storeId: 1, name: 'Meja 1');
    await repository.syncItems(
      cartId: cart.id,
      items: [
        menuItem(),
        menuItem(notes: 'a'),
        menuItem(notes: 'b'),
      ],
    );

    final synced = await repository.syncItems(
      cartId: cart.id,
      items: [menuItem(quantity: 1)],
    );

    expect(synced.items, hasLength(1));
    expect((await repository.getCart(cartId: cart.id)).items, hasLength(1));
  });

  test('getCarts only returns the store\'s carts', () async {
    await repository.createCart(storeId: 1, name: 'Meja 1');
    clock = clock.add(const Duration(minutes: 1));
    await repository.createCart(storeId: 2, name: 'Meja X');
    clock = clock.add(const Duration(minutes: 1));
    await repository.createCart(storeId: 1, name: 'Meja 2');

    final carts = await repository.getCarts(storeId: 1);

    expect(carts.map((cart) => cart.name), ['Meja 2', 'Meja 1']);
  });

  test('getCarts lists the most recently updated cart first', () async {
    await repository.createCart(storeId: 1, name: 'Meja 1');
    clock = clock.add(const Duration(minutes: 1));
    final second = await repository.createCart(storeId: 1, name: 'Meja 2');
    clock = clock.add(const Duration(minutes: 1));
    await repository.createCart(storeId: 1, name: 'Meja 3');
    clock = clock.add(const Duration(minutes: 1));

    await repository.syncItems(cartId: second.id, items: [menuItem()]);

    // created_at ASC would give 1,2,3 and created_at DESC would give 3,2,1.
    final carts = await repository.getCarts(storeId: 1);
    expect(carts.map((cart) => cart.name), ['Meja 2', 'Meja 3', 'Meja 1']);
  });

  test('deleteCart removes its items', () async {
    final cart = await repository.createCart(storeId: 1, name: 'Meja 1');
    await repository.syncItems(cartId: cart.id, items: [menuItem()]);

    await repository.deleteCart(cartId: cart.id);

    final database = await db.database;
    expect(await database.query('carts'), isEmpty);
    expect(await database.query('cart_items'), isEmpty);
  });

  test('updateCart and clearCartItems refresh updated_at', () async {
    final cart = await repository.createCart(storeId: 1, name: 'Meja 1');
    await repository.syncItems(cartId: cart.id, items: [menuItem()]);
    final database = await db.database;
    Future<String> updatedAt() async =>
        (await database.query('carts')).single['updated_at']! as String;

    clock = clock.add(const Duration(minutes: 5));
    final renamed = await repository.updateCart(cartId: cart.id, name: 'VIP');
    expect(renamed.name, 'VIP');
    expect(await updatedAt(), clock.toIso8601String());

    clock = clock.add(const Duration(minutes: 5));
    await repository.clearCartItems(cartId: cart.id);
    expect(await updatedAt(), clock.toIso8601String());
    expect((await repository.getCart(cartId: cart.id)).items, isEmpty);
  });

  test('missing cart throws an Indonesian error', () async {
    expect(
      () => repository.getCart(cartId: 99),
      throwsA(
        isA<ApiException>().having(
          (e) => e.message,
          'message',
          'Keranjang tidak ditemukan.',
        ),
      ),
    );
    expect(
      () => repository.updateCart(cartId: 99, name: 'x'),
      throwsA(isA<ApiException>()),
    );
    expect(
      () => repository.syncItems(cartId: 99, items: const []),
      throwsA(isA<ApiException>()),
    );
  });
}
