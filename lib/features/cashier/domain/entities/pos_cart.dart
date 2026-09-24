import 'package:calon_mantoe/features/cashier/domain/entities/cart_item.dart';

class PosCart {
  const PosCart({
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
  final List<CartItem> items;

  int get totalQuantity {
    return items.fold(0, (total, item) => total + item.quantity);
  }

  double get totalAmount {
    return items.fold(0, (total, item) => total + item.subtotal);
  }

  PosCart copyWith({
    int? id,
    int? storeId,
    String? name,
    String? status,
    List<CartItem>? items,
  }) {
    return PosCart(
      id: id ?? this.id,
      storeId: storeId ?? this.storeId,
      name: name ?? this.name,
      status: status ?? this.status,
      items: items ?? this.items,
    );
  }
}
