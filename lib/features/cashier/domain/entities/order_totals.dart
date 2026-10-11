import 'package:calon_mantoe/features/cashier/domain/entities/cart_item.dart';

class OrderTotals {
  const OrderTotals({
    required this.subtotal,
    required this.discount,
    required this.total,
    this.amountPaid,
    this.changeAmount,
  });

  factory OrderTotals.compute({
    required List<CartItem> items,
    required double discount,
    required String paymentMethod,
    double? amountPaid,
  }) {
    final subtotal = items.fold<double>(0, (sum, item) => sum + item.subtotal);
    final clampedDiscount = discount.clamp(0, subtotal).toDouble();
    final total = subtotal - clampedDiscount;
    if (paymentMethod != 'cash') {
      return OrderTotals(
        subtotal: subtotal,
        discount: clampedDiscount,
        total: total,
      );
    }
    final paid = amountPaid ?? 0;
    if (paid < total) throw ArgumentError('Pembayaran kurang');
    return OrderTotals(
      subtotal: subtotal,
      discount: clampedDiscount,
      total: total,
      amountPaid: paid,
      changeAmount: paid - total,
    );
  }

  final double subtotal;
  final double discount;
  final double total;
  final double? amountPaid;
  final double? changeAmount;
}
