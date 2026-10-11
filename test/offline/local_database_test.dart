import 'package:calon_mantoe/core/ids/uuid.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_database.dart';

void main() {
  test('schema creates every table', () async {
    final local = await openTestDatabase();
    final db = await local.database;
    final rows = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table'",
    );
    final names = rows.map((row) => row['name']).toSet();
    expect(
      names,
      containsAll(<String>[
        'cashier_sessions',
        'orders',
        'order_items',
        'cash_movements',
        'carts',
        'cart_items',
        'menu_products',
        'menu_categories',
        'outbox',
        'counters',
        'kv',
      ]),
    );
    await db.close();
  });

  test('transaction rolls back every write when the action throws', () async {
    final local = await openTestDatabase();
    final db = await local.database;
    await expectLater(
      local.transaction((txn) async {
        await txn.insert('carts', {
          'store_id': 1,
          'name': 'A',
          'created_at': 'x',
          'updated_at': 'x',
        });
        throw StateError('boom');
      }),
      throwsStateError,
    );
    final rows = await db.rawQuery('SELECT COUNT(*) AS c FROM carts');
    expect(rows.first['c'], 0);
    await db.close();
  });

  test('foreign keys cascade cart items', () async {
    final local = await openTestDatabase();
    final db = await local.database;
    final cartId = await db.insert('carts', {
      'store_id': 1,
      'name': 'A',
      'created_at': 'x',
      'updated_at': 'x',
    });
    await db.insert('cart_items', {
      'cart_id': cartId,
      'position': 0,
      'type': 'product',
      'name': 'Nasi',
      'unit_price': 1000,
      'quantity': 1,
      'modifiers_json': '[]',
    });
    await db.delete('carts', where: 'id = ?', whereArgs: [cartId]);
    final rows = await db.rawQuery('SELECT COUNT(*) AS c FROM cart_items');
    expect(rows.first['c'], 0);
    await db.close();
  });

  test('kv store reads back written values', () async {
    final local = await openTestDatabase();
    await local.kv.write('a', '1');
    expect(await local.kv.read('a'), '1');
    await local.kv.delete('a');
    expect(await local.kv.read('a'), isNull);
    await (await local.database).close();
  });

  test('newUuidV4 returns version 4 uuids', () {
    final pattern = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    );
    final a = newUuidV4();
    final b = newUuidV4();
    expect(pattern.hasMatch(a), isTrue);
    expect(pattern.hasMatch(b), isTrue);
    expect(a, isNot(b));
  });
}
