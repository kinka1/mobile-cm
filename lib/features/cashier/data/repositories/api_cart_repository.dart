import 'package:calon_mantoe/core/network/api_client.dart';
import 'package:calon_mantoe/core/network/api_response.dart';
import 'package:calon_mantoe/features/cashier/data/models/pos_cart_model.dart';
import 'package:calon_mantoe/features/cashier/data/models/pos_order_model.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cart_item.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_cart.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_order.dart';
import 'package:calon_mantoe/features/cashier/domain/repositories/cart_repository.dart';

class ApiCartRepository implements CartRepository {
  const ApiCartRepository(this._apiClient);

  final ApiClient _apiClient;

  @override
  Future<List<PosCart>> getCarts({
    required int storeId,
    String status = 'active',
  }) async {
    final responseJson = await _apiClient.getJson(
      '/pos/carts',
      queryParameters: {'store_id': storeId, 'status': status},
    );
    final response = ApiResponse.fromJson(responseJson, _cartsFromData);
    return response.data ?? const [];
  }

  @override
  Future<PosCart> createCart({
    required int storeId,
    required String name,
  }) async {
    final responseJson = await _apiClient.postJson(
      '/pos/carts',
      body: {'store_id': storeId, 'name': name},
    );
    return _cartFromResponse(responseJson);
  }

  @override
  Future<PosCart> getCart({required int cartId}) async {
    final responseJson = await _apiClient.getJson('/pos/carts/$cartId');
    return _cartFromResponse(responseJson);
  }

  @override
  Future<PosCart> updateCart({
    required int cartId,
    required String name,
  }) async {
    final responseJson = await _apiClient.patchJson(
      '/pos/carts/$cartId',
      body: {'name': name},
    );
    return _cartFromResponse(responseJson);
  }

  @override
  Future<void> deleteCart({required int cartId}) async {
    await _apiClient.deleteJson('/pos/carts/$cartId');
  }

  @override
  Future<List<CartItem>> addItem({
    required int cartId,
    required int productId,
    required int quantity,
    String? notes,
  }) async {
    final normalizedNotes = _normalizeNotes(notes);
    await _apiClient.postJson(
      '/pos/carts/$cartId/items',
      body: {
        'product_id': productId,
        'quantity': quantity.toInt(),
        'notes': normalizedNotes,
      },
    );
    return getCart(cartId: cartId).then((cart) => cart.items);
  }

  @override
  Future<List<CartItem>> updateItem({
    required int cartId,
    required int itemId,
    required int quantity,
    String? notes,
  }) async {
    final normalizedNotes = _normalizeNotes(notes);
    await _apiClient.patchJson(
      '/pos/carts/$cartId/items/$itemId',
      body: {'quantity': quantity.toInt(), 'notes': normalizedNotes},
    );
    return getCart(cartId: cartId).then((cart) => cart.items);
  }

  @override
  Future<List<CartItem>> deleteItem({
    required int cartId,
    required int itemId,
  }) async {
    await _apiClient.deleteJson('/pos/carts/$cartId/items/$itemId');
    return getCart(cartId: cartId).then((cart) => cart.items);
  }

  @override
  Future<List<CartItem>> clearCartItems({required int cartId}) async {
    await _apiClient.deleteJson('/pos/carts/$cartId/items');
    return getCart(cartId: cartId).then((cart) => cart.items);
  }

  @override
  Future<PosCart> syncItems({
    required int cartId,
    required List<CartItem> items,
  }) async {
    final responseJson = await _apiClient.putJson(
      '/pos/carts/$cartId/items',
      body: {
        'items': [
          for (final item in items)
            item.isCustom
                ? {
                    'type': 'custom',
                    'custom_name': item.displayName,
                    'unit_price': item.unitPriceAmount,
                    'quantity': item.quantity.toInt(),
                    'notes': _normalizeNotes(item.notes),
                  }
                : {
                    'type': 'menu',
                    'product_id': item.product.id,
                    'quantity': item.quantity.toInt(),
                    'notes': _normalizeNotes(item.notes),
                    'modifiers': [
                      for (final modifier in item.modifiers)
                        {
                          'modifier_id': modifier.id,
                          'quantity': modifier.quantity,
                        },
                    ],
                  },
        ],
      },
    );
    return _cartFromResponse(responseJson);
  }

  @override
  Future<PosOrder> checkout({
    required int cartId,
    required String orderType,
    required String paymentMethod,
    required double amountPaid,
    required double discount,
    required String idempotencyKey,
    String? tableLabel,
    String? customerName,
  }) async {
    final body = <String, dynamic>{
      'order_type': orderType,
      'payment_method': paymentMethod,
      'discount': discount,
      'idempotency_key': idempotencyKey,
    };
    if (paymentMethod == 'cash') body['amount_paid'] = amountPaid;
    if (tableLabel?.isNotEmpty ?? false) body['table_label'] = tableLabel;
    if (customerName?.isNotEmpty ?? false) body['customer_name'] = customerName;

    final responseJson = await _apiClient.postJson(
      '/pos/carts/$cartId/checkout',
      body: body,
    );
    final response = ApiResponse.fromJson(
      responseJson,
      (data) => PosOrderModel.fromJson(_orderMap(data)),
    );
    return response.data!.toEntity();
  }

  PosCart _cartFromResponse(Map<String, dynamic> responseJson) {
    final response = ApiResponse.fromJson(
      responseJson,
      (data) => PosCartModel.fromJson(_cartMap(data)),
    );
    return response.data!.toEntity();
  }

  List<PosCart> _cartsFromData(Object? data) {
    Object? source = data;
    if (source is Map<String, dynamic>) {
      source = source['data'] ?? source['carts'] ?? source['items'];
    }
    if (source is! List) return const [];
    return source
        .whereType<Map<String, dynamic>>()
        .map((json) => PosCartModel.fromJson(json).toEntity())
        .toList(growable: false);
  }

  Map<String, dynamic> _cartMap(Object? data) {
    if (data is Map<String, dynamic>) {
      final cart = data['cart'];
      if (cart is Map<String, dynamic>) return cart;
      return data;
    }
    return const {};
  }

  Map<String, dynamic> _orderMap(Object? data) {
    if (data is Map<String, dynamic>) {
      final order = data['order'] ?? data['cashier_order'];
      if (order is Map<String, dynamic>) return order;
      return data;
    }
    return const {};
  }

  String? _normalizeNotes(String? notes) {
    final text = notes?.trim();
    if (text == null || text.isEmpty) return null;
    return text;
  }
}
