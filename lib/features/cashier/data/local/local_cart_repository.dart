import 'dart:convert';

import 'package:calon_mantoe/core/database/local_database.dart';
import 'package:calon_mantoe/core/network/api_exception.dart';
import 'package:calon_mantoe/features/cashier/data/local/local_mappers.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cart_item.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_cart.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_modifier.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/product.dart';
import 'package:calon_mantoe/features/cashier/domain/repositories/cart_repository.dart';
import 'package:sqflite/sqflite.dart';

/// Saved table carts stored in the local database. They are never synced.
class LocalCartRepository implements CartRepository {
  LocalCartRepository(this._db, this._now);

  final LocalDatabase _db;
  final DateTime Function() _now;

  String get _timestamp => _now().toUtc().toIso8601String();

  @override
  Future<List<PosCart>> getCarts({required int storeId}) async {
    final db = await _db.database;
    final rows = await db.query(
      'carts',
      where: 'store_id = ?',
      whereArgs: [storeId],
      orderBy: 'updated_at DESC, id DESC',
    );
    return [for (final row in rows) await _load(db, row)];
  }

  @override
  Future<PosCart> createCart({
    required int storeId,
    required String name,
  }) async {
    final db = await _db.database;
    final timestamp = _timestamp;
    final id = await db.insert('carts', {
      'store_id': storeId,
      'name': name,
      'created_at': timestamp,
      'updated_at': timestamp,
    });
    return PosCart(
      id: id,
      storeId: storeId,
      name: name,
      status: 'active',
      items: const [],
    );
  }

  @override
  Future<PosCart> getCart({required int cartId}) async {
    final db = await _db.database;
    return _load(db, await _requireRow(db, cartId));
  }

  @override
  Future<PosCart> updateCart({
    required int cartId,
    required String name,
  }) async {
    final db = await _db.database;
    await _requireRow(db, cartId);
    await db.update(
      'carts',
      {'name': name, 'updated_at': _timestamp},
      where: 'id = ?',
      whereArgs: [cartId],
    );
    return _load(db, await _requireRow(db, cartId));
  }

  @override
  Future<void> deleteCart({required int cartId}) async {
    final db = await _db.database;
    await db.delete('carts', where: 'id = ?', whereArgs: [cartId]);
  }

  @override
  Future<PosCart> syncItems({
    required int cartId,
    required List<CartItem> items,
  }) async {
    final db = await _db.database;
    await db.transaction((txn) async {
      await _requireRow(txn, cartId);
      await txn.delete('cart_items', where: 'cart_id = ?', whereArgs: [cartId]);
      await _insertItems(txn, cartId, items);
      await txn.update(
        'carts',
        {'updated_at': _timestamp},
        where: 'id = ?',
        whereArgs: [cartId],
      );
    });
    return _load(db, await _requireRow(db, cartId));
  }

  @override
  Future<void> clearCartItems({required int cartId}) async {
    final db = await _db.database;
    await db.transaction((txn) async {
      await txn.delete('cart_items', where: 'cart_id = ?', whereArgs: [cartId]);
      await txn.update(
        'carts',
        {'updated_at': _timestamp},
        where: 'id = ?',
        whereArgs: [cartId],
      );
    });
  }

  /// Stores a cart read from the server, with its items, inside [txn]. Used by
  /// the first-run bootstrap; the server ids are not kept.
  Future<void> importCart(Transaction txn, PosCart cart) async {
    final timestamp = _timestamp;
    final id = await txn.insert('carts', {
      'store_id': cart.storeId,
      'name': cart.name,
      'created_at': timestamp,
      'updated_at': timestamp,
    });
    await _insertItems(txn, id, cart.items);
  }

  Future<void> _insertItems(
    DatabaseExecutor txn,
    int cartId,
    List<CartItem> items,
  ) async {
    for (var position = 0; position < items.length; position++) {
      final item = items[position];
      await txn.insert('cart_items', {
        'cart_id': cartId,
        'position': position,
        'type': item.type,
        'product_id': item.isCustom ? null : item.product.id,
        'name': item.displayName,
        'unit_price': item.unitPriceAmount.round(),
        'quantity': item.quantity,
        'notes': item.notes,
        'modifiers_json': jsonEncode(_modifiersJson(item)),
      });
    }
  }

  Future<Map<String, Object?>> _requireRow(
    DatabaseExecutor db,
    int cartId,
  ) async {
    final rows = await db.query(
      'carts',
      where: 'id = ?',
      whereArgs: [cartId],
      limit: 1,
    );
    if (rows.isEmpty) throw const ApiException('Keranjang tidak ditemukan.');
    return rows.first;
  }

  Future<PosCart> _load(DatabaseExecutor db, Map<String, Object?> row) async {
    final id = row['id'] as int;
    final itemRows = await db.query(
      'cart_items',
      where: 'cart_id = ?',
      whereArgs: [id],
      orderBy: 'position ASC, id ASC',
    );
    return PosCart(
      id: id,
      storeId: row['store_id'] as int,
      name: row['name'] as String,
      status: 'active',
      items: itemRows.map(_itemFromRow).toList(growable: false),
    );
  }

  List<Map<String, Object?>> _modifiersJson(CartItem item) {
    if (item.isCustom) return const [];
    return [
      for (final modifier in item.modifiers)
        {
          'id': modifier.id,
          'name': modifier.name,
          'price_delta': modifier.priceDelta.round(),
          'quantity': modifier.quantity,
        },
    ];
  }

  CartItem _itemFromRow(Map<String, Object?> row) {
    final id = row['id'] as int;
    final name = row['name'] as String;
    final unitPrice = (row['unit_price'] as int).toDouble();
    final quantity = row['quantity'] as int;
    final notes = row['notes'] as String?;
    if (row['type'] == 'custom') {
      return CartItem.custom(
        id: id,
        name: name,
        unitPrice: unitPrice,
        quantity: quantity,
        notes: notes,
      );
    }
    return CartItem(
      id: id,
      product: Product(
        id: (row['product_id'] as int?) ?? 0,
        initials: initialsOf(name),
        name: name,
        price: formatRupiah(unitPrice),
        priceAmount: unitPrice,
      ),
      quantity: quantity,
      notes: notes,
      modifiers: _modifiersFromJson(row['modifiers_json'] as String),
    );
  }

  List<PosModifier> _modifiersFromJson(String source) {
    final decoded = jsonDecode(source);
    if (decoded is! List) return const [];
    return decoded
        .whereType<Map<String, dynamic>>()
        .map(
          (json) => PosModifier(
            id: (json['id'] as num?)?.toInt() ?? 0,
            name: json['name']?.toString() ?? '-',
            priceDelta: (json['price_delta'] as num?)?.toDouble() ?? 0,
            quantity: (json['quantity'] as num?)?.toInt() ?? 1,
          ),
        )
        .toList(growable: false);
  }
}
