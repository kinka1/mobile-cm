# POS Cart Bulk Items API

## Endpoint

```http
POST /api/pos/carts/{cartId}/items/bulk
```

Endpoint ini digunakan untuk menambahkan banyak item sekaligus ke named POS cart.

Endpoint ini berbeda dari:

```http
POST /api/pos/carts/{cartId}/items
```

Endpoint single item hanya menerima satu item per request, sedangkan endpoint bulk menerima array `items`.

## Auth

Wajib login.

```http
Authorization: Bearer {token}
```

## Headers

```http
Authorization: Bearer {token}
Accept: application/json
Content-Type: application/json
```

## Path Params

| Param | Type | Required | Description |
|---|---|---:|---|
| `cartId` | integer | Ya | ID named POS cart |

## Request Body

```json
{
  "items": [
    {
      "product_id": 60,
      "quantity": 1,
      "notes": "Less ice"
    },
    {
      "product_id": 61,
      "quantity": 2,
      "notes": null
    },
    {
      "product_id": 62,
      "quantity": 1
    }
  ]
}
```

## Request Fields

| Field | Type | Required | Description |
|---|---|---:|---|
| `items` | array | Ya | Daftar item yang akan ditambahkan |
| `items[].product_id` | integer | Ya | ID produk/menu |
| `items[].quantity` | number | Ya | Jumlah item, harus lebih dari `0` |
| `items[].notes` | string/null | Tidak | Catatan item |

## Behavior

- Semua `product_id` harus berasal dari store yang sama dengan cart.
- Cart harus milik user yang sedang login.
- Cart harus berstatus `active`.
- Jika produk belum ada di cart, backend membuat item baru.
- Jika produk sudah ada di cart, backend menambahkan quantity ke quantity yang sudah ada.
- Jika `notes` dikirim pada item yang sudah ada, notes akan di-update.
- Jika `notes` tidak dikirim pada item yang sudah ada, notes lama dipertahankan.
- Proses dibungkus dalam database transaction.
- Jika salah satu item invalid, request gagal dan tidak ada item yang tersimpan sebagian.

## Example Request

```http
POST /api/pos/carts/445/items/bulk
Authorization: Bearer {token}
Accept: application/json
Content-Type: application/json
```

```json
{
  "items": [
    {
      "product_id": 60,
      "quantity": 1,
      "notes": "Less ice"
    },
    {
      "product_id": 61,
      "quantity": 2,
      "notes": null
    }
  ]
}
```

## Success Response 201

```json
{
  "status": "sukses",
  "message": "created",
  "data": {
    "id": 445,
    "user_id": 13,
    "store_id": 3,
    "name": "Cart 2",
    "status": "active",
    "items": [
      {
        "id": 1586,
        "product_id": 60,
        "quantity": 1,
        "unit_price": 12000,
        "subtotal": 12000,
        "notes": "Less ice",
        "product": {
          "id": 60,
          "store_id": 3,
          "product_name": "Lychee Tea",
          "sku": "CM-LYCHEE-TEA",
          "category_id": 18,
          "product_type": "menu",
          "description": null,
          "unit_of_measure": "pcs",
          "minimum_stock": "0.0000",
          "current_stock": "999968.0000",
          "cost_price": "0.00",
          "selling_price": "12000.00",
          "is_active": 1,
          "deleted_at": null
        }
      },
      {
        "id": 1587,
        "product_id": 61,
        "quantity": 2,
        "unit_price": 18000,
        "subtotal": 36000,
        "notes": null,
        "product": {
          "id": 61,
          "store_id": 3,
          "product_name": "Matcha OG",
          "sku": "CM-MATCHA-OG",
          "selling_price": "18000.00"
        }
      }
    ],
    "subtotal": 48000,
    "total_items": 2
  }
}
```

## Validation Error 422

Jika `items` kosong:

```json
{
  "message": "The items field is required.",
  "errors": {
    "items": [
      "The items field is required."
    ]
  }
}
```

Jika salah satu quantity tidak valid:

```json
{
  "message": "The items.0.quantity field must be greater than 0.",
  "errors": {
    "items.0.quantity": [
      "The items.0.quantity field must be greater than 0."
    ]
  }
}
```

Jika product tidak ada atau bukan dari store cart:

```json
{
  "message": "The selected items.0.product_id is invalid.",
  "errors": {
    "items.0.product_id": [
      "The selected items.0.product_id is invalid."
    ]
  }
}
```

Jika cart tidak aktif:

```json
{
  "message": "keranjang tidak aktif"
}
```

## Not Found 404

Response `404` terjadi jika:

- `cartId` tidak ditemukan.
- Cart bukan milik user login.

## Notes For FE

- Gunakan endpoint bulk jika user menambahkan beberapa item sekaligus.
- Gunakan endpoint single item jika hanya menambahkan satu produk.
- `quantity` boleh integer atau decimal, tapi untuk menu normal disarankan integer.
- Response mengembalikan cart terbaru setelah semua item diproses.
- `total_items` adalah jumlah baris item unik, bukan total quantity.
