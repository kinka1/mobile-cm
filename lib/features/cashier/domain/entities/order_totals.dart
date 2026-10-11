import 'package:calon_mantoe/features/cashier/domain/entities/cart_item.dart';

/// The money of one order in whole rupiah, computed exactly as the backend
/// checks it (`assertTotals` in the sync guide): unit prices and modifier
/// deltas are rounded first, the discount is rounded before it is clamped,
/// and the total and the change follow from those integers. What the
/// payment screen shows is what is stored and what the server accepts.
class OrderTotals {
  const OrderTotals({
    required this.subtotal,
    required this.discount,
    required this.total,
    this.amountPaid,
    this.changeAmount,
  });

  /// Totals for the payment screen while the cashier types. It never throws;
  /// see [isUnderpaid].
  factory OrderTotals.preview({
    required List<CartItem> items,
    required double discount,
    required String paymentMethod,
    double? amountPaid,
  }) {
    final subtotal = subtotalOf(items);
    final wholeDiscount = discount.round().clamp(0, subtotal);
    final total = subtotal - wholeDiscount;
    if (paymentMethod != 'cash') {
      return OrderTotals(
        subtotal: subtotal,
        discount: wholeDiscount,
        total: total,
      );
    }
    final paid = (amountPaid ?? 0).round();
    return OrderTotals(
      subtotal: subtotal,
      discount: wholeDiscount,
      total: total,
      amountPaid: paid,
      changeAmount: paid - total,
    );
  }

  /// Totals of a payment. Throws [ArgumentError] when cash does not cover
  /// the total.
  factory OrderTotals.compute({
    required List<CartItem> items,
    required double discount,
    required String paymentMethod,
    double? amountPaid,
  }) {
    final totals = OrderTotals.preview(
      items: items,
      discount: discount,
      paymentMethod: paymentMethod,
      amountPaid: amountPaid,
    );
    if (totals.isUnderpaid) throw ArgumentError('Pembayaran kurang');
    return totals;
  }

  /// One item row as the server recomputes it from the payload:
  /// unit price × quantity + Σ(price delta × modifier quantity × quantity).
  static int lineSubtotal(CartItem item) {
    final modifiers = item.isCustom
        ? 0
        : item.modifiers.fold<int>(
            0,
            (sum, modifier) =>
                sum +
                modifier.priceDelta.round() * modifier.quantity * item.quantity,
          );
    return item.unitPriceAmount.round() * item.quantity + modifiers;
  }

  static int subtotalOf(List<CartItem> items) {
    return items.fold<int>(0, (sum, item) => sum + lineSubtotal(item));
  }

  final int subtotal;
  final int discount;
  final int total;

  /// Cash received; null for non-cash payments.
  final int? amountPaid;

  /// Change for cash; negative while the cash does not cover the total.
  final int? changeAmount;

  bool get isUnderpaid => (changeAmount ?? 0) < 0;
}
