import 'package:calon_mantoe/features/cashier/domain/entities/cart_item.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_cart.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_modifier.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/product.dart';

class PosCartModel {
  const PosCartModel({
    required this.id,
    required this.storeId,
    required this.name,
    required this.status,
    required this.items,
  });

  final int id;
  final int storeId;
  final String name;
  final String status;
  final List<PosCartItemModel> items;

  factory PosCartModel.fromJson(Map<String, dynamic> json) {
    final items = json['items'] ?? json['cart_items'];
    return PosCartModel(
      id: _readInt(json['id']),
      storeId: _readInt(json['store_id']),
      name: json['name']?.toString() ?? 'Cart',
      status: json['status']?.toString() ?? 'active',
      items: items is List
          ? items
                .whereType<Map<String, dynamic>>()
                .map(PosCartItemModel.fromJson)
                .toList(growable: false)
          : const [],
    );
  }

  PosCart toEntity() {
    return PosCart(
      id: id,
      storeId: storeId,
      name: name,
      status: status,
      items: toItems(),
    );
  }

  List<CartItem> toItems() {
    return items.map((item) => item.toEntity()).toList(growable: false);
  }
}

class PosCartItemModel {
  const PosCartItemModel({
    required this.id,
    required this.type,
    required this.productId,
    required this.productName,
    required this.customName,
    required this.quantity,
    required this.unitPrice,
    required this.modifiers,
    this.notes,
  });

  final int id;
  final String type;
  final int productId;
  final String productName;
  final String? customName;
  final int quantity;
  final double unitPrice;
  final List<PosModifier> modifiers;
  final String? notes;

  factory PosCartItemModel.fromJson(Map<String, dynamic> json) {
    final product = json['product'];
    final productJson = product is Map<String, dynamic> ? product : null;
    final productName =
        productJson?['product_name'] ??
        productJson?['name'] ??
        json['item_name'] ??
        json['product_name'] ??
        json['custom_name'];
    final unitPrice =
        json['unit_price'] ?? json['price'] ?? productJson?['selling_price'];
    final type = json['type']?.toString() ?? 'menu';
    return PosCartItemModel(
      id: _readInt(json['id']),
      type: type,
      productId: _readInt(json['product_id'] ?? productJson?['id']),
      productName: productName?.toString() ?? '-',
      customName: json['custom_name']?.toString(),
      quantity: _readQuantity(json['quantity']),
      unitPrice: _readDouble(unitPrice),
      modifiers: type == 'custom'
          ? const []
          : _readModifiers(json['modifiers']),
      notes: json['notes']?.toString(),
    );
  }

  CartItem toEntity() {
    if (type == 'custom') {
      return CartItem.custom(
        id: id,
        name: customName ?? productName,
        unitPrice: unitPrice,
        quantity: quantity,
        notes: notes,
      );
    }
    return CartItem(
      id: id,
      type: 'menu',
      product: Product(
        id: productId,
        initials: _initialsFromName(productName),
        name: productName,
        price: _formatRupiah(unitPrice),
        priceAmount: unitPrice,
      ),
      quantity: quantity,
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

int _readInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? 0;
  return 0;
}

int _readQuantity(Object? value) {
  if (value is int) return value;
  throw FormatException('Format quantity cart harus integer.', value);
}

double _readDouble(Object? value) {
  return _readNullableDouble(value) ?? 0;
}

double? _readNullableDouble(Object? value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value) ?? 0;
  return null;
}

int _readModifierQuantity(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return num.tryParse(value)?.toInt() ?? 1;
  return 1;
}

bool _readBool(Object? value, {required bool fallback}) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) return value == '1' || value.toLowerCase() == 'true';
  return fallback;
}

String _initialsFromName(String name) {
  final words = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((word) => word.isNotEmpty)
      .toList(growable: false);
  if (words.isEmpty) return '--';
  if (words.length == 1) return words.first.substring(0, 1).toUpperCase();
  return '${words[0][0]}${words[1][0]}'.toUpperCase();
}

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
