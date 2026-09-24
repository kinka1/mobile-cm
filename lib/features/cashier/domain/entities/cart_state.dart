import 'package:calon_mantoe/features/cashier/domain/entities/cart_item.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_cart.dart';

class CartState {
  const CartState({
    required this.items,
    required this.carts,
    this.selectedCartId,
    this.isCheckingOut = false,
    this.isSaving = false,
    this.isLoading = false,
  });

  const CartState.empty()
    : items = const [],
      carts = const [],
      selectedCartId = null,
      isCheckingOut = false,
      isSaving = false,
      isLoading = false;

  final List<CartItem> items;
  final List<PosCart> carts;
  final int? selectedCartId;
  final bool isCheckingOut;
  final bool isSaving;
  final bool isLoading;

  PosCart? get selectedCart {
    for (final cart in carts) {
      if (cart.id == selectedCartId) return cart;
    }
    return null;
  }

  int get totalQuantity {
    return items.fold(0, (total, item) => total + item.quantity);
  }

  double get totalAmount {
    return items.fold(0, (total, item) => total + item.subtotal);
  }

  bool get isEmpty => items.isEmpty;

  CartState copyWith({
    List<CartItem>? items,
    List<PosCart>? carts,
    int? selectedCartId,
    bool clearSelectedCart = false,
    bool? isCheckingOut,
    bool? isSaving,
    bool? isLoading,
  }) {
    return CartState(
      items: items ?? this.items,
      carts: carts ?? this.carts,
      selectedCartId: clearSelectedCart
          ? null
          : selectedCartId ?? this.selectedCartId,
      isCheckingOut: isCheckingOut ?? this.isCheckingOut,
      isSaving: isSaving ?? this.isSaving,
      isLoading: isLoading ?? this.isLoading,
    );
  }
}
