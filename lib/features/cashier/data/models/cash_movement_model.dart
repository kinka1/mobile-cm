/// A cash movement as `GET /pos/cashier-sessions/{id}/cash-movements`
/// returns it, read to copy the server's movements into the tablet.
class CashMovementModel {
  const CashMovementModel({
    required this.id,
    required this.type,
    required this.amount,
    this.clientId,
    this.category,
    this.description,
    this.createdAt,
  });

  final int id;
  final String type;
  final double amount;

  /// The tablet's `local_id` for a movement the tablet sent, if any.
  final String? clientId;
  final String? category;
  final String? description;
  final String? createdAt;

  factory CashMovementModel.fromJson(Map<String, dynamic> json) {
    return CashMovementModel(
      id: _readInt(json['id']),
      type: json['type']?.toString() ?? 'cash_in',
      amount: _readDouble(json['amount']),
      clientId: _readText(json['client_id']),
      category: _readText(json['category']),
      description: _readText(json['description']),
      createdAt: _readText(json['created_at']),
    );
  }

  static int _readInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value) ?? 0;
    return 0;
  }

  static double _readDouble(Object? value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value) ?? 0;
    return 0;
  }

  static String? _readText(Object? value) {
    final text = value?.toString().trim();
    return text == null || text.isEmpty ? null : text;
  }
}
