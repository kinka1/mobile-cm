# POS Cart Sync Items API

## Endpoint

```http
PUT /api/pos/carts/{cartId}/items
```

Endpoint ini digunakan untuk mengganti seluruh isi named POS cart agar sama persis dengan payload dari frontend.

Gunakan endpoint ini saat frontend memiliki final cart state dan ingin memastikan isi cart backend sama dengan UI sebelum checkout.

## Difference From Bulk Add

Bulk add:

```http
POST /api/pos/carts/{cartId}/items/bulk
```

Behavior bulk add adalah menambahkan quantity jika produk sudah ada.

Sync items:

```http
PUT /api/pos/carts/{cartId}/items
```

Behavior sync adalah set cart backend menjadi persis seperti payload.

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
      "product_id": 18,
      "quantity": 2,
      "notes": null
    },
    {
      "product_id": 67,
      "quantity": 2,
      "notes": "Less ice"
    }
  ]
}
```

## Request Fields

| Field | Type | Required | Description |
|---|---|---:|---|
| `items` | array | Ya | Final list item cart dari UI |
| `items[].product_id` | integer | Ya | ID produk/menu |
| `items[].quantity` | number | Ya | Quantity final, harus lebih dari `0` |
| `items[].notes` | string/null | Tidak | Catatan final item |

## Empty Cart Request

Untuk mengosongkan cart, kirim array kosong:

```json
{
  "items": []
}
```

## Behavior

- Cart harus milik user login.
- Cart harus berstatus `active`.
- Semua `product_id` harus berasal dari store yang sama dengan cart.
- Semua proses dibungkus database transaction.
- Item yang tidak ada di payload akan dihapus dari cart.
- Item yang ada di payload akan diset sesuai `quantity` dan `notes` payload.
- Jika item belum ada di cart, backend membuat item baru.
- Jika item sudah ada di cart, backend update quantity, bukan menambahkan quantity.
- Jika salah satu item invalid, seluruh request gagal dan cart tidak berubah sebagian.

## Recommended FE Flow Before Checkout

```text
1. Create cart jika belum ada
2. PUT /api/pos/carts/{cartId}/items
3. POST /api/pos/carts/{cartId}/checkout
```

Flow ini memastikan backend cart final selalu sama dengan UI final sebelum checkout.

## Example Request

```http
PUT /api/pos/carts/445/items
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

## Success Response 200

```json
{
  "status": "sukses",
  "message": "updated",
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
          "selling_price": "12000.00"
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

## Success Response Empty Cart 200

```json
{
  "status": "sukses",
  "message": "updated",
  "data": {
    "id": 445,
    "user_id": 13,
    "store_id": 3,
    "name": "Cart 2",
    "status": "active",
    "items": [],
    "subtotal": 0,
    "total_items": 0
  }
}
```

## Validation Error 422

Jika `items` tidak dikirim:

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

- Gunakan endpoint ini sebelum checkout jika FE menyimpan cart state sendiri.
- Endpoint ini aman untuk mencegah double quantity karena quantity diset, bukan ditambahkan.
- `total_items` adalah jumlah baris item unik, bukan total quantity.
- Untuk menu normal, kirim `quantity` sebagai integer.
