import 'package:calon_mantoe/features/cashier/domain/entities/cart_item.dart';

class CreateCashOrderRequest {
  const CreateCashOrderRequest({
    required this.storeId,
    required this.employeeId,
    required this.amountPaid,
    required this.items,
    required this.paymentMethod,
    this.customerName,
    this.discount = 0,
  });

  final int storeId;
  final int employeeId;
  final double amountPaid;
  final List<CartItem> items;
  final String paymentMethod;
  final String? customerName;
  final double discount;

  Map<String, dynamic> toJson() {
    return {
      'order_type': 'takeaway',
      'store_id': storeId,
      'employee_id': employeeId,
      'customer_name': customerName,
      'payment_method': paymentMethod,
      'amount_paid': amountPaid,
      'discount': discount,
      'items': items
          .map(
            (item) => {
              'product_id': item.product.id,
              'quantity': item.quantity.toInt(),
              'notes': item.notes,
              'modifiers': [
                for (final modifier in item.modifiers)
                  {'modifier_id': modifier.id, 'quantity': modifier.quantity},
              ],
            },
          )
          .toList(growable: false),
    };
  }
}
