import 'package:calon_mantoe/features/cashier/domain/entities/pos_order.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_modifier.dart';

class PosOrderModel {
  const PosOrderModel({
    required this.id,
    required this.orderNumber,
    required this.subtotal,
    required this.discount,
    required this.totalAmount,
    required this.paymentMethod,
    required this.paymentStatus,
    required this.orderStatus,
    required this.details,
    this.amountPaid,
    this.changeAmount,
    this.cashierSessionId,
    this.orderType,
    this.tableLabel,
    this.customerName,
    this.createdAt,
    this.storeId,
    this.employeeId,
    this.clientId,
    this.clientOrderNumber,
  });

  final int id;
  final String orderNumber;
  final double subtotal;
  final double discount;
  final double totalAmount;
  final String paymentMethod;
  final String paymentStatus;
  final String orderStatus;
  final double? amountPaid;
  final double? changeAmount;
  final int? cashierSessionId;
  final String? orderType;
  final String? tableLabel;
  final String? customerName;
  final String? createdAt;
  final List<PosOrderItemModel> details;
  final int? storeId;
  final int? employeeId;

  /// The tablet's `local_id` for an order the tablet sent, if any.
  final String? clientId;

  /// The tablet's temporary number (`T…`) for an order the tablet sent.
  final String? clientOrderNumber;

  factory PosOrderModel.fromJson(Map<String, dynamic> json) {
    final details = json['details'];
    final payment = json['payment'];
    return PosOrderModel(
      id: _readInt(json['id']),
      orderNumber: json['order_number']?.toString() ?? '#${json['id'] ?? '-'}',
      subtotal: _readDouble(json['subtotal']),
      discount: _readDouble(json['discount'] ?? json['discount_amount']),
      totalAmount: _readDouble(json['total_amount']),
      paymentMethod:
          (json['payment_method'] ??
                  (payment is Map<String, dynamic>
                      ? payment['payment_method']
                      : null))
              ?.toString() ??
          '-',
      paymentStatus: json['payment_status']?.toString() ?? '-',
      orderStatus: json['order_status']?.toString() ?? '-',
      amountPaid: payment is Map<String, dynamic>
          ? _readNullableDouble(payment['amount_paid'] ?? payment['amount'])
          : null,
      changeAmount: payment is Map<String, dynamic>
          ? _readNullableDouble(payment['change_amount'])
          : null,
      cashierSessionId: _readNullableInt(json['cashier_session_id']),
      orderType: json['order_type']?.toString(),
      tableLabel: json['table_label']?.toString(),
      customerName: json['customer_name']?.toString(),
      createdAt:
          (json['order_date'] ?? json['created_at'] ?? json['updated_at'])
              ?.toString(),
      storeId: _readNullableInt(json['store_id']),
      employeeId: _readNullableInt(json['employee_id']),
      clientId: _readText(json['client_id']),
      clientOrderNumber: _readText(json['client_order_number']),
      details: details is List
          ? details
                .whereType<Map<String, dynamic>>()
                .map(PosOrderItemModel.fromJson)
                .toList(growable: false)
          : const [],
    );
  }

  PosOrder toEntity() {
    return PosOrder(
      id: id,
      orderNumber: orderNumber,
      subtotal: subtotal,
      discount: discount,
      totalAmount: totalAmount,
      paymentMethod: paymentMethod,
      paymentStatus: paymentStatus,
      orderStatus: orderStatus,
      amountPaid: amountPaid,
      changeAmount: changeAmount,
      cashierSessionId: cashierSessionId,
      orderType: orderType,
      tableLabel: tableLabel,
      customerName: customerName,
      createdAt: createdAt,
      details: details.map((item) => item.toEntity()).toList(growable: false),
      localId: clientId,
      clientOrderNumber: clientOrderNumber,
    );
  }
}

class PosOrderItemModel {
  const PosOrderItemModel({
    required this.productId,
    required this.productName,
    required this.quantity,
    required this.unitPrice,
    required this.subtotal,
    required this.modifiers,
    this.notes,
    this.isCustom = false,
  });

  final int productId;
  final String productName;
  final int quantity;
  final double unitPrice;
  final double subtotal;
  final List<PosModifier> modifiers;
  final String? notes;

  /// Whether this is a free-text line with a manual price (tab Manual).
  final bool isCustom;

  factory PosOrderItemModel.fromJson(Map<String, dynamic> json) {
    final product = json['product'];
    final itemType = json['item_type']?.toString() ?? 'menu';
    final productName =
        json['item_name'] ??
        json['product_name'] ??
        json['name'] ??
        (product is Map<String, dynamic> ? product['product_name'] : null) ??
        (product is Map<String, dynamic> ? product['name'] : null);
    return PosOrderItemModel(
      productId: _readInt(
        json['product_id'] ??
            (product is Map<String, dynamic> ? product['id'] : null),
      ),
      productName: productName?.toString() ?? '-',
      quantity: _readQuantity(json['quantity']),
      unitPrice: _readDouble(json['unit_price']),
      subtotal: _readDouble(json['subtotal']),
      modifiers: itemType == 'custom'
          ? const []
          : _readModifiers(json['modifiers']),
      notes: json['notes']?.toString(),
      isCustom: itemType == 'custom',
    );
  }

  PosOrderItem toEntity() {
    return PosOrderItem(
      productId: productId,
      productName: productName,
      quantity: quantity,
      unitPrice: unitPrice,
      subtotal: subtotal,
      notes: notes,
      modifiers: modifiers,
    );
  }
}

List<PosModifier> _readModifiers(Object? value) {
  if (value is! List) return const [];
  return value
      .whereType<Map<String, dynamic>>()
      .map(
        (json) => PosModifier(
          id: _readInt(json['modifier_id'] ?? json['id']),
          name: json['name']?.toString() ?? '-',
          priceDelta: _readDouble(json['price_delta']),
          quantity: _readModifierQuantity(json['quantity']),
          subtotal: _readNullableDouble(json['subtotal']),
          isActive: _readBool(json['is_active'], fallback: true),
        ),
      )
      .where((modifier) => modifier.isActive)
      .toList(growable: false);
}

int _readInt(Object? value) => _readNullableInt(value) ?? 0;

int? _readNullableInt(Object? value) {
  if (value is int) return value;
  return null;
}

int _readQuantity(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return num.tryParse(value)?.toInt() ?? 0;
  throw FormatException('Format quantity order harus integer.', value);
}

double _readDouble(Object? value) {
  return _readNullableDouble(value) ?? 0;
}

double? _readNullableDouble(Object? value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}

int _readModifierQuantity(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return num.tryParse(value)?.toInt() ?? 1;
  return 1;
}

String? _readText(Object? value) {
  final text = value?.toString().trim();
  return text == null || text.isEmpty ? null : text;
}

bool _readBool(Object? value, {required bool fallback}) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) return value == '1' || value.toLowerCase() == 'true';
  return fallback;
}
