part of '../cashier_demo_page.dart';

String _formatRupiah(double value) {
  final rounded = value.round();
  final number = rounded.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < number.length; i++) {
    final position = number.length - i;
    buffer.write(number[i]);
    if (position > 1 && position % 3 == 1) {
      buffer.write('.');
    }
  }
  return rounded < 0 ? '-Rp$buffer' : 'Rp$buffer';
}

/// The temporary number the receipt was printed with, once the order has a
/// different final number; null otherwise.
String? _temporaryReceiptNumber(PosOrder order) {
  final temporary = order.clientOrderNumber;
  if (temporary == null || temporary == order.orderNumber) return null;
  return temporary;
}

double _parseMoney(String value) {
  final normalized = value.replaceAll('.', '').replaceAll(',', '').trim();
  if (normalized.isEmpty) return 0;
  return double.tryParse(normalized) ?? 0;
}

/// A percentage with a comma or a dot as the decimal mark: "7,5" is 7.5,
/// "7," is 7 and ",5" is 0.5. An empty field is 0; text that is not one
/// number, such as "7,,5", is null.
double? _parsePercent(String value) {
  final text = value.trim();
  if (text.isEmpty) return 0;
  final match = RegExp(r'^(\d*)[.,]?(\d*)$').firstMatch(text);
  if (match == null) return null;
  final whole = match[1]!;
  final fraction = match[2]!;
  if (whole.isEmpty && fraction.isEmpty) return null;
  return double.parse(
    '${whole.isEmpty ? '0' : whole}.${fraction.isEmpty ? '0' : fraction}',
  );
}

String _cashMovementCompactLabel(CashMovement movement) {
  final description = movement.description?.trim();
  if (description != null && description.isNotEmpty) return description;
  final category = movement.category?.trim();
  if (category != null && category.isNotEmpty) return category;
  return movement.type == 'cash_in' ? 'Uang masuk' : 'Uang keluar';
}

String _cashierName({
  required String? employeeName,
  required String? fallbackName,
  required int employeeId,
}) {
  final name = employeeName?.trim();
  if (name != null && name.isNotEmpty) return name;
  final fallback = fallbackName?.trim();
  if (fallback != null && fallback.isNotEmpty && fallback != '-') {
    return fallback;
  }
  return 'Kasir #$employeeId';
}

String _formatQuantity(num value) {
  if (value % 1 == 0) return value.round().toString();
  return value.toStringAsFixed(2);
}

String _formatTime(String? source) {
  final date = parseWibDate(source);
  return date == null ? '-' : formatWibTime(date);
}

String _formatDateTime(String? source) {
  final date = parseWibDate(source);
  return date == null ? '-' : formatWibDateTime(date);
}

String _dateKey(String? source) {
  final date = parseWibDate(source);
  if (date == null) return 'Tanggal tidak tersedia';
  return formatWibDate(date);
}

String _paymentLabel(String method) {
  return switch (method) {
    'cash' => 'Tunai',
    'qris' => 'QRIS',
    'transfer' => 'Transfer',
    _ => method,
  };
}

String _sessionStatusLabel(String status) {
  return switch (status) {
    'open' => 'Terbuka',
    'closed' => 'Selesai',
    _ => status,
  };
}

String _statusLabel(String status) {
  return switch (status) {
    'paid' => 'Lunas',
    'pending' => 'Menunggu',
    'cancelled' => 'Dibatalkan',
    'preparing' => 'Diproses',
    'ready' => 'Siap',
    'completed' => 'Selesai',
    'success' => 'Berhasil',
    _ => status,
  };
}

Map<String, List<PosOrder>> _groupOrdersByDate(List<PosOrder> orders) {
  final grouped = <String, List<PosOrder>>{};
  for (final order in orders) {
    grouped.putIfAbsent(_dateKey(order.createdAt), () => []).add(order);
  }
  return grouped;
}

Map<String, List<CashierSession>> _groupSessionsByDate(
  List<CashierSession> sessions,
) {
  final grouped = <String, List<CashierSession>>{};
  for (final session in sessions) {
    grouped.putIfAbsent(_dateKey(session.openedAt), () => []).add(session);
  }
  return grouped;
}

Map<String, int> _soldProductsFromOrders(List<PosOrder> orders) {
  final products = <String, int>{};
  for (final order in orders) {
    for (final detail in order.details) {
      products.update(
        detail.productName,
        (quantity) => quantity + detail.quantity,
        ifAbsent: () => detail.quantity,
      );
    }
  }
  return products;
}

Map<String, Map<String, int>> _soldProductsByDateFromOrders(
  List<PosOrder> orders,
) {
  final grouped = <String, Map<String, int>>{};
  for (final order in orders) {
    final products = grouped.putIfAbsent(_dateKey(order.createdAt), () => {});
    for (final detail in order.details) {
      products.update(
        detail.productName,
        (quantity) => quantity + detail.quantity,
        ifAbsent: () => detail.quantity,
      );
    }
  }
  grouped.removeWhere((_, products) => products.isEmpty);
  return grouped;
}
