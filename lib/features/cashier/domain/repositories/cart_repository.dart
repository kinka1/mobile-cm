import 'package:calon_mantoe/features/cashier/domain/entities/cart_item.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_cart.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_order.dart';

abstract class CartRepository {
  Future<List<PosCart>> getCarts({
    required int storeId,
    String status = 'active',
  });

  Future<PosCart> createCart({required int storeId, required String name});

  Future<PosCart> getCart({required int cartId});

  Future<PosCart> updateCart({required int cartId, required String name});

  Future<void> deleteCart({required int cartId});

  Future<List<CartItem>> addItem({
    required int cartId,
    required int productId,
    required int quantity,
    String? notes,
  });

  Future<List<CartItem>> updateItem({
    required int cartId,
    required int itemId,
    required int quantity,
    String? notes,
  });

  Future<List<CartItem>> deleteItem({required int cartId, required int itemId});

  Future<List<CartItem>> clearCartItems({required int cartId});

  Future<PosCart> syncItems({
    required int cartId,
    required List<CartItem> items,
  });

  Future<PosOrder> checkout({
    required int cartId,
    required String orderType,
    required String paymentMethod,
    required double amountPaid,
    required double discount,
    required String idempotencyKey,
    String? tableLabel,
    String? customerName,
  });
}
