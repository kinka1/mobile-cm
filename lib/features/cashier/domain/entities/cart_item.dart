import 'package:calon_mantoe/features/cashier/domain/entities/product.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_modifier.dart';

class CartItem {
  const CartItem({
    required this.product,
    required this.quantity,
    this.id,
    this.type = 'menu',
    this.customName,
    this.unitPrice,
    this.notes,
    this.modifiers = const [],
  });

  factory CartItem.custom({
    required String name,
    required double unitPrice,
    required int quantity,
    int? id,
    String? notes,
  }) {
    return CartItem(
      id: id,
      type: 'custom',
      customName: name,
      unitPrice: unitPrice,
      product: Product(
        id: 0,
        initials: _initialsFromName(name),
        name: name,
        price: _formatRupiah(unitPrice),
        priceAmount: unitPrice,
      ),
      quantity: quantity,
      notes: notes,
    );
  }

  final int? id;
  final String type;
  final Product product;
  final int quantity;
  final String? customName;
  final double? unitPrice;
  final String? notes;
  final List<PosModifier> modifiers;

  bool get isCustom => type == 'custom';

  String get displayName =>
      isCustom ? customName ?? product.name : product.name;

  double get unitPriceAmount =>
      isCustom ? unitPrice ?? product.priceAmount : product.priceAmount;

  String get displayPrice => _formatRupiah(unitPriceAmount);

  double get modifierTotal {
    if (isCustom) return 0;
    return modifiers.fold(
      0,
      (total, modifier) => total + modifier.subtotalForItemQuantity(quantity),
    );
  }

  double get subtotal => unitPriceAmount * quantity + modifierTotal;

  bool sameLineAs(CartItem other) {
    if (type != other.type) return false;
    if (product.id != other.product.id) return false;
    if ((notes ?? '').trim() != (other.notes ?? '').trim()) return false;
    if (isCustom) {
      return (customName ?? '').trim() == (other.customName ?? '').trim() &&
          unitPriceAmount == other.unitPriceAmount;
    }
    if (modifiers.length != other.modifiers.length) return false;

    final sorted = [...modifiers]..sort((a, b) => a.id.compareTo(b.id));
    final otherSorted = [...other.modifiers]
      ..sort((a, b) => a.id.compareTo(b.id));
    for (var i = 0; i < sorted.length; i++) {
      if (!sorted[i].sameSelection(otherSorted[i])) return false;
    }
    return true;
  }

  CartItem copyWith({
    int? id,
    int? quantity,
    String? type,
    String? customName,
    double? unitPrice,
    String? notes,
    List<PosModifier>? modifiers,
    bool clearNotes = false,
  }) {
    return CartItem(
      id: id ?? this.id,
      type: type ?? this.type,
      product: product,
      quantity: quantity ?? this.quantity,
      customName: customName ?? this.customName,
      unitPrice: unitPrice ?? this.unitPrice,
      notes: clearNotes ? null : notes ?? this.notes,
      modifiers: isCustom ? const [] : modifiers ?? this.modifiers,
    );
  }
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
    if (position > 1 && position % 3 == 1) buffer.write('.');
  }
  return 'Rp$buffer';
}
