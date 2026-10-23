# Mode Offline Kasir Calon Mantoe — Desain

- **Tanggal:** 11 Oktober 2026
- **Status:** Draf, menunggu review
- **Cakupan:** aplikasi Flutter `calon_mantoe` dan backend Laravel "Calon Mantu"

## 1. Latar belakang

Klien melaporkan wifi di outlet sering lambat atau putus. Setiap transaksi tertahan menunggu jaringan, waktu layanan bertambah, dan antrian pelanggan memanjang.

Penyebab teknisnya ada di alur checkout sekarang:
- **Satu pembayaran butuh sampai tiga request berurutan:** `POST /pos/carts` (keranjang baru), `PUT /pos/carts/{id}/items`, lalu `POST /pos/carts/{id}/checkout`.
- **Timeout-nya panjang:** 10 detik untuk koneksi dan 20 detik untuk menunggu respons.
- **Percobaan ulang menambah waktu:** checkout dicoba ulang sampai 3 kali dengan jeda 2 detik.

Selama jaringan buruk, kasir menunggu di setiap transaksi.

## 2. Tujuan dan ukuran keberhasilan

**Tujuan:** kasir tetap bisa melayani dengan cepat, apa pun kondisi jaringannya.

| Ukuran | Target |
|---|---|
| Waktu dari tombol Bayar sampai struk siap dicetak | < 1 detik, online maupun offline |
| Order dobel di server | 0 |
| Data offline sampai ke server setelah jaringan kembali | ≤ 5 menit |
| Data hilang saat aplikasi ditutup paksa | 0 |

**Bukan tujuan (tetap online):** absensi, manajemen produk, manajemen stok, login pertama kali, dan ganti toko. Penggunaan lebih dari satu tablet per toko juga tidak didukung.

## 3. Keputusan yang sudah disepakati

| Topik | Keputusan |
|---|---|
| Backend | Bisa diubah oleh tim sendiri |
| Fitur yang wajib offline | Transaksi, bayar, dan cetak struk; uang masuk/keluar; buka dan tutup kasir; keranjang per meja |
| Jumlah perangkat | Satu tablet per toko |
| Stok kurang saat order offline masuk | Order tetap diterima, stok boleh minus dan ditandai di laporan |
| Nomor struk | Tablet membuat nomor sementara; server membuat nomor final dan menyimpan nomor sementara agar tetap bisa dicari |
| Harga | Harga, diskon, dan total saat transaksi di tablet yang dipakai server |
| Pendekatan | **A — simpan lokal dulu, kirim belakangan** |
| Kontrol jaringan | Status otomatis plus tombol **Cek & Sinkronkan**; tidak ada mode online/offline manual |
| Keranjang per meja | Disimpan lokal saja, tidak lagi di server |

## 4. Pendekatan

**Dipilih: A — simpan lokal dulu, kirim belakangan.**
- Semua data shift (keranjang, order, uang masuk/keluar, sesi kasir) ditulis ke database lokal lebih dulu, dan layar kasir selalu membaca dari lokal.
- Antrian (*outbox*) mengirim data ke server di belakang layar.
- Kasir tidak pernah menunggu jaringan, dan hanya ada satu jalur kode untuk kondisi online maupun offline.

**Ditolak:**
- **B — online dulu, simpan lokal kalau gagal.** Saat wifi lambat, kasir tetap menunggu sampai timeout di setiap transaksi. Ada dua jalur kode yang harus selalu konsisten, dan ada kasus abu-abu ketika request lambat ternyata sampai.
- **C — mesin sinkronisasi pihak ketiga** (PowerSync, Couchbase Lite). Butuh layanan dan biaya baru di samping Laravel, dan berlebihan untuk satu tablet per toko.
- **Mode online/offline manual.** Kebenaran data jadi bergantung pada kasir yang ingat pindah mode. Selain itu, "mode online" tidak membuat transaksi lebih cepat dalam pendekatan A.

## 5. Arsitektur

```
presentation ──> application ──> domain <── data ──> SQLite lokal ──┐
                      │                                             │ outbox
                      └── SyncController ──> sync/data ──> API Laravel <┘
```

Desain ini mengikuti Clean Architecture dan constraint project: tanpa code generation, dan setiap dependensi baru butuh persetujuan.

- **`lib/core/database/`**: berisi `LocalDatabase` (`sqflite`) untuk membuka database, menjalankan migrasi skema berversi, dan membungkus transaksi.
- **Fitur baru `lib/features/sync/`**:
  - `domain`: `OutboxEntry`, `SyncStatus`, `SyncRepository`.
  - `data`: penyimpanan outbox di SQLite, dan `ApiSyncRepository` yang memanggil `POST /pos/sync`.
  - `application`: `SyncEngine` (satu putaran sinkron) dan `SyncController` (status untuk UI, pemicu, dan antrian "perlu perhatian").
  - `presentation`: indikator status di `TopBar` dan panel Sinkronisasi.
- **Fitur `cashier` menjadi lokal dulu**:
  - Repository baru: `LocalSavedCartRepository` (keranjang per meja), `LocalOrderRepository`, dan `LocalCashierSessionRepository`.
  - Setiap penulisan data dan pencatatan ke outbox terjadi dalam **satu transaksi database**.
  - Interface yang sekarang berbentuk API keranjang server (`syncItems`, `checkout(cartId)`) diganti interface lokal.
- **Menu dan kategori**: dibaca dari cache lokal, dan diperbarui dari `GET /pos/menu` saat aplikasi dibuka, saat Cek & Sinkronkan, dan saat tarik-untuk-segarkan.
- **`Api*Repository` yang sudah ada** hanya dipakai oleh mesin sinkron dan untuk mengambil data awal. Layar kasir tidak memanggil jaringan secara langsung.
- **`CartController.checkout`** menjadi: validasi, simpan lokal, lalu kembalikan order. Loop retry dan idempotency key pindah ke mesin sinkron.
- **Perubahan entitas domain**: `PosOrder`, `CashierSession`, dan `CashMovement` mendapat `localId`, `syncState`, dan khusus order `clientOrderNumber`. Nilai `id` dan `orderNumber` dari server boleh kosong sampai tersinkron.
- **Uang**: entitas domain tetap memakai `double` seperti sekarang. Konversi ke INTEGER rupiah (dibulatkan) dan sebaliknya hanya terjadi di repository lokal.
- **Dependensi baru**: `sqflite`, `path`, dan `sqflite_common_ffi` (dev, untuk tes in-memory). Pembuat UUID v4 sudah ada di `CartController`.

### Status jaringan

`SyncController` menurunkan status dari hasil sinkron yang sebenarnya, tanpa paket pendeteksi koneksi:

| Status | Kondisi | Tampilan (token design system) |
|---|---|---|
| Online | Request terakhir berhasil, respons < 3 detik, antrian kosong | "Online · tersinkron", `green` + ikon |
| Menunggu | Online dan masih ada antrian | "Online · 3 menunggu", `ink` |
| Lambat | Request berhasil tetapi ≥ 3 detik, atau sesekali timeout | "Lambat · 3 menunggu", `ink` |
| Offline | Percobaan terakhir gagal karena jaringan | "Offline · 12 menunggu", `muted` + ikon |
| Perlu perhatian | Ada data yang ditolak server (ditampilkan di samping status lain) | "2 perlu perhatian", `red` + ikon |

Status selalu menyertakan kata, bukan warna saja, sesuai aturan kontras design system.

## 6. Data lokal (SQLite)

**Konvensi:**
- `local_id` berisi UUID v4 buatan tablet dan sekaligus menjadi kunci anti-dobel.
- `server_id` diisi setelah sinkron.
- `sync_state` bernilai `pending`, `synced`, `failed`, atau `ignored`.
- Waktu disimpan dalam ISO-8601 UTC dan ditampilkan dalam WIB.
- Uang disimpan sebagai INTEGER rupiah.

| Tabel | Kolom utama | Sinkron |
|---|---|---|
| `cashier_sessions` | `local_id` PK, `server_id`, `store_id`, `employee_id`, `opening_cash`, `opening_notes`, `opened_at`, `closing_cash`, `closing_notes`, `closed_at`, `status` (`open`/`closed`), `sync_state` | Ya |
| `orders` | `local_id` PK, `server_id`, `session_local_id`, `store_id`, `employee_id`, `client_order_number`, `order_number` (final, boleh kosong), `order_type`, `table_label`, `customer_name`, `payment_method`, `subtotal`, `discount`, `total`, `amount_paid` (tunai saja), `change_amount`, `ordered_at`, `sync_state` | Ya |
| `order_items` | `id` PK, `order_local_id`, `type` (`menu`/`custom`), `product_id` (kosong untuk manual), `name`, `unit_price`, `quantity`, `notes`, `modifiers_json`, `subtotal` | Ikut order |
| `cash_movements` | `local_id` PK, `server_id`, `session_local_id`, `type` (`cash_in`/`cash_out`), `amount`, `category`, `description`, `created_at`, `sync_state` | Ya |
| `carts` | `local_id` PK, `store_id`, `name`, `created_at`, `updated_at` | Tidak |
| `cart_items` | `id` PK, `cart_local_id`, `type`, `product_id`, `name`, `unit_price`, `quantity`, `notes`, `modifiers_json` | Tidak |
| `menu_products` | `product_id` PK, `store_id`, `name`, `category_id`, `price`, `is_active`, `modifiers_json`, `refreshed_at` | Ditarik dari server |
| `menu_categories` | `category_id` PK, `store_id`, `name`, `sort` | Ditarik dari server |
| `outbox` | `id` PK autoincrement (urutan kirim), `type` (`session_open`/`order`/`cash_movement`/`session_close`), `entity_local_id`, `session_local_id`, `payload_json`, `state` (`pending`/`in_flight`/`failed`), `attempts`, `last_error`, `next_attempt_at`, `created_at` | Penggerak sinkron |
| `counters` | `key` PK (mis. `order_seq:1:2026-10-11`), `value` | Tidak |
| `kv` | `key` PK, `value` (user terakhir login, waktu cache menu, penanda migrasi pertama) | Tidak |

**Nomor struk sementara:** `T{store_id}-{yyMMdd}-{urutan 4 digit}`, misalnya `T1-261011-0042`. Urutannya per toko per tanggal WIB. Nomor ini unik karena hanya ada satu tablet per toko.

**Retensi:**
- Baris `outbox` dihapus begitu server mengonfirmasi.
- Order, item, uang masuk/keluar, dan sesi dihapus otomatis bila sesinya sudah `closed`, semua datanya `synced`, dan umurnya lebih dari 7 hari.
- Data `pending` atau `failed` tidak pernah dihapus otomatis.
- Keranjang dihapus saat dibayar atau dihapus kasir.
- Cache menu diganti saat diperbarui.
- Riwayat yang lebih tua diambil dari server saat online.
- Perkiraan ukuran: sekitar 4 MB untuk 300 order sehari selama 7 hari.

Keranjang aktif yang belum disimpan tetap di memori seperti sekarang. Isinya hilang kalau aplikasi ditutup paksa; ini diterima.

## 7. Alur

### Masuk aplikasi
- Login pertama kali butuh jaringan. Setelah login, data user disimpan di `kv`.
- `AuthController.build`: kalau `/me` gagal karena jaringan, aplikasi memakai user tersimpan dan **tidak** menghapus token. Token dihapus pada 401, atau bila server menolak `/me` dengan 4xx lain (selain 408 dan 429).
- Ganti toko butuh jaringan, dan ditolak bila masih ada antrian.

### Buka kasir
1. Kasir mengisi modal awal. Sesi dibuat lokal (`open`), entri `session_open` masuk outbox, dan kasir langsung bisa bertransaksi.
2. Aturan "satu sesi terbuka per karyawan per toko" dijaga lokal.
3. Kalau server menolak dengan `session_conflict`, entri masuk daftar "perlu perhatian" dan data sesi itu menunggu.

### Transaksi
1. Menu dibaca dari cache lokal; keranjang aktif ada di memori, keranjang per meja di SQLite.
2. Tombol Bayar memeriksa:
   - sesi lokal sedang terbuka (kalau tidak, kasir dialihkan ke Rekap Kas seperti sekarang);
   - keranjang tidak kosong;
   - untuk tunai, uang dibayar ≥ total.
3. Dalam satu transaksi database, aplikasi:
   - menyimpan `orders` dan `order_items` dengan nama dan harga saat dijual;
   - mengambil nomor urut dari `counters`;
   - menghapus keranjang meja yang dibayar;
   - menambah entri `order` ke outbox.
4. Order dikembalikan ke layar struk dengan nomor sementara, dan sinkron dipicu.
5. Setelah tersinkron:
   - cetak ulang dan riwayat menampilkan nomor final dengan nomor sementara di bawahnya;
   - pencarian riwayat mencocokkan kedua nomor.

### Uang masuk/keluar
Disimpan lokal dan masuk outbox, lalu langsung terlihat di Rekap Kas dan Detail Kas.

### Rekap Kas dan Detail Kas
- Dihitung dari data lokal: uang diharapkan = modal awal + penjualan tunai + uang masuk − uang keluar. Penjualan non-tunai dihitung terpisah per metode.
- Data yang belum tersinkron diberi tanda "belum terkirim".
- Sesi di luar masa retensi diambil dari server saat online.

### Tutup kasir
1. Aplikasi mencoba sinkron sampai sekitar 10 detik.
2. Kalau antrian belum habis, kasir tetap bisa menutup setelah peringatan: "12 data belum terkirim. Data akan dikirim otomatis saat jaringan tersedia."
3. Rekap dihitung dan dicetak dari data lokal. Sesi menjadi `closed`, dan entri `session_close` beserta `client_summary` masuk outbox paling akhir.

### Logout
Logout ditolak selama sesi terbuka (aturan lama) **atau** masih ada antrian (aturan baru), dengan pesan: "Masih ada 12 data belum terkirim. Sinkronkan dulu."

Logout paksa karena 401 tetap terjadi, tetapi antrian tidak dihapus dan dikirim setelah login ulang.

## 8. Mesin sinkronisasi

**Pemicu:**
- setelah setiap penulisan yang menambah antrian;
- setiap 30 detik selama masih ada antrian, dengan jeda yang bertambah saat gagal (30 detik, 1 menit, 2 menit, lalu maksimal 5 menit);
- saat aplikasi kembali aktif;
- tombol Cek & Sinkronkan.

Hanya satu putaran sinkron yang berjalan dalam satu waktu.

**Satu putaran:**
1. Kembalikan entri `in_flight` yang tertinggal (aplikasi ditutup paksa) ke `pending`.
2. Ambil sampai 20 entri `pending` yang `next_attempt_at`-nya sudah lewat, urut berdasarkan `id`. Lewati entri yang sesinya masih menunggu `session_open`, dan entri `session_close` yang data sesinya belum habis.
3. Tandai entri itu `in_flight`, lalu kirim dalam satu request `POST /pos/sync` dengan timeout 30 detik:
   - `store_id` toko aktif berada di level atas;
   - setiap payload dikirim persis seperti yang disimpan saat transaksi;
   - `session_server_id` ditambahkan bila sesi sudah punya ID server.
4. Terapkan hasil per entri (tabel di bawah) dalam transaksi database.
5. Ulangi sampai antrian habis atau jaringan gagal.

| Hasil | Tindakan |
|---|---|
| `ok` (termasuk `duplicate: true`) | Hapus baris outbox; isi `server_id`, `order_number`, dan `sync_state = synced` |
| `retry` dari server | Kembali `pending` dengan jeda bertambah |
| `rejected` | Outbox `failed` dan entitas `failed` dengan `code` dan `message` dari server, lalu masuk "perlu perhatian" |
| Error jaringan, timeout, 5xx, atau 429 untuk seluruh request | Semua entri batch kembali `pending` dengan jeda, tanpa menambah `attempts` (offline tidak membuat entri macet); status menjadi Offline atau Lambat |
| 401 | Hentikan sinkron dan kembalikan entri ke `pending`. Alur 401 yang ada mengarahkan ke login; antrian tetap tersimpan |

**Aturan urutan:**
- Order atau uang masuk/keluar yang ditolak tidak menghambat entri lain.
- `session_open` yang ditolak menahan semua data sesi itu.
- `session_close` dikirim paling akhir untuk sesinya.

**Perlu perhatian:**
- **Coba lagi:** mengembalikan entri ke `pending`.
- **Abaikan:** butuh konfirmasi. Entitas ditandai `ignored` dan tetap disimpan sebagai jejak audit.

Catatan keuangan tidak pernah dihapus diam-diam.

**Cek & Sinkronkan:** memanggil `GET /me` sebagai ping, menampilkan hasilnya ("Server terjangkau · 420 ms" atau "Server tidak terjangkau"), lalu menjalankan satu putaran sinkron.

**Log:** tag `SYNC` lewat `AppLogger`, hanya di build debug, dengan token tersamarkan.

## 9. Kontrak backend

### `POST /api/pos/sync`
Endpoint ini wajib di bawah `auth:sanctum`. Kontrak lengkap dan langkah implementasinya ada di `2026-10-11-offline-mode-backend-guide.md`; kalau ada perbedaan, panduan itu yang berlaku.

Request (maksimal 20 entri, diproses berurutan):
- `store_id` di level atas wajib diisi, karena middleware akses toko membacanya dari sana.
- Order, uang masuk/keluar, dan tutup sesi membawa `session_server_id` bila tablet sudah mengetahuinya. Ini berlaku untuk sesi yang ditarik dari server atau yang sudah tersinkron.

```json
{ "store_id": 1, "entries": [
  { "local_id": "8f1c…", "type": "session_open",
    "payload": { "store_id": 1, "employee_id": 3, "opening_cash": 500000, "opening_notes": null, "opened_at": "2026-10-11T01:02:03Z" } },
  { "local_id": "a77e…", "type": "order",
    "payload": { "session_local_id": "8f1c…", "session_server_id": null, "store_id": 1, "employee_id": 3,
      "client_order_number": "T1-261011-0042", "ordered_at": "2026-10-11T01:10:00Z",
      "order_type": "takeaway", "table_label": null, "customer_name": null,
      "payment_method": "cash", "subtotal": 22000, "discount": 0, "total": 22000,
      "amount_paid": 50000, "change": 28000,
      "items": [ { "type": "menu", "product_id": 10, "name": "Jeruk Yakult", "unit_price": 11000,
                   "quantity": 2, "notes": "less ice", "modifiers": [] } ] } },
  { "local_id": "c3d0…", "type": "cash_movement",
    "payload": { "session_local_id": "8f1c…", "session_server_id": null, "type": "cash_out", "amount": 20000,
      "category": "Operasional", "description": "Beli kantong plastik", "created_at": "2026-10-11T02:00:00Z" } },
  { "local_id": "e9b2…", "type": "session_close",
    "payload": { "session_local_id": "8f1c…", "session_server_id": null, "closing_cash": 552000, "closing_notes": null,
      "closed_at": "2026-10-11T10:00:00Z",
      "client_summary": { "expected_cash": 552000, "cash_sales": 72000, "non_cash_sales": 0,
                          "cash_in": 0, "cash_out": 20000, "order_count": 3 } } }
]}
```

Keterangan field:
- Item manual memakai `"type": "custom"` tanpa `product_id`.
- Modifier ditulis sebagai `{ "modifier_id", "name", "price_delta", "quantity" }`.
- Untuk transfer atau QRIS, `amount_paid` dan `change` bernilai `null`.

Respons 200, berisi hasil per entri:

```json
{ "status": "sukses", "message": "ok", "data": { "results": [
  { "local_id": "8f1c…", "status": "ok", "server_id": 7, "duplicate": false },
  { "local_id": "a77e…", "status": "ok", "server_id": 31, "order_number": "ORD-20261011081000-1234", "duplicate": false },
  { "local_id": "c3d0…", "status": "rejected", "code": "session_closed", "message": "Sesi kasir sudah ditutup." },
  { "local_id": "e9b2…", "status": "retry", "code": "session_unknown", "message": "Sesi belum diterima server." }
]}}
```

`message` ditulis dalam bahasa Indonesia, karena ditampilkan di daftar "perlu perhatian".

### Aturan pemrosesan

| Aturan | Rincian |
|---|---|
| Anti-dobel | Tabel `pos_sync_entries` (`local_id` unik, `type`, `store_id`, hash payload, `result` json, `processed_at`). `local_id` yang sudah ada mengembalikan hasil tersimpan dengan `duplicate: true`. `local_id` yang dipakai untuk payload berbeda ditolak `local_id_reused`. Hanya hasil `ok` yang disimpan, sehingga entri yang ditolak bisa dicoba lagi setelah masalahnya diperbaiki |
| Transaksi | Setiap entri diproses dalam satu transaksi database. Entri ditolak tidak membatalkan entri lain. Error tak terduga membuat entri itu dan semua sesudahnya mendapat `retry` / `server_error` dalam respons 200 |
| Akses | User dari token wajib punya akses ke `store_id`, dan `employee_id` harus milik toko itu |
| Harga | Harga, diskon, dan total dari tablet disimpan apa adanya. Selisih dengan harga server saat ini ditandai `price_mismatch` |
| Stok | Tetap dikurangi dan boleh minus, tanpa cek ketersediaan. Produk yang minus muncul di laporan stok rendah yang sudah ada |
| Nomor order | Server membuat `ORD-…` seperti sekarang dan menyimpan `client_order_number`. Pencarian order (`GET /pos/orders`) juga mencocokkan `client_order_number` |
| Status order | Sama seperti checkout sekarang: `paid` dan `preparing` |
| Waktu | `ordered_at` dari tablet disimpan di kolom `orders.order_date` yang sudah ada (zona Asia/Jakarta); `created_at` tetap waktu diterima server |
| Buka sesi | Ditolak `session_conflict` kalau karyawan itu masih punya sesi lain yang terbuka di toko yang sama |
| Sesi belum dikenal | Data yang merujuk `session_local_id` yang belum ada mendapat `status: "retry"` dan `code: "session_unknown"` |
| Tutup sesi | Server menghitung ulang rekap. Kalau berbeda dari `client_summary`, sesi tetap ditutup dengan tanda `summary_mismatch` |

### Perubahan tabel
- Baru: `pos_sync_entries`.
- `cashier_sessions`: tambah `client_id` (uuid, unik), `client_summary` (json), dan `summary_mismatch` (bool).
- `orders`: tambah `client_id` (uuid, unik), `client_order_number` (terindeks), dan `price_mismatch` (bool).
- `order_details`: sudah menyimpan `item_name` dan `unit_price`, termasuk untuk item manual; tidak berubah.
- `cashier_cash_movements`: tambah `client_id` (uuid, unik).
- Pembayaran (dibayar dan kembalian) disimpan di tabel `payments` seperti sekarang.
- `GET /pos/orders` mendapat parameter `search` yang mencocokkan `order_number` dan `client_order_number`.

### Kompatibilitas
- `/pos/carts/*`, `/pos/cashier-orders`, dan endpoint buka/tutup sesi yang lama tetap ada selama masa peralihan.
- `GET /pos/menu`, `GET /pos/cashier-sessions/current`, `GET /pos/carts`, dan `GET /me` dipakai apa adanya.

## 10. Tampilan

Semua tampilan baru mengikuti design system Calon Mantoe POS: token warna `AppColors`, Roboto, `TopBar`, dan `CashierModal`. Semua teks berbahasa Indonesia.

- **Indikator status di `TopBar`:** ikon kecil dan teks status (§5). Ketuk untuk membuka panel Sinkronisasi.
- **Panel Sinkronisasi**, bisa dibuka dari indikator atau dari Setting. Isinya:
  - waktu sinkron terakhir;
  - jumlah menunggu per jenis (order, uang masuk/keluar, sesi);
  - daftar "Perlu perhatian" dengan aksi **Coba Lagi** dan **Abaikan**;
  - tombol **Cek & Sinkronkan**.
- **Struk:** sebelum tersinkron, mencetak nomor sementara. Setelah tersinkron, cetak ulang menampilkan nomor final dan nomor sementara di bawahnya.
- **Riwayat dan Rekap Kas:** penanda "belum terkirim" pada data `pending`, dan "perlu perhatian" pada data `failed`.
- **Pesan baru:**
  - "Masih ada {n} data belum terkirim. Sinkronkan dulu." — saat logout atau ganti toko ditolak;
  - "{n} data belum terkirim. Data akan dikirim otomatis saat jaringan tersedia." — saat tutup kasir dengan antrian;
  - "Ganti toko butuh koneksi internet." — saat ganti toko ditolak karena offline.
- **Design system:** komponen `SyncStatusIndicator` dan `SyncPanel` ditambahkan setelah implementasi.

## 11. Pengujian

**Flutter.** Tes ditulis lebih dulu (TDD), tanpa jaringan, memakai fake dan SQLite in-memory (`sqflite_common_ffi`).

| Area | Yang dibuktikan |
|---|---|
| `LocalDatabase` | Migrasi skema berjalan; order, item, dan outbox tersimpan bersama atau tidak sama sekali |
| Checkout lokal | Tidak ada panggilan jaringan; nomor sementara berurutan per toko per hari; keranjang meja terhapus; struk bernomor sementara |
| `SyncEngine` | Hasil `ok`/`duplicate`, `retry`, `rejected`, error jaringan, dan 401 sesuai tabel §8; urutan `session_open`/`session_close`; `in_flight` dipulihkan; batch maksimal 20 |
| `ApiSyncRepository` | Bentuk request dan pembacaan respons sesuai §9, lewat adapter HTTP palsu |
| Auth dan sesi | Aplikasi bisa dibuka offline dengan user tersimpan; 401 menghapus token tanpa menghapus outbox; logout dan ganti toko ditolak selama ada antrian; tutup kasir offline menampilkan peringatan |
| Tampilan | Teks indikator, tombol Cek & Sinkronkan, aksi "perlu perhatian" |

**Laravel (feature test):**
- `local_id` yang dikirim dua kali tetap menghasilkan satu order;
- satu entri ditolak tidak membatalkan entri lain;
- stok boleh minus dan ditandai;
- harga dari tablet tersimpan, lengkap dengan `price_mismatch`;
- `session_conflict`, `session_unknown`, dan `summary_mismatch` bekerja;
- akses toko diperiksa;
- pencarian order cocok dengan `client_order_number`.

**Uji manual di tablet:**
1. Satu shift penuh dalam mode pesawat, lalu jaringan dinyalakan dan data dicocokkan dengan server.
2. Wifi dibatasi lewat router: Bayar sampai struk harus di bawah 1 detik.
3. Aplikasi dimatikan paksa saat sinkron: tidak ada order dobel.
4. Respons hilang, disimulasikan lewat proxy: tidak ada order dobel.

## 12. Peluncuran dan migrasi

1. **Backend:** migrasi tabel dan `POST /pos/sync`; endpoint lama tetap jalan.
2. **Aplikasi v1.1.0 di satu toko pilot.** Karena satu tablet per toko, pilot cukup dengan memasang APK baru di toko itu, tanpa feature flag.
3. **Saat pertama kali dibuka**, sekali saja, dengan penanda di `kv`. Aplikasi:
   - mengisi cache menu dan kategori;
   - menarik sesi yang masih terbuka dari server sebagai sesi lokal berstatus `synced`;
   - mengimpor keranjang meja yang masih ada di server (`GET /pos/carts?status=active`) ke keranjang lokal.

   Langkah ini butuh jaringan. Kalau offline, aplikasi meminta koneksi sekali sebelum mulai.
4. **Pilot stabil selama satu minggu** (ukuran §2 terpenuhi), lalu rilis ke semua toko.
5. **Admin memantau** laporan `price_mismatch`, `summary_mismatch`, dan stok minus.

## 13. Perubahan dokumen dan constraint

- **`AGENTS.md` §3:**
  - aturan 5 (checkout disimpan lokal, sinkron lewat outbox);
  - aturan 8 (401 tidak menghapus antrian);
  - aturan logout dan ganti toko selama ada antrian;
  - keranjang per meja kini lokal.
- **`AGENTS.md` §4:** penjelasan arsitektur untuk `core/database` dan fitur `sync`.
- **`AGENTS.md` §5:** dependensi `sqflite`, `path`, dan `sqflite_common_ffi` disetujui.
- **`POS_FLUTTER_API_REFERENCE.md`:** bagian baru untuk `POST /pos/sync`.
- **Dokumen Panduan Konteks & Aturan dan design system:** diperbarui setelah implementasi.

## 14. Risiko

| Risiko | Dampak | Mitigasi |
|---|---|---|
| Tablet hilang atau rusak sebelum sinkron | Data yang belum terkirim hilang | Sinkron sering; indikator menunjukkan jumlah yang menunggu; logout ditolak selama ada antrian |
| Jam tablet salah | `ordered_at` keliru | Server tetap menyimpan `created_at` (waktu terima) sebagai pembanding |
| Harga di cache sudah usang | Pendapatan berbeda dari harga terbaru | Harga tablet tetap dipakai (keputusan §3); `price_mismatch` dilaporkan; cache diperbarui saat online |
| Keranjang meja hilang karena tablet rusak | Pesanan belum bayar harus diinput ulang | Diterima, karena satu tablet per toko |
| Antrian menumpuk lama saat offline berhari-hari | Laporan server tertinggal | Indikator selalu terlihat; tutup kasir mencoba sinkron |

## 15. Perlu persetujuan sebelum implementasi

1. **Tambah dependensi** `sqflite`, `path`, dan `sqflite_common_ffi` (dev).
2. **Pecah file tes.** Constraint project mewajibkan semua tes di `test/widget_test.dart` (lebih dari 2.800 baris). Usulan: tes fitur sync di `test/sync_test.dart`, dan aturan di `AGENTS.md` disesuaikan.
3. **Angka yang dipilih:**
   - batas Lambat 3 detik;
   - jeda sinkron 30 detik sampai 5 menit;
   - batch 20 entri;
   - percobaan sinkron sebelum tutup kasir sekitar 10 detik;
   - retensi 7 hari.

## 16. Pembagian implementasi

Fitur ini menyentuh dua repository dan dibagi menjadi dua rencana:
1. **Backend Laravel**, dikerjakan dan dirilis lebih dulu: §9 dan tes Laravel di §11.
2. **Aplikasi Flutter**:
   - fondasi: `LocalDatabase` dan cache menu;
   - transaksi dan sesi lokal;
   - mesin sinkron;
   - tampilan status dan panel;
   - migrasi pertama;
   - pembaruan dokumen.
