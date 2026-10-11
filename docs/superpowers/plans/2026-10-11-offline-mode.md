# Mode Offline Kasir (Flutter) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Kasir tetap bisa buka/tutup kasir, bertransaksi, mencetak struk, mencatat uang masuk/keluar, dan menyimpan keranjang per meja tanpa menunggu jaringan; semua data dikirim ke `POST /api/pos/sync` di belakang layar.

**Architecture:** SQLite (`sqflite`) menjadi sumber data shift. Repository lokal menulis data dan baris `outbox` dalam satu transaksi. `SyncEngine` mengirim outbox per batch (≤ 20) dan menerapkan hasil per entri. `SyncController` memegang status jaringan dan pemicu. Layar tetap memakai provider dan entitas yang sama; hanya implementasi repository yang berganti.

**Tech Stack:** Flutter 3.44 / Dart 3.12, flutter_riverpod 3.4 (provider tulis tangan), sqflite, path, sqflite_common_ffi (tes), dio.

**Spec:** `docs/superpowers/specs/2026-10-11-offline-mode-design.md` dan kontrak backend `docs/superpowers/specs/2026-10-11-offline-mode-backend-guide.md` §4.

## Global Constraints

- Semua teks di layar dan pesan error berbahasa Indonesia (AGENTS.md §5).
- Tanpa code generation; provider, model, `fromJson`, `copyWith` ditulis tangan.
- Warna hanya dari `AppColors`; tanpa `Color(0x…)`, `Colors.*` selain `white`/`transparent`/`black`, tanpa `fontFamily` (hook memblokir).
- Arah lapisan: presentation → application → domain ← data; domain hanya Dart SDK + domain lain; core tidak meng-import fitur.
- Dependensi baru yang disetujui: `sqflite`, `path`, dev `sqflite_common_ffi`. Tidak ada dependensi lain.
- Uang di SQLite: INTEGER rupiah (`double.round()`); entitas domain tetap `double`.
- Waktu di SQLite dan payload: ISO-8601 UTC (`DateTime.toUtc().toIso8601String()`); tampilan WIB.
- Nomor struk sementara: `T{storeId}-{yyMMdd WIB}-{urutan 4 digit}`, urutan per toko per tanggal WIB.
- Batch sinkron ≤ 20 entri; timeout request sinkron 30 detik.
- Status "Lambat": respons ≥ 3 detik. Jeda ulang: 30 detik, 1 menit, 2 menit, lalu 5 menit (maksimal).
- Sinkron otomatis tiap 30 detik selama ada antrian; percobaan sinkron sebelum tutup kasir 10 detik.
- Retensi: data sesi tertutup, tersinkron, dan berumur > 7 hari dihapus; `pending`/`failed` tidak pernah dihapus otomatis.
- Gate setiap task: `dart format .` → `flutter analyze` → `flutter test` hijau; `flutter build apk --debug` di task terakhir.
- Tes baru di `test/offline/` (persetujuan spec §15.2); tes widget tetap di `test/widget_test.dart`.

## Keputusan cakupan (tambahan atas spec)

- **ID lokal:** setiap tabel memakai `id INTEGER PRIMARY KEY AUTOINCREMENT` sebagai `id` entitas, ditambah `local_id` (UUID, untuk sinkron) dan `server_id`. Provider family `int` yang ada (`cashierSessionSummaryProvider(int)`, `posOrderDetailProvider(int)`, dan seterusnya) tetap dipakai apa adanya.
- **Riwayat dan Rekap Kas** menampilkan data lokal saja (7 hari terakhir ditambah semua yang belum terkirim). Riwayat yang lebih tua tidak diambil dari server pada iterasi ini; datanya tetap ada di backend/admin. Ini menyederhanakan spec §7 ("sesi di luar retensi diambil dari server").
- **`ApiCartRepository`** dipangkas menjadi `getCarts` untuk impor sekali saat bootstrap; `CreateCashOrderRequest` dan `createCashOrder` dihapus (menghapus satu-satunya pengecualian lapisan domain → data).

## Review Focus

- **Pergantian hari WIB:** order pukul 23:30 UTC adalah hari berikutnya di WIB, jadi urutan struk mulai dari 0001 → tes di Task 2.
- **Pemicu sinkron bersamaan** (timer, nudge, tombol) hanya menjalankan satu putaran → tes di Task 9.
- **Antrian besar setelah offline lama** (≥ 45 entri) habis dalam satu panggilan sinkron, berurutan per batch 20 → tes di Task 8.
- **Sesi dibuka offline lalu aplikasi ditutup** sebelum sinkron: dibuka lagi, sesi tetap aktif dan Bayar tetap jalan → tes di Task 5.
- **Item manual** (tanpa `product_id`) dan modifier masuk payload dengan bentuk kontrak → tes di Task 6.

---

## Struktur file

| File | Tanggung jawab |
|---|---|
| `lib/core/database/local_database.dart` | Membuka SQLite, skema v1, `transaction`, `KeyValueStore` |
| `lib/core/database/database_providers.dart` | `localDatabaseProvider`, `clockProvider` |
| `lib/core/ids/uuid.dart` | `newUuidV4()` (dipindah dari `CartController`) |
| `lib/features/sync/domain/entities/sync_state.dart` | `enum SyncState { pending, synced, failed, ignored }` |
| `lib/features/sync/domain/entities/outbox_entry.dart` | `OutboxEntry`, `SyncEntryType`, `OutboxState` |
| `lib/features/sync/domain/entities/sync_result.dart` | `SyncResult`, `SyncResultStatus` |
| `lib/features/sync/domain/entities/sync_status.dart` | `SyncStatus`, `NetworkState`, `SyncCounts` |
| `lib/features/sync/domain/repositories/outbox_repository.dart` | Antrian lokal (interface) |
| `lib/features/sync/domain/repositories/sync_repository.dart` | Kirim ke server + ping (interface) |
| `lib/features/sync/domain/batch_selector.dart` | Aturan urutan batch (fungsi murni) |
| `lib/features/sync/data/outbox_writer.dart` | `enqueue` di dalam transaksi pemanggil |
| `lib/features/sync/data/sqlite_outbox_repository.dart` | Implementasi outbox + penerapan hasil ke tabel entitas + purge |
| `lib/features/sync/data/api_sync_repository.dart` | `POST /pos/sync`, `GET /me` sebagai ping |
| `lib/features/sync/application/sync_engine.dart` | Satu putaran sinkron |
| `lib/features/sync/application/sync_providers.dart` | Provider + `SyncController` |
| `lib/features/sync/presentation/sync_status_indicator.dart` | Indikator di top bar |
| `lib/features/sync/presentation/sync_panel.dart` | Panel Sinkronisasi (dialog) |
| `lib/features/cashier/domain/entities/order_totals.dart` | Hitungan subtotal/total/kembalian |
| `lib/features/cashier/domain/entities/place_order_request.dart` | Input checkout lokal |
| `lib/features/cashier/domain/entities/session_summary_calculator.dart` | Rekap sesi dari data lokal |
| `lib/features/cashier/domain/entities/temp_order_number.dart` | Format nomor struk sementara |
| `lib/features/cashier/data/local/menu_cache_store.dart` | Tabel `menu_products`, `menu_categories` |
| `lib/features/cashier/data/local/cached_menu_repository.dart` | `MenuRepository` dari cache |
| `lib/features/cashier/data/local/local_cart_repository.dart` | Keranjang per meja |
| `lib/features/cashier/data/local/local_cashier_session_repository.dart` | Sesi, uang masuk/keluar, rekap |
| `lib/features/cashier/data/local/local_order_repository.dart` | Order, nomor struk, riwayat |
| `lib/features/cashier/data/local/local_mappers.dart` | Baris SQLite ↔ entitas, `formatRupiah`, `initialsOf` |
| `lib/features/cashier/application/menu_cache_refresher.dart` | Isi ulang cache dari API |
| `lib/features/cashier/application/offline_bootstrapper.dart` | Persiapan pertama per toko |
| `lib/features/auth/data/auth_user_cache.dart` | User terakhir login di `kv` |
| `test/offline/test_database.dart` | `openTestDatabase()` in-memory |

---

### Task 1: Dependensi dan `LocalDatabase`

**Files:**
- Modify: `pubspec.yaml`
- Create: `lib/core/database/local_database.dart`, `lib/core/database/database_providers.dart`, `lib/core/ids/uuid.dart`
- Modify: `lib/features/cashier/application/cart_providers.dart` (pakai `newUuidV4()`, hapus `_newCheckoutKey`)
- Test: `test/offline/test_database.dart`, `test/offline/local_database_test.dart`

**Interfaces:**
- Produces:
  - `class LocalDatabase { LocalDatabase(Future<Database> Function() open); factory LocalDatabase.file(); Future<Database> get database; Future<T> transaction<T>(Future<T> Function(Transaction txn) action); KeyValueStore get kv; static const schemaVersion = 1; static Future<void> configure(Database db); static Future<void> createSchema(Database db, int version); }`
  - `class KeyValueStore { Future<String?> read(String key); Future<void> write(String key, String value); Future<void> delete(String key); }`
  - `final localDatabaseProvider = Provider<LocalDatabase>((ref) => LocalDatabase.file());`
  - `final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);`
  - `String newUuidV4()`
  - `Future<LocalDatabase> openTestDatabase()` (tes; `sqfliteFfiInit()` + `databaseFactoryFfi` + `inMemoryDatabasePath`, `singleInstance: false`)

- [ ] **Step 1:** `flutter pub add sqflite path` lalu `flutter pub add dev:sqflite_common_ffi` (guard meminta persetujuan pengguna).
- [ ] **Step 2: Write failing tests** in `test/offline/local_database_test.dart`:
  - `schema creates every table` — `sqlite_master` berisi `cashier_sessions, orders, order_items, cash_movements, carts, cart_items, menu_products, menu_categories, outbox, counters, kv`.
  - `transaction rolls back every write when the action throws` — insert ke `carts` lalu lempar `StateError` di dalam `transaction`; `SELECT COUNT(*) FROM carts` = 0.
  - `foreign keys cascade cart items` — hapus `carts` → `cart_items`-nya ikut terhapus.
  - `kv store reads back written values` — `write('a','1')`, `read('a') == '1'`, `delete('a')`, `read('a') == null`.
  - `newUuidV4 returns version 4 uuids` — cocok `^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$`, dua panggilan berbeda.
- [ ] **Step 3: Run** `flutter test test/offline/local_database_test.dart` → FAIL (file belum ada). Kalau `sqflite_common_ffi` tidak menemukan `sqlite3.dll` di Windows, letakkan `sqlite3.dll` resmi di PATH atau di folder proyek tes dan catat di `AGENTS.md` §8 (Task 14).
- [ ] **Step 4: Implement** `LocalDatabase` dengan skema berikut (`onConfigure: PRAGMA foreign_keys = ON`, `onCreate: createSchema`):

```sql
CREATE TABLE cashier_sessions (id INTEGER PRIMARY KEY AUTOINCREMENT, local_id TEXT NOT NULL UNIQUE, server_id INTEGER, sync_state TEXT NOT NULL DEFAULT 'pending', sync_error TEXT, store_id INTEGER NOT NULL, store_name TEXT, employee_id INTEGER NOT NULL, employee_name TEXT, opening_cash INTEGER NOT NULL, opening_notes TEXT, opened_at TEXT NOT NULL, closing_cash INTEGER, closing_notes TEXT, closed_at TEXT, expected_cash INTEGER, cash_difference INTEGER, status TEXT NOT NULL);
CREATE TABLE orders (id INTEGER PRIMARY KEY AUTOINCREMENT, local_id TEXT NOT NULL UNIQUE, server_id INTEGER, sync_state TEXT NOT NULL DEFAULT 'pending', sync_error TEXT, session_id INTEGER NOT NULL REFERENCES cashier_sessions(id), store_id INTEGER NOT NULL, employee_id INTEGER NOT NULL, client_order_number TEXT NOT NULL, order_number TEXT, order_type TEXT NOT NULL, table_label TEXT, customer_name TEXT, payment_method TEXT NOT NULL, subtotal INTEGER NOT NULL, discount INTEGER NOT NULL, total INTEGER NOT NULL, amount_paid INTEGER, change_amount INTEGER, ordered_at TEXT NOT NULL);
CREATE TABLE order_items (id INTEGER PRIMARY KEY AUTOINCREMENT, order_id INTEGER NOT NULL REFERENCES orders(id) ON DELETE CASCADE, type TEXT NOT NULL, product_id INTEGER, name TEXT NOT NULL, unit_price INTEGER NOT NULL, quantity INTEGER NOT NULL, notes TEXT, modifiers_json TEXT NOT NULL, subtotal INTEGER NOT NULL);
CREATE TABLE cash_movements (id INTEGER PRIMARY KEY AUTOINCREMENT, local_id TEXT NOT NULL UNIQUE, server_id INTEGER, sync_state TEXT NOT NULL DEFAULT 'pending', sync_error TEXT, session_id INTEGER NOT NULL REFERENCES cashier_sessions(id), type TEXT NOT NULL, amount INTEGER NOT NULL, category TEXT, description TEXT, created_at TEXT NOT NULL);
CREATE TABLE carts (id INTEGER PRIMARY KEY AUTOINCREMENT, store_id INTEGER NOT NULL, name TEXT NOT NULL, created_at TEXT NOT NULL, updated_at TEXT NOT NULL);
CREATE TABLE cart_items (id INTEGER PRIMARY KEY AUTOINCREMENT, cart_id INTEGER NOT NULL REFERENCES carts(id) ON DELETE CASCADE, position INTEGER NOT NULL, type TEXT NOT NULL, product_id INTEGER, name TEXT NOT NULL, unit_price INTEGER NOT NULL, quantity INTEGER NOT NULL, notes TEXT, modifiers_json TEXT NOT NULL);
CREATE TABLE menu_products (store_id INTEGER NOT NULL, product_id INTEGER NOT NULL, category_id INTEGER, sort INTEGER NOT NULL, json TEXT NOT NULL, PRIMARY KEY (store_id, product_id));
CREATE TABLE menu_categories (store_id INTEGER NOT NULL, category_id INTEGER NOT NULL, sort INTEGER NOT NULL, json TEXT NOT NULL, PRIMARY KEY (store_id, category_id));
CREATE TABLE outbox (id INTEGER PRIMARY KEY AUTOINCREMENT, type TEXT NOT NULL, entity_local_id TEXT NOT NULL UNIQUE, session_local_id TEXT NOT NULL, store_id INTEGER NOT NULL, payload_json TEXT NOT NULL, state TEXT NOT NULL DEFAULT 'pending', attempts INTEGER NOT NULL DEFAULT 0, last_error_code TEXT, last_error TEXT, next_attempt_at TEXT, created_at TEXT NOT NULL);
CREATE TABLE counters (key TEXT PRIMARY KEY, value INTEGER NOT NULL);
CREATE TABLE kv (key TEXT PRIMARY KEY, value TEXT NOT NULL);
CREATE INDEX orders_session ON orders(session_id);
CREATE INDEX cash_movements_session ON cash_movements(session_id);
CREATE INDEX outbox_state ON outbox(state, next_attempt_at);
```

  Isi kolom outbox per jenis entri:
  - `session_open`: `entity_local_id` = `local_id` sesi.
  - `session_close`: `entity_local_id` = UUID baru, karena backend memvalidasi `local_id` sebagai UUID.
  - Semua jenis entri mengisi `session_local_id` dengan `local_id` sesinya.
- [ ] **Step 5: Run** test file → PASS; lalu gate penuh → hijau.
- [ ] **Step 6: Commit** `feat: add local SQLite database for offline mode`.

### Task 2: Aturan domain (total, nomor struk, rekap sesi, status sinkron)

**Files:**
- Create: `lib/features/sync/domain/entities/sync_state.dart`, `lib/features/cashier/domain/entities/order_totals.dart`, `.../temp_order_number.dart`, `.../session_summary_calculator.dart`, `.../place_order_request.dart`
- Modify: `lib/features/cashier/domain/entities/pos_order.dart`, `cashier_session.dart`, `cash_movement.dart`
- Test: `test/offline/domain_rules_test.dart`

**Interfaces:**
- Produces:
  - `enum SyncState { pending, synced, failed, ignored }` + `static SyncState parse(String value)` (nilai tak dikenal → `pending`).
  - `class OrderTotals { const OrderTotals({required double subtotal, required double discount, required double total, double? amountPaid, double? changeAmount}); factory OrderTotals.compute({required List<CartItem> items, required double discount, required String paymentMethod, double? amountPaid}); }` — `subtotal = Σ item.subtotal`; `discount` dibatasi ke `[0, subtotal]`; `total = subtotal − discount`; tunai: `amountPaid` wajib ≥ `total` (lempar `ArgumentError('Pembayaran kurang')`), `changeAmount = amountPaid − total`; non-tunai: `amountPaid` dan `changeAmount` = `null`.
  - `String formatTempOrderNumber({required int storeId, required DateTime orderedAtUtc, required int sequence})` → `T1-261011-0042`; tanggal = `orderedAtUtc.add(Duration(hours: 7))`.
  - `String tempOrderCounterKey({required int storeId, required DateTime orderedAtUtc})` → `order_seq:1:2026-10-11` (tanggal WIB).
  - `CashierSessionSummary computeSessionSummary({required CashierSession session, required List<PosOrder> orders, required List<CashMovement> movements})` — `expectedCash = openingCash + cashSales + cashIn − cashOut`; per metode `cash`, `qris`, `transfer`; `totalOrders = orders.length`; `closingCash`/`cashDifference` dari sesi.
  - `class PlaceOrderRequest { const PlaceOrderRequest({required int storeId, required int employeeId, required int sessionId, required String orderType, required String paymentMethod, required double discount, required List<CartItem> items, double? amountPaid, String? tableLabel, String? customerName, int? savedCartId}); }`
  - `PosOrder` tambah field `String? localId`, `String? clientOrderNumber`, `SyncState syncState = SyncState.synced`, `String? syncError`.
  - `CashierSession` tambah `String? localId`, `int? serverId`, `SyncState syncState = SyncState.synced`, `String? closedAt`, `double? closingCash`.
  - `CashMovement` tambah `SyncState syncState = SyncState.synced`.
- [ ] **Step 1: Write failing tests:**
  - `order totals clamp discount and compute change` — items subtotal 25000, discount 30000, cash, paid 0 → `total == 0`, `discount == 25000`, `changeAmount == 0`.
  - `cash payment below total throws` — total 22000, paid 20000 → `throwsArgumentError`.
  - `non cash payment has no amount paid` — `qris` → `amountPaid == null`, `changeAmount == null`.
  - `temp order number uses the WIB date` — `orderedAtUtc: DateTime.utc(2026,10,11,23,30)`, sequence 1 → `'T1-261012-0001'`; counter key `'order_seq:1:2026-10-12'`.
  - `session summary follows the expected cash formula` — opening 500000; orders cash 22000 + 10000, qris 15000, transfer 5000; cash_in 50000; cash_out 20000 → `cashSales 32000`, `qrisSales 15000`, `transferSales 5000`, `expectedCash 562000`, `totalOrders 4`.
- [ ] **Step 2: Run** `flutter test test/offline/domain_rules_test.dart` → FAIL.
- [ ] **Step 3: Implement** the interfaces above (domain imports only Dart SDK and domain files).
- [ ] **Step 4: Run** → PASS; gate → hijau (field baru punya default, jadi kode lama tetap terkompilasi).
- [ ] **Step 5: Commit** `feat: add offline order totals, temp numbers and session summary rules`.

### Task 3: Outbox (antrian lokal) dan pemilih batch

**Files:**
- Create: `lib/features/sync/domain/entities/outbox_entry.dart`, `sync_result.dart`, `sync_status.dart`, `lib/features/sync/domain/repositories/outbox_repository.dart`, `lib/features/sync/domain/batch_selector.dart`, `lib/features/sync/data/outbox_writer.dart`, `lib/features/sync/data/sqlite_outbox_repository.dart`
- Test: `test/offline/outbox_test.dart`

**Interfaces:**
- Consumes: `LocalDatabase`, `SyncState`.
- Produces:
  - `enum SyncEntryType { sessionOpen('session_open'), order('order'), cashMovement('cash_movement'), sessionClose('session_close') }` dengan `final String wire`.
  - `enum OutboxState { pending, inFlight, failed }` (disimpan `pending`/`in_flight`/`failed`).
  - `class OutboxEntry { final int id; final SyncEntryType type; final String entityLocalId; final String sessionLocalId; final int storeId; final Map<String, dynamic> payload; final OutboxState state; final int attempts; final String? lastErrorCode; final String? lastError; final DateTime? nextAttemptAt; final DateTime createdAt; }`
  - `enum SyncResultStatus { ok, rejected, retry }`; `class SyncResult { final String localId; final SyncResultStatus status; final int? serverId; final String? orderNumber; final String? code; final String? message; final bool duplicate; }`
  - `class SyncCounts { final int pending; final int failed; final Map<SyncEntryType, int> pendingByType; }`
  - `class OutboxWriter { static Future<void> enqueue(Transaction txn, {required SyncEntryType type, required String entityLocalId, required String sessionLocalId, required int storeId, required Map<String, dynamic> payload, required DateTime now}); }`
  - `List<OutboxEntry> selectBatch(List<OutboxEntry> ordered, {required DateTime now, int limit = 20})` — masukan: semua entri `pending`/`failed` urut `id`; ambil entri `pending` yang `nextAttemptAt` null atau ≤ `now`; lewati entri sesi X bila `session_open` X ada di antrian tapi belum terpilih lebih dulu di batch ini; lewati `session_close` X bila masih ada entri lain sesi X di antrian yang belum terpilih lebih dulu.
  - `abstract class OutboxRepository { Future<void> resetInFlight(); Future<List<OutboxEntry>> nextBatch({required int storeId, required DateTime now, int limit = 20}); Future<void> markInFlight(List<int> ids); Future<void> releaseForRetry(List<int> ids, {required DateTime now}); Future<void> applyResults(List<OutboxEntry> batch, List<SyncResult> results, {required DateTime now}); Future<SyncCounts> counts({required int storeId}); Future<List<OutboxEntry>> attention({required int storeId}); Future<void> retry(int id); Future<void> ignore(int id); Future<int> purgeSynced({required DateTime olderThan}); }`
  - `class SqliteOutboxRepository implements OutboxRepository { SqliteOutboxRepository(LocalDatabase db); }`
- Jeda ulang: `attempts` setelah naik → 1: 30 detik, 2: 1 menit, 3: 2 menit, ≥ 4: 5 menit.
- `applyResults` dalam satu transaksi:
  - `ok`: hapus baris outbox. Isi `server_id` dan `sync_state='synced'` pada entitas. Entitas ditemukan lewat `entity_local_id`, kecuali `session_close` yang ditemukan lewat `session_local_id`. Untuk `order`, isi juga `order_number`. Untuk `session_open`, set sesi `synced` hanya bila tidak ada entri `session_close` sesi itu di antrian. Untuk `session_close`, sesi menjadi `synced`.
  - `rejected`: outbox `failed`, `last_error_code`/`last_error` diisi; entitas `sync_state='failed'`, `sync_error` = pesan server.
  - `retry`: kembali `pending`, `attempts + 1`, `next_attempt_at` = jeda ulang.
- `ignore(id)`: hapus baris outbox, entitas `sync_state='ignored'`. `retry(id)`: outbox `pending`, `attempts = 0`, `next_attempt_at = null`, entitas `pending`.
- `purgeSynced`: hapus `cashier_sessions` berstatus `closed` + `synced` dengan `closed_at < olderThan` dan semua `orders`/`order_items`/`cash_movements` sesi itu, hanya bila tidak ada data sesi itu yang berstatus `pending`/`failed` dan tidak ada baris outbox sesi itu.

- [ ] **Step 1: Write failing tests:**
  - `selectBatch keeps FIFO and waits for the session open` — antrian [open X (failed), order X, order Y] dengan Y sesi lain yang sudah tersinkron → batch = [order Y].
  - `selectBatch lets an order follow its session open in the same batch` — [open X, order X] → keduanya.
  - `selectBatch holds the session close until its entries are synced` — [order X (nextAttemptAt di masa depan), close X] → batch kosong; [close X] saja → [close X].
  - `selectBatch respects the limit of 20` — 45 order siap → 20 pertama urut `id`.
  - `applyResults ok deletes the row and stores the final order number` — order lokal + outbox → hasil `ok` (`serverId 31`, `orderNumber 'ORD-1'`) → outbox kosong, `orders.order_number == 'ORD-1'`, `sync_state == 'synced'`, `server_id == 31`.
  - `applyResults rejected marks entity failed with the server message` — `code 'product_not_found'`, `message 'Produk tidak ditemukan di toko ini: 99.'` → outbox `failed`, `orders.sync_error` = pesan.
  - `applyResults retry backs off` — `attempts` 0 → 1, `next_attempt_at == now + 30s`; diulang sampai `attempts` 5 → `+5 menit`.
  - `resetInFlight returns stuck rows to pending`.
  - `ignore keeps the order but drops it from the queue` — outbox kosong, `orders.sync_state == 'ignored'`.
  - `purgeSynced keeps sessions with unsynced data` — sesi tertutup 8 hari lalu dengan satu order `failed` tetap ada; sesi lain yang bersih terhapus beserta ordernya.
- [ ] **Step 2: Run** `flutter test test/offline/outbox_test.dart` → FAIL.
- [ ] **Step 3: Implement** the interfaces above.
- [ ] **Step 4: Run** → PASS; gate → hijau.
- [ ] **Step 5: Commit** `feat: add offline outbox and batch selection`.

### Task 4: Cache menu

**Files:**
- Create: `lib/features/cashier/data/local/menu_cache_store.dart`, `cached_menu_repository.dart`, `local_mappers.dart`, `lib/features/cashier/application/menu_cache_refresher.dart`
- Modify: `lib/features/cashier/data/repositories/api_menu_repository.dart` (tambah `fetchMenuPageJson`), `lib/features/cashier/application/menu_providers.dart`, `lib/features/cashier/presentation/pages/cashier_demo/transaction_products.dart` (tarik-untuk-segarkan memanggil refresher), `lib/features/products/application/menu_product_providers.dart:219-221` (setelah perubahan produk, refresh cache)
- Test: `test/offline/menu_cache_test.dart`, `test/widget_test.dart` (override provider baru)

**Interfaces:**
- Consumes: `LocalDatabase`.
- Produces:
  - `String formatRupiah(double value)` dan `String initialsOf(String name)` di `local_mappers.dart` (sama dengan `PosMenuProductModel`).
  - `ApiMenuRepository.fetchMenuPageJson({required int storeId, required int page})` → `({List<Map<String, dynamic>> items, int lastPage})` (`/pos/menu` dengan `per_page: 100`, `page`); `getCategories` dipakai apa adanya.
  - `class MenuCacheStore { MenuCacheStore(LocalDatabase db); Future<void> replace({required int storeId, required List<Map<String, dynamic>> products, required List<ProductCategory> categories, required DateTime now}); Future<List<Product>> products({required int storeId, int? categoryId, String search = ''}); Future<List<ProductCategory>> categories({required int storeId}); Future<DateTime?> refreshedAt(int storeId); }` — `category_id` diambil dari `json['category_id']`; pencarian = `name` mengandung teks, tidak peka huruf besar; urutan = urutan dari server.
  - `class CachedMenuRepository implements MenuRepository { CachedMenuRepository(MenuCacheStore store); }`
  - `class MenuCacheRefresher { MenuCacheRefresher(ApiMenuRepository api, MenuCacheStore store, DateTime Function() now); Future<void> refresh(int storeId); }` — ambil semua halaman sampai `lastPage`, lalu `replace`.
  - Provider: `apiMenuRepositoryProvider` (ApiMenuRepository), `menuCacheStoreProvider`, `menuRepositoryProvider` → `CachedMenuRepository`, `menuCacheRefresherProvider`.
- [ ] **Step 1: Write failing tests:**
  - `cached menu filters by category and search` — 3 produk (2 kategori) → `products(categoryId: 2)` 1 item; `search: 'KOPI'` cocok 'Kopi Original'; `price == 'Rp11.000'`, `initials == 'JY'`.
  - `cached menu keeps modifiers` — produk dengan `modifiers` di JSON → `Product.modifiers.length == 1`.
  - `refresher fetches every page and replaces the cache` — fake API 2 halaman (100 + 3) → 103 produk; refresh kedua dengan 1 produk → 1 produk.
  - `refresher keeps the old cache when the network fails` — fake API melempar `ApiException` → cache lama utuh, exception diteruskan.
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement**; di `widget_test.dart` override `menuRepositoryProvider` tetap dengan `_FakeMenuRepository` dan tambah override `menuCacheRefresherProvider` dengan fake no-op.
- [ ] **Step 4: Run** → PASS; gate → hijau.
- [ ] **Step 5: Commit** `feat: serve the POS menu from a local cache`.

### Task 5: Sesi kasir dan uang masuk/keluar lokal

**Files:**
- Modify: `lib/features/cashier/domain/repositories/cashier_session_repository.dart`, `lib/features/cashier/application/cashier_session_providers.dart`, `lib/features/cashier/presentation/pages/cashier_demo/cash_movement_dialog.dart`, `open_cashier_dialog.dart`
- Create: `lib/features/cashier/data/local/local_cashier_session_repository.dart`
- Test: `test/offline/local_cashier_session_repository_test.dart`, `test/widget_test.dart`

**Interfaces:**
- Consumes: `LocalDatabase`, `OutboxWriter`, `computeSessionSummary`, `newUuidV4`, `clockProvider`.
- Produces:
  - Di `CashierSessionRepository`:
    - `openSession` menjadi `openSession({required int storeId, required int employeeId, required double openingCash, String? openingNotes, String? employeeName, String? storeName})`.
    - `closeSession` menjadi `closeSession({required int sessionId, required double closingCash, String? closingNotes})`.
    - Method lain tidak berubah. `addCashMovement` mengembalikan `Future<void>`.
  - `class LocalCashierSessionRepository implements CashierSessionRepository { LocalCashierSessionRepository(LocalDatabase db, DateTime Function() now); }`:
    - `openSession`: tolak (`ApiException('Masih ada sesi kasir yang terbuka.')`) bila sesi `open` untuk karyawan dan toko itu sudah ada; tulis sesi lalu enqueue `session_open` dengan payload `{store_id, employee_id, opening_cash, opening_notes, opened_at}`.
    - `addCashMovement`: tolak bila sesi tidak `open` (`'Sesi kasir sudah ditutup.'`); enqueue `cash_movement` dengan payload `{session_local_id, session_server_id, type, amount, category, description, created_at}`.
    - `closeSession`: hitung `computeSessionSummary`, simpan `closing_cash`, `expected_cash`, `cash_difference`, `closed_at`, `status='closed'`, `sync_state='pending'`; enqueue `session_close` dengan payload `{session_local_id, session_server_id, closing_cash, closing_notes, closed_at, client_summary: {expected_cash, cash_sales, non_cash_sales, cash_in, cash_out, order_count}}`.
    - `getCurrentSession(storeId)`: sesi lokal `open` terbaru toko itu.
    - `getSessions`: urut `opened_at` menurun.
    - `getSummary`, `getOrders`, `getCashMovements`, `getPrintSummary`: dari tabel lokal.
  - `CurrentCashierSessionController.addCashMovement({required String type, required double amount, String? category, String? description})`: memanggil repository, lalu meng-invalidate `cashierSessionSummaryProvider(id)` dan `cashMovementsProvider(id)`. Dialog uang masuk/keluar memanggil controller ini, bukan repository; ini sekaligus melunasi utang teknis dari AGENTS.md §5.
  - `openSession` di controller mengirim `employeeId`, `employeeName` (nama user), dan `storeName` (dari `accessibleStoresProvider` bila ada).
  - `cashierSessionRepositoryProvider` → `LocalCashierSessionRepository`.
- [ ] **Step 1: Write failing tests:**
  - `open session writes the session and queues session_open` — 1 sesi `open`, outbox 1 baris `session_open` dengan `payload['opening_cash'] == 500000` (int).
  - `second open session for the same employee is refused`.
  - `session survives reopening the database` — buka sesi, buat `LocalCashierSessionRepository` baru di DB yang sama → `getCurrentSession` mengembalikan sesi itu (**Review Focus**).
  - `cash movement into closed session is refused`.
  - `close session stores the local summary and queues session_close last` — opening 500000, order tunai 22000 (insert langsung), cash_out 20000, closing 500000 → `expected_cash 502000`, `cash_difference -2000`, outbox terakhir `session_close` dengan `client_summary.order_count == 1`.
  - `print summary uses local orders and movements`.
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement**; perbarui `_FakeCashierSessionRepository` di `widget_test.dart` ke signature baru; tes widget uang masuk tetap memeriksa `lastCashMovement*` lewat controller.
- [ ] **Step 4: Run** → PASS; gate → hijau.
- [ ] **Step 5: Commit** `feat: run cashier sessions and cash movements locally`.

### Task 6: Checkout lokal dan order

**Files:**
- Modify: `lib/features/cashier/domain/repositories/order_repository.dart`, `lib/features/cashier/application/cart_providers.dart`, `lib/features/cashier/presentation/pages/cashier_demo/payment_screen.dart`, `receipt_card.dart`, `lib/features/cashier/data/repositories/bluetooth_receipt_printer/receipt_bytes.dart`
- Create: `lib/features/cashier/data/local/local_order_repository.dart`
- Delete: `lib/features/cashier/data/models/create_cash_order_request.dart`, `lib/features/cashier/data/repositories/api_order_repository.dart` (`createCashOrder`; `getOrders`/`getOrderDetail` kini lokal)
- Test: `test/offline/local_order_repository_test.dart`, `test/widget_test.dart`

**Interfaces:**
- Consumes: `PlaceOrderRequest`, `OrderTotals`, `formatTempOrderNumber`, `tempOrderCounterKey`, `OutboxWriter`, `LocalDatabase`.
- Produces:
  - `abstract class OrderRepository { Future<PosOrder> placeOrder(PlaceOrderRequest request); Future<List<PosOrder>> getOrders({required int storeId}); Future<PosOrder> getOrderDetail({required int orderId}); }`
  - `class LocalOrderRepository implements OrderRepository { LocalOrderRepository(LocalDatabase db, DateTime Function() now); }`. `placeOrder` menjalankan semua langkah berikut dalam **satu transaksi**:
    1. Pastikan sesi `open` (`ApiException('Buka kasir terlebih dahulu di Rekap Kas.')`).
    2. Hitung `OrderTotals.compute`.
    3. Naikkan `counters[tempOrderCounterKey]`.
    4. Simpan `orders` dan `order_items`.
    5. Hapus `carts` bila `savedCartId` ada.
    6. Enqueue `order`.
  - Payload order mengikuti kontrak backend §4.3:
    - Item `custom`: `product_id: null`, `modifiers: []`.
    - Modifier: `{modifier_id, name, price_delta, quantity}`.
    - `session_server_id` dari `cashier_sessions.server_id`.
  - Bentuk `PosOrder` dari repository:
    - `id` = id lokal;
    - `orderNumber` = `order_number ?? client_order_number`;
    - `clientOrderNumber` = nomor sementara;
    - `paymentStatus 'paid'`, `orderStatus 'preparing'`;
    - `createdAt` = `ordered_at`.
  - `CartController.checkout({orderType, paymentMethod, amountPaid, discount, tableLabel, customerName})` (signature tetap):
    - Membangun `PlaceOrderRequest` dari `state.items`, sesi aktif (`currentCashierSessionProvider`), dan `savedCartId: state.selectedCartId`.
    - Memanggil `placeOrder` dan membuang keranjang meja yang dibayar dari `state.carts`. Tidak lagi memanggil `save()` lebih dulu. Panggilan `nudge()` ditambahkan di Task 9.
    - Loop retry dan idempotency key dihapus.
  - Struk (`receipt_card.dart` dan `receipt_bytes.dart`): bila `clientOrderNumber != null && clientOrderNumber != orderNumber`, tampilkan baris tambahan "Struk: {clientOrderNumber}" di bawah nomor order.
  - `orderRepositoryProvider` → `LocalOrderRepository`; `posOrdersProvider` dan `posOrderDetailProvider` tidak berubah namanya.
  - `checkout` dihapus dari `CartRepository` dan `ApiCartRepository`, beserta tes unit checkout/idempotency-nya. Sampai Task 7, keranjang meja masih di server: `savedCartId` hanya dipakai untuk membuang keranjang dari `state.carts`, dan penghapusan baris `carts` lokal belum berdampak.
- [ ] **Step 1: Write failing tests:**
  - `placeOrder saves order items and queues the order atomically` — 1 order, 2 item, 1 outbox `order`; `payload['total'] == 22000`, `payload['client_order_number'] == 'T1-261011-0001'`.
  - `placeOrder numbers orders per store per WIB day` — dua order hari yang sama → `-0001`, `-0002`; order pukul 23:30 UTC → hari berikutnya `-0001`.
  - `placeOrder payload carries custom items and modifiers` — item custom → `{'type': 'custom', 'product_id': null, 'modifiers': []}`; item menu dengan modifier → `modifiers[0] == {'modifier_id': 5, 'name': 'Extra shot', 'price_delta': 3000, 'quantity': 1}` (**Review Focus**).
  - `placeOrder deletes the paid table cart`.
  - `placeOrder without an open session is refused and writes nothing`.
  - `placeOrder rolls back when the outbox write fails` — paksa `entity_local_id` duplikat → tidak ada baris `orders`.
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement**. Di `widget_test.dart`:
  - `_FakeOrderRepository` mengimplementasi `placeOrder` dan mencatat `lastPlaced`.
  - Lima tes checkout widget memeriksa `orderRepository.lastPlaced` (metode bayar, diskon, meja, pemesan, item), bukan `cartRepository.lastCheckout*`.
  - Tes `'cart checkout sends idempotency key'` dihapus; idempotensi kini milik sinkronisasi.
- [ ] **Step 4: Run** → PASS; gate → hijau.
- [ ] **Step 5: Commit** `feat: place orders locally and print temporary receipt numbers`.

### Task 7: Keranjang per meja lokal

**Files:**
- Modify: `lib/features/cashier/domain/repositories/cart_repository.dart`, `lib/features/cashier/application/cart_providers.dart`
- Create: `lib/features/cashier/data/local/local_cart_repository.dart`
- Modify: `lib/features/cashier/data/repositories/api_cart_repository.dart` (sisakan `getCarts`, hapus `implements CartRepository`)
- Test: `test/offline/local_cart_repository_test.dart`, `test/widget_test.dart`

**Interfaces:**
- Consumes: `LocalDatabase`, `formatRupiah`, `initialsOf`.
- Produces:
  - `abstract class CartRepository { Future<List<PosCart>> getCarts({required int storeId}); Future<PosCart> createCart({required int storeId, required String name}); Future<PosCart> getCart({required int cartId}); Future<PosCart> updateCart({required int cartId, required String name}); Future<void> deleteCart({required int cartId}); Future<PosCart> syncItems({required int cartId, required List<CartItem> items}); Future<void> clearCartItems({required int cartId}); }`
  - `class LocalCartRepository implements CartRepository { LocalCartRepository(LocalDatabase db, DateTime Function() now); }` — `PosCart.status = 'active'`; item menu dibangun ulang sebagai `Product(id, initialsOf(name), name, formatRupiah(unitPrice), unitPrice)`; modifier disimpan sebagai `[{id, name, price_delta, quantity}]`.
  - `ApiCartRepository.getCarts({required int storeId})` saja (dipakai Task 12).
  - `cartRepositoryProvider` → `LocalCartRepository`.
- `CartController` memakai interface baru untuk `load`, `createCart`, `selectCart`, `renameCart`, `deleteSelectedCart`, `save`, `clear`. `checkout` sudah memakai `placeOrder` sejak Task 6 dan tidak berubah di sini.
- [ ] **Step 1: Write failing tests:**
  - `saved cart round-trips menu and custom items` — `syncItems` dengan item menu (2 modifier, catatan) dan item custom → `getCart` mengembalikan baris yang `sameLineAs` aslinya, urutan sama, `subtotal` sama.
  - `syncItems replaces previous items` — sync 3 item lalu 1 item → 1 item.
  - `getCarts only returns the store's carts`.
  - `deleteCart removes its items`.
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement**; perbarui `_FakeCartRepository` di `widget_test.dart` ke interface baru. Hapus tes unit `ApiCartRepository` untuk sinkron dan item, karena keranjang tidak lagi dikirim ke server.
- [ ] **Step 4: Run** → PASS; gate → hijau.
- [ ] **Step 5: Commit** `feat: keep saved table carts on the device`.

### Task 8: Mesin sinkron dan API sinkron

**Files:**
- Create: `lib/features/sync/domain/repositories/sync_repository.dart`, `lib/features/sync/data/api_sync_repository.dart`, `lib/features/sync/application/sync_engine.dart`
- Modify: `lib/core/network/api_client.dart` (tambah `postJsonWithTimeout(path, {body, required Duration receiveTimeout})`)
- Test: `test/offline/api_sync_repository_test.dart`, `test/offline/sync_engine_test.dart`

**Interfaces:**
- Consumes: `OutboxRepository`, `OutboxEntry`, `SyncResult`, `ApiClient`.
- Produces:
  - `abstract class SyncRepository { Future<List<SyncResult>> push({required int storeId, required List<OutboxEntry> entries}); Future<Duration> ping(); }`
  - `class ApiSyncRepository implements SyncRepository { ApiSyncRepository(ApiClient client, {DateTime Function() now = DateTime.now}); }`:
    - Body: `{'store_id': storeId, 'entries': [{'local_id': entityLocalId, 'type': type.wire, 'payload': payload}]}`. `local_id` = `entityLocalId` untuk semua jenis; nilainya selalu UUID (Task 1).
    - Respons dibaca dari `data.results`.
    - `ping()` memanggil `GET /me` dan mengembalikan durasi.
  - `class SyncRoundResult { final int sent; final int ok; final int rejected; final bool networkFailed; final bool unauthorized; final Duration? latency; }`
  - `class SyncEngine { SyncEngine({required OutboxRepository outbox, required SyncRepository remote, required DateTime Function() now}); Future<SyncRoundResult> run({required int storeId}); }`:
    1. `resetInFlight`.
    2. Ulangi: `nextBatch` → kosong selesai; `markInFlight`; `push`.
    3. Hasil: `applyResults`. `ApiException` dengan `statusCode == 401` → `releaseForRetry`, `unauthorized = true`, berhenti. Status `null`, 5xx, atau 429 → `releaseForRetry`, `networkFailed = true`, berhenti.
    4. Latensi request terakhir dicatat.
    5. Setiap putaran dicatat lewat `AppLogger.info('SYNC', …)` (debug saja).
- [ ] **Step 1: Write failing tests:**
  - `push sends the contract body` — adapter HTTP palsu menangkap body: `store_id == 1`, `entries[0] == {'local_id': '…', 'type': 'order', 'payload': {...}}`.
  - `push parses ok rejected and retry results` — `serverId`, `orderNumber`, `code`, `message`, `duplicate`.
  - `ping measures GET /me`.
  - `engine drains a 45-entry backlog in FIFO batches of 20` — fake remote mencatat 3 panggilan dengan 20, 20, 5 entri berurutan (**Review Focus**).
  - `engine stops and releases the batch on network failure` — remote melempar `ApiException('…')` tanpa status → `networkFailed`, entri kembali `pending` dengan `attempts 1`.
  - `engine stops on 401 without dropping entries` — `ApiException(statusCode: 401)` → `unauthorized`, outbox tetap.
  - `engine applies per-entry results` — [ok, rejected, retry] → counts sesuai.
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** → PASS; gate → hijau.
- [ ] **Step 5: Commit** `feat: sync the outbox to POST /pos/sync`.

### Task 9: `SyncController`, pemicu, dan retensi

**Files:**
- Create: `lib/features/sync/application/sync_providers.dart`
- Modify: `lib/features/cashier/application/cart_providers.dart`, `cashier_session_providers.dart` (panggil `nudge()` setelah menulis)
- Test: `test/offline/sync_controller_test.dart`

**Interfaces:**
- Consumes: `SyncEngine`, `OutboxRepository`, `authControllerProvider` (store aktif), `clockProvider`.
- Produces:
  - `enum NetworkState { unknown, online, slow, offline }`
  - `class SyncStatus { final NetworkState network; final int pending; final int failed; final bool syncing; final DateTime? lastSyncedAt; final Duration? lastLatency; String get label; }`, dengan `label`:
    - `online` dan `pending == 0` → `'Online · tersinkron'`;
    - `online` dengan antrian → `'Online · {n} menunggu'`;
    - `slow` → `'Lambat · {n} menunggu'`;
    - `offline` → `'Offline · {n} menunggu'`;
    - `unknown` → `'{n} menunggu'` atau `'Tersinkron'`.
  - `final syncControllerProvider = NotifierProvider<SyncController, SyncStatus>(SyncController.new);` beserta method:
    - `Future<void> nudge()` — mulai putaran bila tidak sedang berjalan; satu putaran dalam satu waktu.
    - `Future<PingOutcome> syncNow({Duration timeout = const Duration(seconds: 10)})` — ping lalu putaran; `PingOutcome { bool reachable; Duration? latency; }`.
    - `Future<void> retry(int entryId)`, `Future<void> ignore(int entryId)`.
    - `Future<List<OutboxEntry>> attention()`.
    - `void onResumed()`.
  - Provider pendukung: `outboxRepositoryProvider`, `syncRepositoryProvider`, `syncEngineProvider`.
  - Status jaringan dari hasil putaran:
    - berhasil dengan latensi < 3 detik → `online`;
    - ≥ 3 detik → `slow`;
    - `networkFailed` → `offline`;
    - `unauthorized` → tidak mengubah status (alur 401 di `ApiClient` sudah mengarahkan ke login).
  - Timer: selama `pending > 0`, jadwalkan `nudge` berikutnya 30 detik setelah putaran sukses, atau sesuai jeda ulang terpendek di antrian setelah gagal (maksimal 5 menit). Timer dibatalkan di `ref.onDispose`.
  - Setelah putaran tanpa `networkFailed`: `outbox.purgeSynced(olderThan: now − 7 hari)`.
  - `CartController.checkout`, `CurrentCashierSessionController.openSession`, `closeSession`, dan `addCashMovement` memanggil `nudge()` setelah sukses.
- [ ] **Step 1: Write failing tests** (memakai `fakeAsync` dari `package:fake_async`, dependensi transitif `flutter_test`):
  - `concurrent triggers run a single round` — `nudge()`, `nudge()`, `syncNow()` bersamaan → fake engine `run` dipanggil sekali (**Review Focus**).
  - `status turns offline after a network failure and retries later` — engine `networkFailed` → `network == offline`, `label == 'Offline · 3 menunggu'`; setelah `fakeAsync.elapse(30s)` engine dipanggil lagi.
  - `slow responses show Lambat` — latensi 3500 ms → `slow`.
  - `syncNow reports an unreachable server` — ping melempar → `reachable == false`.
  - `successful round purges week-old synced sessions` — fake outbox menerima `purgeSynced(olderThan: now - 7d)`.
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement**; tambahkan override `syncControllerProvider` dengan `_FakeSyncController` (status tetap, mencatat `nudge`) di `_testApp` (`widget_test.dart`).
- [ ] **Step 4: Run** → PASS; gate → hijau.
- [ ] **Step 5: Commit** `feat: add sync controller with network status and retention`.

### Task 10: Auth offline dan penjaga logout/ganti toko

**Files:**
- Create: `lib/features/auth/data/auth_user_cache.dart`
- Modify: `lib/features/auth/domain/repositories/auth_repository.dart`, `lib/features/auth/data/repositories/api_auth_repository.dart`, `lib/features/auth/application/auth_providers.dart`, `lib/features/cashier/presentation/pages/cashier_demo_page.dart` (`_logout`), `lib/features/cashier/presentation/pages/cashier_demo/store_selector.dart` (`_switchStore`)
- Test: `test/offline/auth_offline_test.dart`, `test/widget_test.dart`

**Interfaces:**
- Produces:
  - `class AuthUserCache { AuthUserCache(KeyValueStore kv); Future<void> save(AuthUser user); Future<AuthUser?> read(); Future<void> clear(); }` (kunci `auth_user`, JSON).
  - `AuthRepository.cachedUser()` → `Future<AuthUser?>`.
  - `ApiAuthRepository` menyimpan cache setelah `login`, `getMe`, dan `updateCurrentStore` berhasil, dan menghapusnya saat `logout`.
  - `AuthController.build`:
    - `getMe` gagal dengan `ApiException.statusCode == 401` → hapus token (perilaku lama).
    - Gagal dengan status lain atau tanpa status → pakai `cachedUser()` bila ada; kalau tidak ada → `unauthenticated`.
  - `AuthController.switchStore` tidak berubah. `_switchStore` di presentation menolak lebih dulu:
    - bila `syncControllerProvider.pending > 0` → `'Masih ada {n} data belum terkirim. Sinkronkan dulu.'`;
    - bila panggilan gagal tanpa status → `'Ganti toko butuh koneksi internet.'`.
  - `_logout` menolak bila `pending > 0` dengan pesan yang sama (selain aturan sesi terbuka yang sudah ada).
- [ ] **Step 1: Write failing tests:**
  - `app starts offline with the cached user` — token ada, `getMe` melempar `ApiException('…')` tanpa status, cache berisi user → `isAuthenticated`, token tidak dihapus.
  - `401 at startup still clears the token`.
  - `cached user is saved after login and cleared after logout`.
  - Widget: `logout is refused while data is pending` — `_FakeSyncController` dengan `pending: 2` → SnackBar `'Masih ada 2 data belum terkirim. Sinkronkan dulu.'`; `authRepository.logout` tidak dipanggil.
  - Widget: `store switch is refused while data is pending`.
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** → PASS; gate → hijau.
- [ ] **Step 5: Commit** `feat: open the app offline and guard logout while syncing`.

### Task 11: Tampilan status sinkron, panel, dan tutup kasir

**Files:**
- Create: `lib/features/sync/presentation/sync_status_indicator.dart`, `lib/features/sync/presentation/sync_panel.dart`
- Modify: `lib/features/cashier/presentation/pages/cashier_demo/base_widgets.dart` (`_TopBar`), `settings_screen.dart`, `list_section_widgets.dart` (`_TransactionTile`, `_CashHistoryTile`), `cash_movement_detail.dart` (`_CashMovementTile`), `close_cashier_dialog.dart`, `lib/features/cashier/application/cashier_session_providers.dart` (`closeSession`)
- Test: `test/widget_test.dart`

**Interfaces:**
- Consumes: `syncControllerProvider`, `SyncStatus`, `OutboxEntry`.
- Produces:
  - `class SyncStatusIndicator extends ConsumerWidget`: ikon (`cloud_done_outlined` untuk `green` tersinkron, `cloud_upload_outlined` untuk `ink` menunggu, `cloud_off_outlined` untuk `muted` offline, plus `error_outline` `red` + "{n} perlu perhatian" bila `failed > 0`) dan `status.label` gaya `label`. Ketuk untuk `showSyncPanel(context)`.
  - `Future<void> showSyncPanel(BuildContext context)`: dialog dengan bingkai `_CashierModalFrame` (design system CashierModal). Isinya:
    - judul "Sinkronisasi";
    - "Terakhir tersinkron: {tanggal WIB}";
    - jumlah menunggu per jenis (Order, Uang masuk/keluar, Sesi kasir);
    - daftar "Perlu perhatian" berisi pesan server, dengan tombol "Coba Lagi" dan "Abaikan". "Abaikan" meminta konfirmasi "Data ini tidak akan dikirim ke server. Lanjutkan?";
    - tombol utama **Cek & Sinkronkan** yang menampilkan hasil "Server terjangkau · {ms} ms" atau "Server tidak terjangkau".
  - `_TopBar` menampilkan `SyncStatusIndicator` sebelum aksi teks.
  - Setting: kartu "Sinkronisasi" yang membuka panel.
  - Penanda di riwayat dan arus kas: `pending` → teks "Belum terkirim" (`muted`); `failed` → "Perlu perhatian" (`red`).
  - `CurrentCashierSessionController.closeSession` mengembalikan `Future<int>` berisi jumlah antrian setelah tutup:
    1. `await syncNow(timeout: 10s)`.
    2. Tutup lokal.
    3. Kembalikan `pending`.

    Dialog tutup kasir menampilkan SnackBar "{n} data belum terkirim. Data akan dikirim otomatis saat jaringan tersedia." bila `n > 0`, atau "Kasir berhasil ditutup." bila 0.
- [ ] **Step 1: Write failing widget tests:**
  - `top bar shows the sync status label` — fake status `offline`, `pending 12` → teks `'Offline · 12 menunggu'`.
  - `sync panel retries and ignores attention items` — fake attention 1 entri → ketuk "Coba Lagi" → `retry(id)` tercatat; "Abaikan" lalu konfirmasi → `ignore(id)`.
  - `Cek & Sinkronkan shows the latency` — fake `syncNow` → `reachable true, 420 ms` → teks `'Server terjangkau · 420 ms'`.
  - `pending order shows Belum terkirim in history`.
  - `closing cashier with pending data warns` — fake controller mengembalikan 3 → `'3 data belum terkirim. Data akan dikirim otomatis saat jaringan tersedia.'`.
- [ ] **Step 2: Run** `flutter test --plain-name 'sync'` → FAIL.
- [ ] **Step 3: Implement** with `AppColors` tokens only (hook memblokir warna lain).
- [ ] **Step 4: Run** → PASS; gate → hijau.
- [ ] **Step 5: Commit** `feat: show sync status, sync panel and pending markers`.

### Task 12: Persiapan pertama per toko (bootstrap)

**Files:**
- Create: `lib/features/cashier/application/offline_bootstrapper.dart`
- Modify: `lib/features/cashier/presentation/pages/cashier_demo_page.dart` (jalankan saat halaman dibuka, setelah ganti toko, dan saat `AppLifecycleState.resumed` memanggil `syncController.onResumed()`), `store_selector.dart`
- Test: `test/offline/bootstrap_test.dart`, `test/widget_test.dart`

**Interfaces:**
- Consumes: `MenuCacheRefresher`, `ApiCashierSessionRepository.getCurrentSession`, `ApiCartRepository.getCarts`, `LocalDatabase`, `KeyValueStore`.
- Produces:
  - `enum BootstrapStatus { ready, needsConnection }`
  - `class OfflineBootstrapper { OfflineBootstrapper({required LocalDatabase db, required MenuCacheRefresher menu, required ApiCashierSessionRepository remoteSessions, required ApiCartRepository remoteCarts, required DateTime Function() now}); Future<BootstrapStatus> ensureReady({required int storeId, required int employeeId}); }`:
    - Kunci `kv`: `bootstrap:{storeId}`.
    - Bila belum siap:
      1. Refresh menu.
      2. Sesi `open` dari server (bila ada dan belum ada sesi lokal `open`) disimpan lokal dengan `server_id`, `local_id` baru, `sync_state 'synced'`, dan tanpa outbox.
      3. Keranjang aktif server disalin ke keranjang lokal.
      4. Tulis kunci.
    - Bila gagal jaringan → `needsConnection` tanpa menulis kunci.
    - Bila sudah siap: refresh menu di belakang layar, dan kegagalannya diabaikan.
  - `offlineBootstrapperProvider`, `apiCashierSessionRepositoryProvider` (`ApiCashierSessionRepository`), `apiCartRepositoryProvider` (`ApiCartRepository`).
  - `CashierDemoPage`: bila `needsConnection`, tampilkan kartu "Siapkan mode offline" dengan teks "Butuh koneksi internet sekali untuk menyiapkan menu dan sesi kasir di tablet ini." dan tombol "Coba Lagi".
- [ ] **Step 1: Write failing tests:**
  - `first run imports the open server session without queueing it` — sesi lokal `open` dengan `server_id 7`, outbox kosong, kunci `bootstrap:1` tertulis.
  - `first run imports active server carts`.
  - `offline first run reports needsConnection and retries next time`.
  - `ready store only refreshes the menu`.
  - Widget: `needsConnection shows the setup card`.
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement**; override `offlineBootstrapperProvider` dengan fake `ready` di `_testApp`.
- [ ] **Step 4: Run** → PASS; gate → hijau.
- [ ] **Step 5: Commit** `feat: prepare each store for offline use on first run`.

### Task 13: Dokumen, aturan, dan build

**Files:**
- Modify: `AGENTS.md`, `CLAUDE.md` (bila perlu), `POS_FLUTTER_API_REFERENCE.md`, `.agents/policy/policy.mjs`, `.agents/policy/policy.test.mjs`
- Test: `node --test .agents/policy/`, gate penuh, `flutter build apk --debug`

**Interfaces:** tidak ada kode baru.

- [ ] **Step 1: `AGENTS.md`:**
  - §3 aturan 5 (checkout lokal + outbox), aturan 8 (401 tidak menghapus antrian), dan aturan baru logout/ganti toko selama ada antrian; keranjang per meja lokal.
  - §4 `core/database` dan fitur `sync`.
  - §5 dependensi `sqflite`, `path`, `sqflite_common_ffi` disetujui; tes boleh di `test/offline/`; hapus pengecualian `order_repository.dart`.
  - §8 perintah tes baru.
- [ ] **Step 2: `POS_FLUTTER_API_REFERENCE.md`:** bagian baru "Sinkronisasi Offline" yang merujuk ke kontrak backend §4 dan merangkum aturan per entri.
- [ ] **Step 3: Policy:** hapus `KNOWN_LAYER_EXCEPTIONS` dan tes `known domain exception stays allowed`; jalankan `node --test .agents/policy/` → PASS.
- [ ] **Step 4: Gate:** `dart format .`, `flutter analyze`, `flutter test`, `flutter build apk --debug` → semua hijau.
- [ ] **Step 5: Commit** `docs: document offline mode rules and remove the domain exception`.

---

## Setelah semua task

- Uji manual spec §11 di tablet sungguhan, setelah backend `POST /api/pos/sync` terpasang:
  1. Satu shift penuh dalam mode pesawat.
  2. Wifi dibatasi.
  3. Aplikasi dimatikan paksa saat sinkron.
- Perbarui design system (komponen `SyncStatusIndicator` dan `SyncPanel`) dan dokumen Panduan Konteks & Aturan.
