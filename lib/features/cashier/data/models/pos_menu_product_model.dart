import 'package:calon_mantoe/features/cashier/data/local/local_mappers.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/product.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_modifier.dart';

class PosMenuProductModel {
  const PosMenuProductModel({
    required this.id,
    required this.name,
    required this.price,
    required this.modifiers,
  });

  final int id;
  final String name;
  final double price;
  final List<PosModifier> modifiers;

  factory PosMenuProductModel.fromJson(Map<String, dynamic> json) {
    return PosMenuProductModel(
      id: _readInt(json['id']),
      name: json['product_name']?.toString() ?? '-',
      price: _readDouble(json['selling_price']),
      modifiers: _readModifiers(json['modifiers']),
    );
  }

  Product toEntity() {
    return Product(
      id: id,
      initials: initialsOf(name),
      name: name,
      price: formatRupiah(price),
      priceAmount: price,
      modifiers: modifiers,
    );
  }

  static List<PosModifier> _readModifiers(Object? value) {
    if (value is! List) return const [];
    return value
        .whereType<Map<String, dynamic>>()
        .map(
          (json) => PosModifier(
            id: _readInt(json['id'] ?? json['modifier_id']),
            name: json['name']?.toString() ?? '-',
            priceDelta: _readDouble(json['price_delta']),
            isActive: _readBool(json['is_active'], fallback: true),
          ),
        )
        .where((modifier) => modifier.isActive)
        .toList(growable: false);
  }

  static int _readInt(Object? value) {
    if (value is int) return value;
    if (value is String) return int.tryParse(value) ?? 0;
    return 0;
  }

  static double _readDouble(Object? value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value) ?? 0;
    return 0;
  }

  static bool _readBool(Object? value, {required bool fallback}) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    if (value is String) return value == '1' || value.toLowerCase() == 'true';
    return fallback;
  }
}
