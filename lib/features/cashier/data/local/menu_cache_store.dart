import 'dart:convert';

import 'package:calon_mantoe/core/database/local_database.dart';
import 'package:calon_mantoe/features/cashier/data/models/pos_menu_product_model.dart';
import 'package:calon_mantoe/features/cashier/data/models/product_category_model.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/product.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/product_category.dart';
import 'package:sqflite/sqflite.dart';

/// Local copy of the POS menu and categories, one set of rows per store.
class MenuCacheStore {
  MenuCacheStore(this._local);

  final LocalDatabase _local;

  static String _refreshedAtKey(int storeId) => 'menu_refreshed_at:$storeId';

  static String _versionKey(int storeId) => 'menu_version:$storeId';

  /// Replaces the store's cached menu in one transaction. `sort` is the
  /// server order index. [version] is the server's menu version the menu
  /// was downloaded at; null when the server gave none.
  Future<void> replace({
    required int storeId,
    required List<Map<String, dynamic>> products,
    required List<ProductCategory> categories,
    required DateTime now,
    String? version,
  }) {
    return _local.transaction((txn) async {
      await txn.delete(
        'menu_products',
        where: 'store_id = ?',
        whereArgs: [storeId],
      );
      await txn.delete(
        'menu_categories',
        where: 'store_id = ?',
        whereArgs: [storeId],
      );
      final batch = txn.batch();
      for (var i = 0; i < products.length; i++) {
        final json = products[i];
        batch.insert('menu_products', {
          'store_id': storeId,
          'product_id': _readInt(json['id']),
          'category_id': _readInt(json['category_id']),
          'sort': i,
          'json': jsonEncode(json),
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      for (var i = 0; i < categories.length; i++) {
        final category = categories[i];
        batch.insert('menu_categories', {
          'store_id': storeId,
          'category_id': category.id,
          'sort': i,
          'json': jsonEncode({
            'id': category.id,
            'store_id': category.storeId,
            'category_name': category.name,
            'description': category.description,
          }),
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      await batch.commit(noResult: true);
      await txn.insert('kv', {
        'key': _refreshedAtKey(storeId),
        'value': now.toUtc().toIso8601String(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      if (version == null) {
        await txn.delete(
          'kv',
          where: 'key = ?',
          whereArgs: [_versionKey(storeId)],
        );
      } else {
        await txn.insert('kv', {
          'key': _versionKey(storeId),
          'value': version,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  Future<List<Product>> products({
    required int storeId,
    int? categoryId,
    String search = '',
  }) async {
    final db = await _local.database;
    final rows = await db.query(
      'menu_products',
      columns: ['json'],
      where: categoryId == null
          ? 'store_id = ?'
          : 'store_id = ? AND category_id = ?',
      whereArgs: [storeId, ?categoryId],
      orderBy: 'sort',
    );
    final needle = search.trim().toLowerCase();
    return rows
        .map(
          (row) => PosMenuProductModel.fromJson(
            jsonDecode(row['json']! as String) as Map<String, dynamic>,
          ).toEntity(),
        )
        .where((product) => product.name.toLowerCase().contains(needle))
        .toList(growable: false);
  }

  Future<List<ProductCategory>> categories({required int storeId}) async {
    final db = await _local.database;
    final rows = await db.query(
      'menu_categories',
      columns: ['json'],
      where: 'store_id = ?',
      whereArgs: [storeId],
      orderBy: 'sort',
    );
    return rows
        .map(
          (row) => ProductCategoryModel.fromJson(
            jsonDecode(row['json']! as String) as Map<String, dynamic>,
          ).toEntity(),
        )
        .toList(growable: false);
  }

  /// The server's menu version the cached menu was downloaded at.
  Future<String?> version(int storeId) => _local.kv.read(_versionKey(storeId));

  Future<DateTime?> refreshedAt(int storeId) async {
    final value = await _local.kv.read(_refreshedAtKey(storeId));
    return value == null ? null : DateTime.parse(value);
  }

  static int _readInt(Object? value) {
    if (value is int) return value;
    if (value is String) return int.tryParse(value) ?? 0;
    return 0;
  }
}
