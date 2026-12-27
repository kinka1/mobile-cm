/// Server JSON as the POS endpoints return it, shared by the server
/// history tests.
library;

/// A closed session as `GET /pos/cashier-sessions` returns it.
Map<String, dynamic> serverSessionJson({int id = 7, String? clientId}) => {
  'id': id,
  'client_id': clientId,
  'store_id': 1,
  'employee_id': 3,
  'opening_cash': '500000.00',
  'status': 'closed',
  'opened_at': '2026-12-27T01:00:00.000000Z',
  'closed_at': '2026-12-27T10:00:00.000000Z',
  'closing_cash': '585000.00',
  'closing_notes': 'Aman',
  'store': {'id': 1, 'store_name': 'Toko Satu'},
  'employee': {'id': 3, 'full_name': 'Rendra'},
};

/// An order as `GET /pos/cashier-sessions/{id}/orders` returns it.
Map<String, dynamic> serverOrderJson({
  int id = 101,
  String? clientId,
  String clientOrderNumber = 'T1-261227-0012',
}) => {
  'id': id,
  'store_id': 1,
  'cashier_session_id': 7,
  'employee_id': 3,
  'order_number': 'ORD-20261227091500-1234',
  'client_id': clientId,
  'client_order_number': clientOrderNumber,
  'order_type': 'dine_in_cashier',
  'table_label': 'Meja 5',
  'customer_name': 'Nisa',
  'subtotal': '42000.00',
  'discount': '0.00',
  'total_amount': '42000.00',
  'payment_method': 'cash',
  'payment_status': 'paid',
  'order_status': 'preparing',
  'created_at': '2026-12-27T02:15:00.000000Z',
  'details': [
    {
      'id': 201,
      'product_id': 10,
      'item_type': 'menu',
      'quantity': '2.00',
      'unit_price': '18000.00',
      'subtotal': '39000.00',
      'notes': 'less ice',
      'product': {'id': 10, 'product_name': 'Kopi Susu'},
      'modifiers': [
        {
          'modifier_id': 5,
          'name': 'Extra shot',
          'price_delta': '1500.00',
          'quantity': 1,
        },
      ],
    },
    {
      'id': 202,
      'product_id': null,
      'item_type': 'custom',
      'item_name': 'Parkir',
      'quantity': '1.00',
      'unit_price': '3000.00',
      'subtotal': '3000.00',
    },
  ],
  'payment': {
    'payment_method': 'cash',
    'amount_paid': '50000.00',
    'change_amount': '8000.00',
  },
};

/// Cash movements as `GET /pos/cashier-sessions/{id}/cash-movements`
/// returns them.
List<Map<String, dynamic>> serverMovementsJson() => [
  {
    'id': 12,
    'cashier_session_id': 7,
    'type': 'cash_in',
    'amount': '100000.00',
    'category': 'modal_tambahan',
    'description': 'Tambahan uang kecil',
    'created_at': '2026-12-27T03:00:00.000000Z',
  },
  {
    'id': 13,
    'cashier_session_id': 7,
    'type': 'cash_out',
    'amount': '50000.00',
    'category': 'belanja',
    'description': 'Es batu',
    'created_at': '2026-12-27T04:00:00.000000Z',
  },
];
