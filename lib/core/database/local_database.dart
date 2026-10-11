import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Local SQLite database used for offline mode.
class LocalDatabase {
  LocalDatabase(this._open);

  factory LocalDatabase.file() {
    return LocalDatabase(() async {
      final directory = await getDatabasesPath();
      return openDatabase(
        p.join(directory, 'calon_mantoe.db'),
        version: schemaVersion,
        onConfigure: configure,
        onCreate: createSchema,
      );
    });
  }

  static const schemaVersion = 1;

  final Future<Database> Function() _open;
  Future<Database>? _database;

  Future<Database> get database => _database ??= _open();

  Future<T> transaction<T>(Future<T> Function(Transaction txn) action) async {
    final db = await database;
    return db.transaction(action);
  }

  late final KeyValueStore kv = KeyValueStore(this);

  static Future<void> configure(Database db) async {
    await db.execute('PRAGMA foreign_keys = ON');
  }

  static Future<void> createSchema(Database db, int version) async {
    for (final statement in _schema) {
      await db.execute(statement);
    }
  }

  static const _schema = <String>[
    'CREATE TABLE cashier_sessions (id INTEGER PRIMARY KEY AUTOINCREMENT, local_id TEXT NOT NULL UNIQUE, server_id INTEGER, sync_state TEXT NOT NULL DEFAULT \'pending\', sync_error TEXT, store_id INTEGER NOT NULL, store_name TEXT, employee_id INTEGER NOT NULL, employee_name TEXT, opening_cash INTEGER NOT NULL, opening_notes TEXT, opened_at TEXT NOT NULL, closing_cash INTEGER, closing_notes TEXT, closed_at TEXT, expected_cash INTEGER, cash_difference INTEGER, status TEXT NOT NULL)',
    'CREATE TABLE orders (id INTEGER PRIMARY KEY AUTOINCREMENT, local_id TEXT NOT NULL UNIQUE, server_id INTEGER, sync_state TEXT NOT NULL DEFAULT \'pending\', sync_error TEXT, session_id INTEGER NOT NULL REFERENCES cashier_sessions(id), store_id INTEGER NOT NULL, employee_id INTEGER NOT NULL, client_order_number TEXT NOT NULL, order_number TEXT, order_type TEXT NOT NULL, table_label TEXT, customer_name TEXT, payment_method TEXT NOT NULL, subtotal INTEGER NOT NULL, discount INTEGER NOT NULL, total INTEGER NOT NULL, amount_paid INTEGER, change_amount INTEGER, ordered_at TEXT NOT NULL)',
    'CREATE TABLE order_items (id INTEGER PRIMARY KEY AUTOINCREMENT, order_id INTEGER NOT NULL REFERENCES orders(id) ON DELETE CASCADE, type TEXT NOT NULL, product_id INTEGER, name TEXT NOT NULL, unit_price INTEGER NOT NULL, quantity INTEGER NOT NULL, notes TEXT, modifiers_json TEXT NOT NULL, subtotal INTEGER NOT NULL)',
    'CREATE TABLE cash_movements (id INTEGER PRIMARY KEY AUTOINCREMENT, local_id TEXT NOT NULL UNIQUE, server_id INTEGER, sync_state TEXT NOT NULL DEFAULT \'pending\', sync_error TEXT, session_id INTEGER NOT NULL REFERENCES cashier_sessions(id), type TEXT NOT NULL, amount INTEGER NOT NULL, category TEXT, description TEXT, created_at TEXT NOT NULL)',
    'CREATE TABLE carts (id INTEGER PRIMARY KEY AUTOINCREMENT, store_id INTEGER NOT NULL, name TEXT NOT NULL, created_at TEXT NOT NULL, updated_at TEXT NOT NULL)',
    'CREATE TABLE cart_items (id INTEGER PRIMARY KEY AUTOINCREMENT, cart_id INTEGER NOT NULL REFERENCES carts(id) ON DELETE CASCADE, position INTEGER NOT NULL, type TEXT NOT NULL, product_id INTEGER, name TEXT NOT NULL, unit_price INTEGER NOT NULL, quantity INTEGER NOT NULL, notes TEXT, modifiers_json TEXT NOT NULL)',
    'CREATE TABLE menu_products (store_id INTEGER NOT NULL, product_id INTEGER NOT NULL, category_id INTEGER, sort INTEGER NOT NULL, json TEXT NOT NULL, PRIMARY KEY (store_id, product_id))',
    'CREATE TABLE menu_categories (store_id INTEGER NOT NULL, category_id INTEGER NOT NULL, sort INTEGER NOT NULL, json TEXT NOT NULL, PRIMARY KEY (store_id, category_id))',
    'CREATE TABLE outbox (id INTEGER PRIMARY KEY AUTOINCREMENT, type TEXT NOT NULL, entity_local_id TEXT NOT NULL UNIQUE, session_local_id TEXT NOT NULL, store_id INTEGER NOT NULL, payload_json TEXT NOT NULL, state TEXT NOT NULL DEFAULT \'pending\', attempts INTEGER NOT NULL DEFAULT 0, last_error_code TEXT, last_error TEXT, next_attempt_at TEXT, created_at TEXT NOT NULL)',
    'CREATE TABLE counters (key TEXT PRIMARY KEY, value INTEGER NOT NULL)',
    'CREATE TABLE kv (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
    'CREATE INDEX orders_session ON orders(session_id)',
    'CREATE INDEX cash_movements_session ON cash_movements(session_id)',
    'CREATE INDEX outbox_state ON outbox(state, next_attempt_at)',
  ];
}

/// Simple string key-value storage backed by the `kv` table.
class KeyValueStore {
  KeyValueStore(this._local);

  final LocalDatabase _local;

  Future<String?> read(String key) async {
    final db = await _local.database;
    final rows = await db.query(
      'kv',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [key],
    );
    if (rows.isEmpty) return null;
    return rows.first['value'] as String;
  }

  Future<void> write(String key, String value) async {
    final db = await _local.database;
    await db.insert('kv', {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> delete(String key) async {
    final db = await _local.database;
    await db.delete('kv', where: 'key = ?', whereArgs: [key]);
  }
}
