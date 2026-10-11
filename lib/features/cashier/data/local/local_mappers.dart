import 'dart:convert';

import 'package:calon_mantoe/features/cashier/domain/entities/cash_movement.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cashier_session.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_modifier.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_order.dart';
import 'package:calon_mantoe/features/sync/domain/entities/sync_state.dart';

/// Formats a rupiah amount as whole numbers, e.g. `Rp1.500.000`.
String formatRupiah(double value) {
  final number = value.round().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < number.length; i++) {
    final position = number.length - i;
    buffer.write(number[i]);
    if (position > 1 && position % 3 == 1) {
      buffer.write('.');
    }
  }
  return 'Rp$buffer';
}

/// Two-letter initials for a product tile, or `--` for a blank name.
String initialsOf(String name) {
  final words = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((word) => word.isNotEmpty)
      .toList(growable: false);
  if (words.isEmpty) return '--';
  if (words.length == 1) return words.first.substring(0, 1).toUpperCase();
  return '${words[0][0]}${words[1][0]}'.toUpperCase();
}

/// Maps a `cashier_sessions` row to a [CashierSession].
CashierSession sessionFromRow(Map<String, Object?> row) {
  return CashierSession(
    id: row['id'] as int,
    storeId: row['store_id'] as int,
    employeeId: row['employee_id'] as int,
    openingCash: (row['opening_cash'] as int).toDouble(),
    status: row['status'] as String,
    openedAt: row['opened_at'] as String,
    storeName: row['store_name'] as String?,
    employeeName: row['employee_name'] as String?,
    localId: row['local_id'] as String,
    serverId: row['server_id'] as int?,
    syncState: SyncState.parse(row['sync_state'] as String),
    closedAt: row['closed_at'] as String?,
    closingCash: (row['closing_cash'] as int?)?.toDouble(),
  );
}

/// Maps a `cash_movements` row to a [CashMovement].
CashMovement cashMovementFromRow(Map<String, Object?> row) {
  return CashMovement(
    id: row['id'] as int,
    cashierSessionId: row['session_id'] as int,
    type: row['type'] as String,
    amount: (row['amount'] as int).toDouble(),
    category: row['category'] as String?,
    description: row['description'] as String?,
    createdAt: row['created_at'] as String,
    syncState: SyncState.parse(row['sync_state'] as String),
  );
}

/// Maps an `orders` row and its `order_items` rows to a [PosOrder].
PosOrder orderFromRows(
  Map<String, Object?> row,
  List<Map<String, Object?>> itemRows,
) {
  final clientOrderNumber = row['client_order_number'] as String;
  return PosOrder(
    id: row['id'] as int,
    orderNumber: (row['order_number'] as String?) ?? clientOrderNumber,
    subtotal: (row['subtotal'] as int).toDouble(),
    discount: (row['discount'] as int).toDouble(),
    totalAmount: (row['total'] as int).toDouble(),
    paymentMethod: row['payment_method'] as String,
    paymentStatus: 'paid',
    orderStatus: 'preparing',
    amountPaid: (row['amount_paid'] as int?)?.toDouble(),
    changeAmount: (row['change_amount'] as int?)?.toDouble(),
    cashierSessionId: row['session_id'] as int,
    orderType: row['order_type'] as String,
    tableLabel: row['table_label'] as String?,
    customerName: row['customer_name'] as String?,
    createdAt: row['ordered_at'] as String,
    details: itemRows.map(_orderItemFromRow).toList(growable: false),
    localId: row['local_id'] as String,
    clientOrderNumber: clientOrderNumber,
    syncState: SyncState.parse(row['sync_state'] as String),
    syncError: row['sync_error'] as String?,
  );
}

PosOrderItem _orderItemFromRow(Map<String, Object?> row) {
  return PosOrderItem(
    productId: (row['product_id'] as int?) ?? 0,
    productName: row['name'] as String,
    quantity: row['quantity'] as int,
    unitPrice: (row['unit_price'] as int).toDouble(),
    subtotal: (row['subtotal'] as int).toDouble(),
    notes: row['notes'] as String?,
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
          id: (json['modifier_id'] as num?)?.toInt() ?? 0,
          name: json['name']?.toString() ?? '-',
          priceDelta: (json['price_delta'] as num?)?.toDouble() ?? 0,
          quantity: (json['quantity'] as num?)?.toInt() ?? 1,
        ),
      )
      .toList(growable: false);
}
