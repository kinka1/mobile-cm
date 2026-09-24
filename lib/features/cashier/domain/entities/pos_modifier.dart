class PosModifier {
  const PosModifier({
    required this.id,
    required this.name,
    required this.priceDelta,
    this.quantity = 1,
    this.subtotal,
    this.isActive = true,
  });

  final int id;
  final String name;
  final double priceDelta;
  final int quantity;
  final double? subtotal;
  final bool isActive;

  double subtotalForItemQuantity(int itemQuantity) {
    return priceDelta * quantity * itemQuantity;
  }

  bool sameSelection(PosModifier other) {
    return id == other.id && quantity == other.quantity;
  }
}
