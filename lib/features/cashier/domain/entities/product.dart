import 'package:calon_mantoe/features/cashier/domain/entities/pos_modifier.dart';

class Product {
  const Product({
    required this.id,
    required this.initials,
    required this.name,
    required this.price,
    required this.priceAmount,
    this.modifiers = const [],
  });

  final int id;
  final String initials;
  final String name;
  final String price;
  final double priceAmount;
  final List<PosModifier> modifiers;
}
