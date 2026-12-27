# POS Flutter API Reference

Dokumen ini dibuat untuk aplikasi Flutter POS kasir internal Calon Mantu.

Scope dokumen:

- Aplikasi kasir internal.
- Pembayaran hanya `cash`.
- Tidak memakai QR table order.
- Tidak memakai QRIS.
- Tidak memakai webhook payment gateway.

## 1. Overview

Base URL development:

```text
http://127.0.0.1:8000/api
```

Base URL production menyesuaikan deployment backend:

```text
https://api-domain-anda.com/api
```

Header JSON umum:

```http
Accept: application/json
Content-Type: application/json
```

Header untuk endpoint yang butuh login:

```http
Authorization: Bearer <token>
Accept: application/json
Content-Type: application/json
```

Format response sukses umum:

```json
{
  "status": "sukses",
  "message": "ok",
  "data": {}
}
```

Format response gagal umum:

```json
{
  "status": "gagal",
  "message": "pesan error",
  "data": null
}
```

Format error validasi Laravel biasanya:

```json
{
  "message": "The given data was invalid.",
  "errors": {
    "field_name": [
      "Pesan validasi"
    ]
  }
}
```

Status code penting untuk Flutter:

| Status Code | Arti | Handling Flutter |
|---:|---|---|
| `200` | Sukses | Parse `data` |
| `201` | Berhasil create | Parse `data` dan tampilkan sukses |
| `401` | Token tidak valid/login gagal | Logout lokal dan arahkan ke login |
| `403` | Tidak punya akses | Tampilkan pesan akses ditolak |
| `404` | Data tidak ditemukan | Tampilkan empty/error state |
| `422` | Validasi gagal/business rule gagal | Tampilkan pesan dari `message` atau `errors` |
| `500` | Server error | Tampilkan pesan umum dan log error |

## 2. Konsep Data POS

Field penting untuk Flutter:

| Field | Keterangan |
|---|---|
| `token` | Token Sanctum dari login, disimpan di secure storage |
| `user.employee_id` | ID employee yang dipakai saat create cashier order |
| `user.current_store_id` | Toko aktif user |
| `store_id` | ID toko yang sedang dipakai kasir |
| `cashier_session.id` | ID sesi kasir aktif |
| `product.id` | ID produk untuk cart item |
| `order.id` | ID order untuk detail/update status |

Aturan bisnis penting:

- Kasir wajib login sebelum memakai POS.
- User harus punya `employee_id`.
- Kasir harus memilih toko atau memakai `current_store_id`.
- Kasir wajib membuka sesi kasir sebelum checkout cash.
- Satu employee hanya boleh punya satu sesi `open` per toko.
- Checkout cash akan langsung membuat order `paid` dan `preparing`.
- Stok dikurangi saat cash order berhasil dibuat.
- `amount_paid` harus lebih besar atau sama dengan `total_amount`.
- Order yang sudah `completed` tidak bisa diubah statusnya lagi.

## 3. Recommended Flutter App Flow

Flow utama aplikasi kasir:

```text
Splash
-> cek token di secure storage
-> jika token ada, GET /api/me
-> jika token valid, masuk ke Store/Cashier Session flow
-> jika token tidak valid, masuk Login

Login
-> POST /api/auth/login
-> simpan token
-> simpan user dan employee_id
-> GET /api/me/stores
-> pilih store
-> POST /api/me/current-store

Cashier Session
-> GET /api/pos/cashier-sessions/current?store_id={store_id}
-> jika data null, tampilkan Open Cashier Screen
-> POST /api/pos/cashier-sessions/open
-> masuk POS Menu Screen

POS Menu
-> GET /api/pos/menu?store_id={store_id}&per_page=100
-> user tambah produk ke cart lokal Flutter
-> hitung subtotal lokal untuk preview
-> checkout cash

Checkout Cash
-> POST /api/pos/cashier-orders dengan payment_method cash
-> backend validasi stok dan total final
-> tampilkan Payment Success/Receipt Screen
-> clear cart lokal

Orders
-> GET /api/pos/orders?store_id={store_id}
-> GET /api/pos/orders/{order}
-> PATCH /api/pos/orders/{order}/status jika perlu

Close Cashier
-> GET /api/pos/cashier-sessions/{id}/summary
-> input closing_cash
-> POST /api/pos/cashier-sessions/{id}/close
-> logout atau kembali ke session closed summary
```

## 4. Suggested Flutter Screens

| Screen | Endpoint Utama |
|---|---|
| Splash Screen | `GET /api/me` |
| Login Screen | `POST /api/auth/login` |
| Store Selector Screen | `GET /api/me/stores`, `POST /api/me/current-store` |
| Open Cashier Screen | `POST /api/pos/cashier-sessions/open` |
| POS Menu Screen | `GET /api/pos/menu` |
| Cart Screen | Local state |
| Checkout Cash Screen | `POST /api/pos/cashier-orders` |
| Receipt Screen | Response create order |
| Orders Screen | `GET /api/pos/orders` |
| Order Detail Screen | `GET /api/pos/orders/{order}` |
| Cash Movement Screen | `POST /api/pos/cashier-sessions/{id}/cash-movements` |
| Cashier Summary Screen | `GET /api/pos/cashier-sessions/{id}/summary` |
| Close Cashier Screen | `POST /api/pos/cashier-sessions/{id}/close` |

## 5. Suggested Flutter State

State minimal yang disarankan:

| State | Isi |
|---|---|
| `AuthState` | token, user, isAuthenticated |
| `StoreState` | stores, currentStore |
| `CashierSessionState` | currentSession, summary |
| `MenuState` | products, isLoading, search, categoryId |
| `CartState` | cartItems, subtotal, discount, amountPaid |
| `CheckoutState` | isSubmitting, createdOrder, errorMessage |
| `OrderState` | orders, selectedOrder, filters |

Model wrapper response yang disarankan:

```dart
class ApiResponse<T> {
  final String status;
  final String message;
  final T? data;

  ApiResponse({
    required this.status,
    required this.message,
    required this.data,
  });
}
```

Model pagination yang disarankan:

```dart
class PaginatedResponse<T> {
  final int currentPage;
  final List<T> data;
  final int total;
  final int perPage;
  final int lastPage;
}
```

## 6. Auth Endpoints

### 6.1 Login

```http
POST /api/auth/login
```

Auth required: tidak.

Request body:

| Field | Type | Required | Keterangan |
|---|---|---:|---|
| `username` | string | Ya | Username user |
| `password` | string | Ya | Password user |

Contoh request:

```json
{
  "username": "operator",
  "password": "password"
}
```

Contoh response `200`:

```json
{
  "status": "sukses",
  "message": "logged in",
  "data": {
    "user": {
      "id": 3,
      "employee_id": 3,
      "current_store_id": 1,
      "name": "Budi Operator",
      "username": "operator",
      "email": "operator@example.com",
      "employee": {
        "id": 3,
        "store_id": 1,
        "full_name": "Budi Operator",
        "email": "operator@example.com",
        "status": "active"
      },
      "current_store": {
        "id": 1,
        "store_name": "Calon Mantu Main Store",
        "code": "MAIN",
        "is_active": true
      }
    },
    "token": "1|plain-text-token"
  }
}
```

Contoh response `401`:

```json
{
  "status": "gagal",
  "message": "invalid credentials",
  "data": null
}
```

Catatan Flutter:

- Simpan `data.token` memakai secure storage.
- Simpan `data.user.employee_id` untuk create order.
- Jangan simpan password.

### 6.2 Get Current User

```http
GET /api/me
```

Auth required: ya.

Request body: tidak ada.

Response `200`:

```json
{
  "status": "sukses",
  "message": "ok",
  "data": {
    "id": 3,
    "employee_id": 3,
    "current_store_id": 1,
    "name": "Budi Operator",
    "username": "operator",
    "email": "operator@example.com",
    "employee": {
      "id": 3,
      "store_id": 1,
      "full_name": "Budi Operator"
    },
    "current_store": {
      "id": 1,
      "store_name": "Calon Mantu Main Store",
      "code": "MAIN"
    }
  }
}
```

Catatan Flutter:

- Panggil endpoint ini saat app start jika token tersedia.
- Jika response `401`, hapus token lokal dan arahkan ke login.

### 6.3 Get Accessible Stores

```http
GET /api/me/stores
```

Auth required: ya.

Request body: tidak ada.

Response `200`:

```json
{
  "status": "sukses",
  "message": "ok",
  "data": [
    {
      "id": 1,
      "store_name": "Calon Mantu Main Store",
      "code": "MAIN",
      "address": "Jl. Contoh No. 1",
      "phone": "08123456789",
      "is_active": true
    }
  ]
}
```

Catatan Flutter:

- Jika hanya ada satu store, Flutter bisa auto-select.
- Jika lebih dari satu store, tampilkan Store Selector Screen.

### 6.4 Update Current Store

```http
POST /api/me/current-store
```

Auth required: ya.

Request body:

| Field | Type | Required | Keterangan |
|---|---|---:|---|
| `store_id` | integer | Ya | ID toko yang dipilih |

Contoh request:

```json
{
  "store_id": 1
}
```

Response `200`:

```json
{
  "status": "sukses",
  "message": "updated",
  "data": {
    "id": 3,
    "employee_id": 3,
    "current_store_id": 1,
    "name": "Budi Operator",
    "current_store": {
      "id": 1,
      "store_name": "Calon Mantu Main Store",
      "code": "MAIN"
    }
  }
}
```

Response `403`:

```json
{
  "status": "gagal",
  "message": "tidak memiliki akses ke toko ini",
  "data": null
}
```

### 6.5 Logout

```http
POST /api/auth/logout
```

Auth required: ya.

Request body: tidak ada.

Response `200`:

```json
{
  "status": "sukses",
  "message": "logged out",
  "data": null
}
```

Catatan Flutter:

- Setelah sukses, hapus token dari secure storage.
- Hapus cache user/store/session lokal.

## 7. Menu POS

### 7.1 Get POS Menu

```http
GET /api/pos/menu
```

Auth required: tidak dipaksa oleh route saat ini, tetapi Flutter POS sebaiknya tetap mengirim token.

Query parameter:

| Parameter | Type | Required | Keterangan |
|---|---|---:|---|
| `store_id` | integer | Disarankan | Filter produk berdasarkan toko |
| `category_id` | integer | Tidak | Filter produk berdasarkan kategori |
| `search` | string | Tidak | Cari `product_name`, `sku`, atau `description` |
| `per_page` | integer | Tidak | Default `15`, min `1`, max `100` |

Contoh request:

```http
GET /api/pos/menu?store_id=1&per_page=100&search=kopi
```

Response `200`:

```json
{
  "status": "sukses",
  "message": "ok",
  "data": {
    "current_page": 1,
    "data": [
      {
        "id": 10,
        "store_id": 1,
        "product_name": "Kopi Susu",
        "sku": "MENU-KOPI-SUSU",
        "category_id": 2,
        "description": "Kopi susu gula aren",
        "unit_of_measure": "cup",
        "minimum_stock": "5.00",
        "current_stock": "100.00",
        "cost_price": "8000.00",
        "selling_price": "18000.00",
        "is_active": 1
      }
    ],
    "first_page_url": "http://127.0.0.1:8000/api/pos/menu?page=1",
    "from": 1,
    "last_page": 1,
    "last_page_url": "http://127.0.0.1:8000/api/pos/menu?page=1",
    "links": [],
    "next_page_url": null,
    "path": "http://127.0.0.1:8000/api/pos/menu",
    "per_page": 100,
    "prev_page_url": null,
    "to": 1,
    "total": 1
  }
}
```

Catatan Flutter:

- Gunakan `data.data` sebagai list product.
- Gunakan `selling_price` sebagai harga item di UI.
- Cart total di Flutter hanya preview, total final tetap dari backend.
- Jika produk memakai recipe, backend akan validasi stok ingredient saat checkout.

### 7.2 Get POS Menu Version

```http
GET /api/pos/menu/version?store_id={store_id}
```

Auth required: ya (Sanctum). Akses toko diperiksa seperti `GET /api/pos/menu`.

Response `200`:

```json
{
  "status": "sukses",
  "message": "ok",
  "data": {
    "store_id": 1,
    "version": "5f1c0d6c3c2b1f0e7a9d8b4c2e6f1a3b5d7c9e0f",
    "changed_at": "2026-12-27T02:15:00.000000Z"
  }
}
```

`version` berubah setiap kali produk menu, kategori, modifier, atau pemasangan modifier ke kategori di toko itu berubah. Perubahan stok tidak mengubahnya. Isinya hanya dibandingkan sama atau beda. Kontrak lengkap dan cara backend menghitungnya ada di `POS_MENU_VERSION_API.md` (project backend).

Catatan Flutter:

- Selama kasir login dan aplikasi terbuka, tablet menanyakan endpoint ini tiap 15 detik dan saat aplikasi kembali dibuka (`MenuAutoRefreshController`). Di latar belakang tablet berhenti bertanya.
- Kalau `version` berbeda dari yang tersimpan bersama cache menu, tablet mengunduh `GET /api/pos/menu` (semua halaman) dan `GET /api/categories`, mengganti cache, lalu menyimpan versi baru.
- `404` (server belum punya endpoint ini) atau jawaban tanpa `version`: tablet mengunduh menu penuh paling sering tiap 5 menit.
- Offline atau error lain: tablet diam dan memakai menu yang ada.

## 8. Cashier Session

> Catatan mode offline: aplikasi tidak lagi memanggil endpoint ini untuk transaksi, sesi kasir, dan uang masuk/keluar. Semuanya disimpan di perangkat lalu dikirim lewat `POST /api/pos/sync` (lihat bagian 16). Deskripsi di bawah tetap berlaku untuk backend.


### 8.1 Open Cashier Session

```http
POST /api/pos/cashier-sessions/open
```

Auth required: tidak dipaksa oleh route saat ini, tetapi wajib untuk mendapat `employee_id` dari token user.

Request body:

| Field | Type | Required | Keterangan |
|---|---|---:|---|
| `store_id` | integer | Ya | ID toko |
| `opening_cash` | number | Ya | Modal awal kasir |
| `opening_notes` | string | Tidak | Catatan buka kasir |

Contoh request:

```json
{
  "store_id": 1,
  "opening_cash": 500000,
  "opening_notes": "Modal awal shift pagi"
}
```

Response `201`:

```json
{
  "status": "sukses",
  "message": "opened",
  "data": {
    "id": 7,
    "store_id": 1,
    "employee_id": 3,
    "opened_by": 3,
    "closed_by": null,
    "opening_cash": 500000,
    "closing_cash": null,
    "expected_cash": null,
    "cash_difference": null,
    "status": "open",
    "opened_at": "2026-07-29T09:00:00.000000Z",
    "closed_at": null,
    "opening_notes": "Modal awal shift pagi",
    "closing_notes": null,
    "store": {
      "id": 1,
      "store_name": "Calon Mantu Main Store"
    },
    "employee": {
      "id": 3,
      "full_name": "Budi Operator"
    }
  }
}
```

Response `422` jika user belum terhubung ke employee:

```json
{
  "status": "gagal",
  "message": "user belum terhubung ke employee",
  "data": null
}
```

Response `422` jika masih ada sesi open:

```json
{
  "status": "gagal",
  "message": "sesi kasir masih terbuka untuk operator dan toko ini",
  "data": null
}
```

### 8.2 Get Current Cashier Session

```http
GET /api/pos/cashier-sessions/current
```

Auth required: ya secara praktik, karena session dicari dari `employee_id` user login.

Query parameter:

| Parameter | Type | Required | Keterangan |
|---|---|---:|---|
| `store_id` | integer | Disarankan | Filter sesi berdasarkan toko aktif |

Contoh request:

```http
GET /api/pos/cashier-sessions/current?store_id=1
```

Response `200` jika ada sesi open:

```json
{
  "status": "sukses",
  "message": "ok",
  "data": {
    "id": 7,
    "store_id": 1,
    "employee_id": 3,
    "opening_cash": 500000,
    "status": "open",
    "opened_at": "2026-07-29T09:00:00.000000Z",
    "store": {
      "id": 1,
      "store_name": "Calon Mantu Main Store"
    },
    "employee": {
      "id": 3,
      "full_name": "Budi Operator"
    }
  }
}
```

Response `200` jika tidak ada sesi open:

```json
{
  "status": "sukses",
  "message": "ok",
  "data": null
}
```

Catatan Flutter:

- Jika `data == null`, arahkan ke Open Cashier Screen.
- Jika `data.status == "open"`, masuk ke POS Menu Screen.

### 8.3 List Cashier Sessions

```http
GET /api/pos/cashier-sessions
```

Query parameter:

| Parameter | Type | Required | Keterangan |
|---|---|---:|---|
| `store_id` | integer | Tidak | Filter toko |
| `employee_id` | integer | Tidak | Filter employee |
| `status` | string | Tidak | `open` atau `closed` |
| `from_date` | date | Tidak | Filter tanggal buka mulai |
| `to_date` | date | Tidak | Filter tanggal buka akhir |
| `per_page` | integer | Tidak | Default `15` |

Contoh request:

```http
GET /api/pos/cashier-sessions?store_id=1&status=open&per_page=15
```

Response `200`:

```json
{
  "status": "sukses",
  "message": "ok",
  "data": {
    "current_page": 1,
    "data": [
      {
        "id": 7,
        "store_id": 1,
        "employee_id": 3,
        "opening_cash": 500000,
        "status": "open",
        "opened_at": "2026-07-29T09:00:00.000000Z",
        "store": {
          "id": 1,
          "store_name": "Calon Mantu Main Store"
        },
        "employee": {
          "id": 3,
          "full_name": "Budi Operator"
        }
      }
    ],
    "per_page": 15,
    "total": 1
  }
}
```

### 8.4 Get Cashier Session Detail

```http
GET /api/pos/cashier-sessions/{cashierSession}
```

Path parameter:

| Parameter | Type | Required | Keterangan |
|---|---|---:|---|
| `cashierSession` | integer | Ya | ID cashier session |

Response `200`:

```json
{
  "status": "sukses",
  "message": "ok",
  "data": {
    "id": 7,
    "store_id": 1,
    "employee_id": 3,
    "opening_cash": 500000,
    "closing_cash": null,
    "expected_cash": null,
    "cash_difference": null,
    "status": "open",
    "opened_at": "2026-07-29T09:00:00.000000Z",
    "closed_at": null,
    "orders": [],
    "cash_movements": []
  }
}
```

### 8.5 Add Cash Movement

```http
POST /api/pos/cashier-sessions/{cashierSession}/cash-movements
```

Path parameter:

| Parameter | Type | Required | Keterangan |
|---|---|---:|---|
| `cashierSession` | integer | Ya | ID cashier session |

Request body:

| Field | Type | Required | Keterangan |
|---|---|---:|---|
| `type` | string | Ya | `cash_in` atau `cash_out` |
| `amount` | number | Ya | Nominal, harus lebih dari 0 |
| `category` | string | Tidak | Kategori, contoh `modal_tambahan`, `operasional` |
| `description` | string | Tidak | Catatan movement |

Contoh cash in:

```json
{
  "type": "cash_in",
  "amount": 100000,
  "category": "modal_tambahan",
  "description": "Tambahan uang kecil"
}
```

Contoh cash out:

```json
{
  "type": "cash_out",
  "amount": 50000,
  "category": "operasional",
  "description": "Beli plastik"
}
```

Response `201`:

```json
{
  "status": "sukses",
  "message": "created",
  "data": {
    "id": 12,
    "cashier_session_id": 7,
    "store_id": 1,
    "employee_id": 3,
    "type": "cash_in",
    "amount": 100000,
    "category": "modal_tambahan",
    "description": "Tambahan uang kecil",
    "created_at": "2026-07-29T10:00:00.000000Z",
    "updated_at": "2026-07-29T10:00:00.000000Z"
  }
}
```

Response `422` jika session sudah ditutup:

```json
{
  "status": "gagal",
  "message": "sesi kasir sudah ditutup",
  "data": null
}
```

### 8.6 Get Cash Movements

```http
GET /api/pos/cashier-sessions/{cashierSession}/cash-movements
```

Query parameter:

| Parameter | Type | Required | Keterangan |
|---|---|---:|---|
| `per_page` | integer | Tidak | Default `15` |

Response `200`:

```json
{
  "status": "sukses",
  "message": "ok",
  "data": {
    "current_page": 1,
    "data": [
      {
        "id": 12,
        "cashier_session_id": 7,
        "store_id": 1,
        "employee_id": 3,
        "type": "cash_in",
        "amount": "100000.00",
        "category": "modal_tambahan",
        "description": "Tambahan uang kecil"
      }
    ],
    "per_page": 15,
    "total": 1
  }
}
```

### 8.7 Get Cashier Session Orders

```http
GET /api/pos/cashier-sessions/{cashierSession}/orders
```

Query parameter:

| Parameter | Type | Required | Keterangan |
|---|---|---:|---|
| `per_page` | integer | Tidak | Default `15` |

Response `200`:

```json
{
  "status": "sukses",
  "message": "ok",
  "data": {
    "current_page": 1,
    "data": [
      {
        "id": 101,
        "store_id": 1,
        "cashier_session_id": 7,
        "order_number": "ORD-20260729101500-1234",
        "order_type": "takeaway",
        "customer_name": "Andi",
        "employee_id": 3,
        "subtotal": "36000.00",
        "discount": "0.00",
        "payment_fee": "0.00",
        "total_amount": "36000.00",
        "payment_method": "cash",
        "payment_status": "paid",
        "order_status": "preparing",
        "details": [],
        "payment": {}
      }
    ],
    "per_page": 15,
    "total": 1
  }
}
```

### 8.8 Get Cashier Session Summary

```http
GET /api/pos/cashier-sessions/{cashierSession}/summary
```

Response `200`:

```json
{
  "status": "sukses",
  "message": "ok",
  "data": {
    "cashier_session_id": 7,
    "store_id": 1,
    "employee_id": 3,
    "status": "open",
    "opened_at": "2026-07-29T09:00:00.000000Z",
    "closed_at": null,
    "opening_cash": 500000,
    "cash_sales": 36000,
    "qris_sales": 0,
    "cash_in": 100000,
    "cash_out": 50000,
    "expected_cash": 586000,
    "closing_cash": null,
    "cash_difference": null,
    "total_orders": 1
  }
}
```

Catatan Flutter:

- Karena aplikasi ini hanya cash, `qris_sales` bisa diabaikan atau tetap ditampilkan sebagai `0`.
- `expected_cash = opening_cash + cash_sales + cash_in - cash_out`.

### 8.9 Close Cashier Session

```http
POST /api/pos/cashier-sessions/{cashierSession}/close
```

Request body:

| Field | Type | Required | Keterangan |
|---|---|---:|---|
| `closing_cash` | number | Ya | Uang fisik aktual di kasir |
| `closing_notes` | string | Tidak | Catatan tutup kasir |

Contoh request:

```json
{
  "closing_cash": 585000,
  "closing_notes": "Selisih kurang 1000"
}
```

Response `200`:

```json
{
  "status": "sukses",
  "message": "closed",
  "data": {
    "id": 7,
    "store_id": 1,
    "employee_id": 3,
    "opening_cash": 500000,
    "closing_cash": 585000,
    "expected_cash": 586000,
    "cash_difference": -1000,
    "status": "closed",
    "opened_at": "2026-07-29T09:00:00.000000Z",
    "closed_at": "2026-07-29T18:00:00.000000Z",
    "closing_notes": "Selisih kurang 1000"
  }
}
```

## 9. Cash Order

> Catatan mode offline: aplikasi tidak lagi memanggil endpoint ini untuk transaksi, sesi kasir, dan uang masuk/keluar. Semuanya disimpan di perangkat lalu dikirim lewat `POST /api/pos/sync` (lihat bagian 16). Deskripsi di bawah tetap berlaku untuk backend.


### 9.1 Create Cashier Order With Cash Payment

```http
POST /api/pos/cashier-orders
```

Auth required: tidak dipaksa oleh route saat ini, tetapi Flutter POS harus mengirim token dan `employee_id` user login.

Request body:

| Field | Type | Required | Keterangan |
|---|---|---:|---|
| `order_type` | string | Ya | `dine_in_cashier` atau `takeaway` |
| `store_id` | integer | Ya | ID toko aktif |
| `table_id` | integer | Tidak | Wajib secara bisnis jika dine in butuh meja, nullable di backend |
| `employee_id` | integer | Ya | Ambil dari `user.employee_id` |
| `customer_name` | string | Tidak | Nama customer |
| `payment_method` | string | Ya | Selalu isi `cash` |
| `amount_paid` | number | Ya | Uang diterima dari customer |
| `discount` | number | Tidak | Diskon nominal, default `0` |
| `items` | array | Ya | Minimal 1 item |
| `items.*.product_id` | integer | Ya | ID produk |
| `items.*.quantity` | number | Ya | Jumlah, harus lebih dari 0 |
| `items.*.notes` | string | Tidak | Catatan item |

Contoh request takeaway:

```json
{
  "order_type": "takeaway",
  "store_id": 1,
  "employee_id": 3,
  "customer_name": "Andi",
  "payment_method": "cash",
  "amount_paid": 50000,
  "discount": 0,
  "items": [
    {
      "product_id": 10,
      "quantity": 2,
      "notes": "Less ice"
    }
  ]
}
```

Contoh request dine in cashier:

```json
{
  "order_type": "dine_in_cashier",
  "store_id": 1,
  "table_id": 4,
  "employee_id": 3,
  "customer_name": "Meja 4",
  "payment_method": "cash",
  "amount_paid": 100000,
  "discount": 5000,
  "items": [
    {
      "product_id": 10,
      "quantity": 2,
      "notes": null
    },
    {
      "product_id": 11,
      "quantity": 1,
      "notes": "Pedas"
    }
  ]
}
```

Response `201`:

```json
{
  "status": "sukses",
  "message": "created",
  "data": {
    "id": 101,
    "store_id": 1,
    "order_number": "ORD-20260729101500-1234",
    "table_id": null,
    "order_type": "takeaway",
    "customer_name": "Andi",
    "employee_id": 3,
    "cashier_session_id": 7,
    "order_date": "2026-07-29T10:15:00.000000Z",
    "subtotal": 36000,
    "tax": 0,
    "discount": 0,
    "payment_fee": 0,
    "total_amount": 36000,
    "payment_method": "cash",
    "payment_status": "paid",
    "order_status": "preparing",
    "details": [
      {
        "id": 201,
        "order_id": 101,
        "product_id": 10,
        "quantity": "2.00",
        "unit_price": "18000.00",
        "subtotal": "36000.00",
        "notes": "Less ice",
        "product": {
          "id": 10,
          "product_name": "Kopi Susu",
          "sku": "MENU-KOPI-SUSU",
          "selling_price": "18000.00"
        }
      }
    ],
    "payment": {
      "id": 301,
      "order_id": 101,
      "payment_method": "cash",
      "payment_gateway": null,
      "amount_paid": "50000.00",
      "change_amount": "14000.00",
      "payment_fee": "0.00",
      "payment_date": "2026-07-29T10:15:00.000000Z",
      "payment_status": "success"
    }
  }
}
```

Response `422` jika amount paid kurang:

```json
{
  "message": "The given data was invalid.",
  "errors": {
    "amount_paid": [
      "Jumlah pembayaran kurang dari total order"
    ]
  }
}
```

Response `422` jika cashier session belum dibuka:

```json
{
  "message": "The given data was invalid.",
  "errors": {
    "cashier_session": [
      "Operator belum membuka kasir untuk toko ini"
    ]
  }
}
```

Response `422` jika stok tidak cukup:

```json
{
  "message": "The given data was invalid.",
  "errors": {
    "stock": [
      "Stok tidak mencukupi"
    ]
  }
}
```

Catatan Flutter:

- Kirim `payment_method` selalu `cash`.
- Jangan tampilkan metode pembayaran lain di UI.
- `change_amount` dari backend adalah nilai kembalian resmi.
- Gunakan response order untuk receipt.
- Clear cart setelah response `201`.

## 10. Orders

### 10.1 List POS Orders

```http
GET /api/pos/orders
```

Query parameter:

| Parameter | Type | Required | Keterangan |
|---|---|---:|---|
| `store_id` | integer | Disarankan | Filter toko aktif |
| `order_status` | string | Tidak | Filter status order |
| `payment_status` | string | Tidak | Filter status pembayaran |

Nilai `order_status` yang umum:

| Status | Keterangan |
|---|---|
| `pending` | Order belum masuk proses, tidak umum untuk cash |
| `preparing` | Order sedang disiapkan |
| `ready` | Order siap diberikan ke customer |
| `completed` | Order selesai/diambil customer |
| `cancelled` | Order dibatalkan |

Nilai `payment_status` yang umum:

| Status | Keterangan |
|---|---|
| `paid` | Sudah dibayar |
| `pending` | Belum dibayar |
| `cancelled` | Dibatalkan |

Contoh request:

```http
GET /api/pos/orders?store_id=1&order_status=preparing&payment_status=paid
```

Response `200`:

```json
{
  "status": "sukses",
  "message": "ok",
  "data": {
    "current_page": 1,
    "data": [
      {
        "id": 101,
        "store_id": 1,
        "order_number": "ORD-20260729101500-1234",
        "order_type": "takeaway",
        "customer_name": "Andi",
        "employee_id": 3,
        "cashier_session_id": 7,
        "subtotal": "36000.00",
        "total_amount": "36000.00",
        "payment_method": "cash",
        "payment_status": "paid",
        "order_status": "preparing",
        "details": [],
        "payment": {}
      }
    ],
    "per_page": 15,
    "total": 1
  }
}
```

Catatan Flutter:

- Endpoint ini selalu paginate `15` per page di backend saat ini.
- Gunakan filter `store_id` untuk layar order toko aktif.

### 10.2 Get POS Order Detail

```http
GET /api/pos/orders/{order}
```

Path parameter:

| Parameter | Type | Required | Keterangan |
|---|---|---:|---|
| `order` | integer | Ya | ID order |

Response `200`:

```json
{
  "status": "sukses",
  "message": "ok",
  "data": {
    "id": 101,
    "store_id": 1,
    "order_number": "ORD-20260729101500-1234",
    "order_type": "takeaway",
    "customer_name": "Andi",
    "employee_id": 3,
    "cashier_session_id": 7,
    "subtotal": "36000.00",
    "tax": "0.00",
    "discount": "0.00",
    "payment_fee": "0.00",
    "total_amount": "36000.00",
    "payment_method": "cash",
    "payment_status": "paid",
    "order_status": "preparing",
    "store": {
      "id": 1,
      "store_name": "Calon Mantu Main Store"
    },
    "details": [
      {
        "id": 201,
        "order_id": 101,
        "product_id": 10,
        "quantity": "2.00",
        "unit_price": "18000.00",
        "subtotal": "36000.00",
        "notes": "Less ice",
        "product": {
          "id": 10,
          "product_name": "Kopi Susu",
          "sku": "MENU-KOPI-SUSU"
        }
      }
    ],
    "payment": {
      "id": 301,
      "order_id": 101,
      "payment_method": "cash",
      "amount_paid": "50000.00",
      "change_amount": "14000.00",
      "payment_status": "success"
    }
  }
}
```

### 10.3 Update Order Status

```http
PATCH /api/pos/orders/{order}/status
```

Path parameter:

| Parameter | Type | Required | Keterangan |
|---|---|---:|---|
| `order` | integer | Ya | ID order |

Request body:

| Field | Type | Required | Keterangan |
|---|---|---:|---|
| `order_status` | string | Ya | `preparing`, `ready`, `completed`, atau `cancelled` |

Contoh request:

```json
{
  "order_status": "ready"
}
```

Response `200`:

```json
{
  "status": "sukses",
  "message": "updated",
  "data": {
    "id": 101,
    "order_number": "ORD-20260729101500-1234",
    "order_status": "ready",
    "payment_status": "paid"
  }
}
```

Response `422` jika order sudah completed:

```json
{
  "status": "gagal",
  "message": "order sudah completed",
  "data": null
}
```

Catatan Flutter:

- Untuk cash order, status awal setelah checkout adalah `preparing`.
- Gunakan tombol status sesuai flow operasional: `preparing -> ready -> completed`.
- Jangan izinkan update UI jika order sudah `completed`.

## 11. Receipt Data Mapping

Gunakan response dari `POST /api/pos/cashier-orders` untuk membuat struk.

Field receipt yang disarankan:

| Receipt Field | Source |
|---|---|
| Nomor order | `data.order_number` |
| Tanggal | `data.order_date` |
| Customer | `data.customer_name` |
| Kasir | `data.employee_id` atau data employee lokal |
| Items | `data.details` |
| Nama produk | `data.details[].product.product_name` |
| Qty | `data.details[].quantity` |
| Harga | `data.details[].unit_price` |
| Subtotal item | `data.details[].subtotal` |
| Subtotal order | `data.subtotal` |
| Diskon | `data.discount` |
| Total | `data.total_amount` |
| Dibayar | `data.payment.amount_paid` |
| Kembalian | `data.payment.change_amount` |
| Payment method | `data.payment_method` |

Contoh receipt text:

```text
CALON MANTU
Order: ORD-20260729101500-1234
Customer: Andi

2 x Kopi Susu        36.000

Subtotal             36.000
Diskon                    0
Total                36.000
Cash                 50.000
Kembali              14.000

Terima kasih
```

## 12. Common Error Handling

### 12.1 Unauthorized

Response umum:

```json
{
  "message": "Unauthenticated."
}
```

Flutter handling:

- Hapus token lokal.
- Reset auth state.
- Arahkan ke Login Screen.

### 12.2 Validation Error

Contoh:

```json
{
  "message": "The given data was invalid.",
  "errors": {
    "items.0.product_id": [
      "The selected items.0.product_id is invalid."
    ]
  }
}
```

Flutter handling:

- Ambil pesan pertama dari `errors`.
- Jika tidak ada `errors`, tampilkan `message`.

### 12.3 Cashier Session Belum Dibuka

```json
{
  "message": "The given data was invalid.",
  "errors": {
    "cashier_session": [
      "Operator belum membuka kasir untuk toko ini"
    ]
  }
}
```

Flutter handling:

- Arahkan ke Open Cashier Screen.
- Jangan retry checkout otomatis sebelum session open.

### 12.4 Amount Paid Kurang

```json
{
  "message": "The given data was invalid.",
  "errors": {
    "amount_paid": [
      "Jumlah pembayaran kurang dari total order"
    ]
  }
}
```

Flutter handling:

- Highlight input `amount_paid`.
- Tampilkan total final dari backend jika tersedia di UI lokal.

### 12.5 Stok Tidak Cukup

```json
{
  "message": "The given data was invalid.",
  "errors": {
    "stock": [
      "Stok tidak mencukupi"
    ]
  }
}
```

Flutter handling:

- Tampilkan dialog stok tidak cukup.
- Refresh menu produk.
- Minta kasir ubah cart.

## 13. Endpoint Summary

Kolom terakhir menunjukkan pemakaian oleh aplikasi sejak mode offline. Endpoint "Tidak dipakai" masih ada di backend.

| Feature | Method | Endpoint | Pemakaian aplikasi |
|---|---|---|---|
| Login | `POST` | `/api/auth/login` | Dipakai |
| Current user | `GET` | `/api/me` | Dipakai |
| User stores | `GET` | `/api/me/stores` | Dipakai |
| Set current store | `POST` | `/api/me/current-store` | Dipakai |
| Logout | `POST` | `/api/auth/logout` | Dipakai |
| Menu | `GET` | `/api/pos/menu` | Dipakai |
| Menu version | `GET` | `/api/pos/menu/version` | Dipakai tiap 15 detik selama kasir login dan aplikasi terbuka. `404` → menu penuh diunduh paling sering tiap 5 menit |
| Saved carts list | `GET` | `/api/pos/carts` | Dipakai hanya saat persiapan awal toko (mengimpor keranjang yang sudah ada di server). Jika server membalas error yang menetap (500, atau 4xx selain 408 dan 429), toko tetap disiapkan tanpa keranjang itu dan kasir diberi tahu. Tanpa jawaban, atau 408, 429, 502, 503, 504, persiapan diulang |
| Saved carts create, update, items, checkout | `POST` / `PUT` / `PATCH` / `DELETE` | `/api/pos/carts...` | Tidak dipakai (keranjang dan checkout lokal; diganti `order`) |
| Open cashier | `POST` | `/api/pos/cashier-sessions/open` | Tidak dipakai (diganti `session_open` di `/api/pos/sync`) |
| Current cashier | `GET` | `/api/pos/cashier-sessions/current` | Dipakai saat persiapan awal toko |
| List cashier sessions | `GET` | `/api/pos/cashier-sessions` | Dipakai saat Riwayat atau Rekap Kas dibuka (`status=closed`, `from_date` = tanggal WIB 6 hari lalu) untuk mengimpor sesi tertutup yang belum ada di tablet |
| Cashier detail | `GET` | `/api/pos/cashier-sessions/{cashierSession}` | Tidak dipakai |
| Cash movement create | `POST` | `/api/pos/cashier-sessions/{cashierSession}/cash-movements` | Tidak dipakai (diganti `cash_movement`) |
| Cash movements | `GET` | `/api/pos/cashier-sessions/{cashierSession}/cash-movements` | Dipakai saat persiapan awal toko (sesi yang sedang buka) dan saat mengimpor sesi tertutup |
| Cashier orders | `GET` | `/api/pos/cashier-sessions/{cashierSession}/orders` | Dipakai saat persiapan awal toko (sesi yang sedang buka) dan saat mengimpor sesi tertutup |
| Cashier summary | `GET` | `/api/pos/cashier-sessions/{cashierSession}/summary` | Tidak dipakai |
| Close cashier | `POST` | `/api/pos/cashier-sessions/{cashierSession}/close` | Tidak dipakai (diganti `session_close`) |
| Create cash order | `POST` | `/api/pos/cashier-orders` | Tidak dipakai (diganti `order`) |
| List orders | `GET` | `/api/pos/orders` | Tidak dipakai (riwayat dari data lokal) |
| Order detail | `GET` | `/api/pos/orders/{order}` | Tidak dipakai |
| Update order status | `PATCH` | `/api/pos/orders/{order}/status` | Tidak dipakai |

## 14. Implementation Notes For Flutter Repository Layer

Repository method yang disarankan:

```dart
Future<ApiResponse<LoginResult>> login(String username, String password);
Future<ApiResponse<User>> getMe();
Future<ApiResponse<List<Store>>> getStores();
Future<ApiResponse<User>> setCurrentStore(int storeId);
Future<ApiResponse<void>> logout();

Future<ApiResponse<PaginatedResponse<Product>>> getMenu({
  required int storeId,
  int? categoryId,
  String? search,
  int perPage = 100,
});

Future<ApiResponse<CashierSession?>> getCurrentCashierSession(int storeId);
Future<ApiResponse<CashierSession>> openCashierSession({
  required int storeId,
  required double openingCash,
  String? openingNotes,
});

Future<ApiResponse<Order>> createCashOrder(CreateCashOrderRequest request);
Future<ApiResponse<PaginatedResponse<Order>>> getOrders({
  required int storeId,
  String? orderStatus,
  String? paymentStatus,
});
Future<ApiResponse<Order>> getOrderDetail(int orderId);
Future<ApiResponse<Order>> updateOrderStatus(int orderId, String status);

Future<ApiResponse<CashierSummary>> getCashierSummary(int sessionId);
Future<ApiResponse<CashMovement>> addCashMovement(AddCashMovementRequest request);
Future<ApiResponse<CashierSession>> closeCashierSession({
  required int sessionId,
  required double closingCash,
  String? closingNotes,
});
```

Recommended local persistence:

| Data | Storage |
|---|---|
| Token | `flutter_secure_storage` |
| Last selected store id | Secure storage/shared preferences |
| Cart | Memory state, optionally local DB for draft |
| User profile cache | Memory state/shared preferences |

Recommended checkout guard di Flutter:

```text
if token missing -> go login
if currentStore missing -> go store selector
if employeeId missing -> show account error
if currentSession missing -> go open cashier
if cart empty -> block checkout
if amountPaid < localTotal -> show validation
POST create cash order
```

## 15. Notes For Backend Differences

Beberapa endpoint POS saat ini belum semuanya berada di middleware `auth:sanctum`. Walaupun begitu, aplikasi Flutter kasir harus tetap mengirim Bearer token untuk semua endpoint POS agar siap jika backend diperketat di kemudian hari.

Dokumen ini sengaja tidak mendokumentasikan endpoint order QR meja, QRIS, Midtrans, dan BNI QRIS karena aplikasi POS yang diminta hanya menggunakan pembayaran cash.

## 16. Sinkronisasi Offline

Aplikasi bekerja offline-first: sesi kasir, order, uang masuk/keluar, dan penutupan kasir disimpan di SQLite perangkat lalu masuk antrian (outbox). Antrian dikirim ke backend lewat satu endpoint. Kontrak lengkap (payload per jenis, kode hasil) ada di `docs/superpowers/specs/2026-10-11-offline-mode-backend-guide.md` bagian 4; ringkasan di bawah.

Endpoint tulis lama untuk checkout, keranjang tersimpan, sesi kasir, dan uang masuk/keluar tidak lagi dipakai aplikasi. Yang masih dibaca: `GET /api/pos/cashier-sessions/current`, `GET /api/pos/carts`, serta `GET /api/pos/cashier-sessions/{id}/orders` dan `/cash-movements` untuk sesi yang masih buka, sekali saat persiapan awal toko (lihat bagian 13). Saat Riwayat atau Rekap Kas dibuka, aplikasi juga membaca `GET /api/pos/cashier-sessions?status=closed&from_date=` beserta `/orders` dan `/cash-movements` setiap sesi tertutup yang belum ada di tablet. Data ini disimpan di perangkat sebagai data tersinkron dan dicocokkan lewat `id` server atau `client_id`, jadi respons perlu menyertakan `client_id` dan `client_order_number`. Keranjang meja hanya ada di perangkat. Kunci idempotensi checkout lama diganti `local_id` setiap entri.

### 16.1 Request

```http
POST /api/pos/sync
Authorization: Bearer <token>
Accept: application/json
Content-Type: application/json
```

```json
{
  "store_id": 1,
  "entries": [
    { "local_id": "3f8b1c2e-6a1d-4f5e-9b7a-1c2d3e4f5a6b", "type": "session_open", "payload": {} },
    { "local_id": "7c9d0e1f-2a3b-4c5d-8e9f-0a1b2c3d4e5f", "type": "order", "payload": {} }
  ]
}
```

- `store_id` ada di level atas; semua entri dalam satu request untuk toko itu.
- `entries` berisi 1-20 entri, diproses berurutan. Aplikasi mengirim paling banyak 20 entri per request, yang tertua dulu, dengan timeout 30 detik.
- `local_id` adalah UUID yang dibuat tablet dan menjadi kunci anti-dobel. Payload yang sama persis dikirim ulang pada setiap percobaan.
- `type`: `session_open`, `order`, `cash_movement`, `session_close`.
- Waktu ISO-8601 UTC, uang dalam rupiah tanpa desimal.

### 16.2 Hasil per entri dan penanganan di aplikasi

Server membalas HTTP 200 dengan `data.results[]` berurutan: `local_id`, `status`, `server_id`, `order_number` (untuk `order`), `duplicate`, serta `code` dan `message` bila tidak `ok`.

| `status` | Penanganan di aplikasi |
|---|---|
| `ok` | Entri ditandai tersinkron dan `server_id` disimpan. Untuk order, nomor struk sementara `T…` diganti `order_number` dari server. `duplicate: true` berarti sudah pernah diterima; diperlakukan sama seperti `ok` |
| `rejected` | Ditolak karena alasan bisnis. Entri menjadi "Perlu perhatian" dan tidak dikirim ulang otomatis. Kasir bisa "Coba Lagi" atau "Abaikan" di panel sinkron. "Abaikan" pada `session_open` ikut mengabaikan data sesi itu; sesi tersebut tidak menerima order atau uang masuk/keluar baru, dan penutupannya hanya disimpan di perangkat (tanpa `session_close`) |
| `retry` | Belum bisa diproses (misalnya `session_unknown`, `in_progress`, `server_error`). Entri tetap antri dan dikirim ulang dengan jeda 30 detik, 1 menit, 2 menit, lalu 5 menit. Alasannya disimpan; hasil yang hilang atau berstatus tidak dikenal dicatat sebagai `missing_result` / `unknown_status`. Setelah 8 kali `retry` berturut-turut (kegagalan jaringan untuk seluruh request tidak ikut dihitung), entri juga masuk "Perlu perhatian" (tetap dikirim) dengan "Coba Lagi" dan "Abaikan" |

Respons non-200 menghentikan putaran sinkron, dan entri di batch itu tetap antri:

| HTTP | Penanganan |
|---|---|
| 401 | Token dihapus dan kasir kembali ke login. Antrian tetap tersimpan dan dikirim setelah login ulang |
| 403 / 422 | Putaran berhenti dengan pesan galat; entri tetap antri |
| 5xx, 429, atau jaringan gagal | Status jaringan menjadi offline; coba lagi dengan jeda di atas |

Logout dan ganti toko ditolak selama masih ada entri yang antri atau "Perlu perhatian" (ditolak, atau 8 kali `retry`). Entri itu harus terkirim, dicoba lagi, atau diabaikan dulu. Pengecualian: jika server menolak seluruh request sinkron untuk akun ini (4xx selain 401, 408, dan 429, misalnya `422` "user belum terhubung ke employee"), logout dan ganti toko diizinkan; data tetap tersimpan di tablet dan dikirim setelah akun lain masuk.

Setiap putaran sinkron mengirim antrian toko aktif lebih dulu, lalu antrian toko lain yang masih tersisa di tablet (misalnya sebelum toko akun berubah), dengan `store_id` toko tersebut. Backend memeriksa `store_id` itu terhadap toko yang boleh diakses akun. Tablet tidak memulai sinkron selama tidak ada akun yang login; logout di tengah sinkron menghentikan pengiriman sebelum batch berikutnya.

Aplikasi juga memanggil `GET /api/me` untuk "Cek & Sinkronkan" (mengukur latensi; balasan 3 detik atau lebih ditampilkan "Lambat").
