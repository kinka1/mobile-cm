import 'package:calon_mantoe/features/cashier/domain/entities/cart_item.dart';

class PlaceOrderRequest {
  const PlaceOrderRequest({
    required this.storeId,
    required this.employeeId,
    required this.sessionId,
    required this.orderType,
    required this.paymentMethod,
    required this.discount,
    required this.items,
    this.amountPaid,
    this.tableLabel,
    this.customerName,
    this.savedCartId,
  });

  final int storeId;
  final int employeeId;
  final int sessionId;
  final String orderType;
  final String paymentMethod;
  final double discount;
  final List<CartItem> items;
  final double? amountPaid;
  final String? tableLabel;
  final String? customerName;
  final int? savedCartId;
}
