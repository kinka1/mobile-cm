part of '../cashier_demo_page.dart';

String _formatRupiah(double value) {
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

double _parseMoney(String value) {
  final normalized = value.replaceAll('.', '').replaceAll(',', '').trim();
  if (normalized.isEmpty) return 0;
  return double.tryParse(normalized) ?? 0;
}

String _formatSignedRupiah(double value) {
  if (value < 0) return '-${_formatRupiah(value.abs())}';
  return _formatRupiah(value);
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
  final date = _parseWibDate(source);
  if (date == null) return '-';
  return '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
}

String _formatDateTime(String? source) {
  final date = _parseWibDate(source);
  if (date == null) return '-';
  return '${_formatDate(date)} ${_formatTime(source)} WIB';
}

String _formatDate(DateTime date) {
  const days = ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu'];
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];
  return '${days[date.weekday - 1]}, ${date.day} ${months[date.month - 1]} ${date.year}';
}

String _dateKey(String? source) {
  final date = _parseWibDate(source);
  if (date == null) return 'Tanggal tidak tersedia';
  return _formatDate(date);
}

DateTime? _parseWibDate(String? source) {
  final text = source?.trim();
  if (text == null || text.isEmpty) return null;
  final date = DateTime.tryParse(text);
  if (date == null) return null;
  final hasExplicitTimezone =
      text.endsWith('Z') || RegExp(r'[+-]\d\d:?\d\d$').hasMatch(text);
  if (!hasExplicitTimezone) return date;
  return date.toUtc().add(const Duration(hours: 7));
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
