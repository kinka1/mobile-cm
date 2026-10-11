import 'dart:math';

import 'package:calon_mantoe/core/debug/app_logger.dart';
import 'package:calon_mantoe/core/network/api_exception.dart';
import 'package:calon_mantoe/core/network/network_providers.dart';
import 'package:calon_mantoe/features/auth/application/auth_providers.dart';
import 'package:calon_mantoe/features/cashier/data/repositories/api_cart_repository.dart';
import 'package:calon_mantoe/features/cashier/data/repositories/api_order_repository.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cart_item.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cart_state.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_cart.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_order.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_modifier.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/product.dart';
import 'package:calon_mantoe/features/cashier/domain/repositories/cart_repository.dart';
import 'package:calon_mantoe/features/cashier/domain/repositories/order_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final orderRepositoryProvider = Provider<OrderRepository>((ref) {
  return ApiOrderRepository(ref.watch(apiClientProvider));
});

final cartRepositoryProvider = Provider<CartRepository>((ref) {
  return ApiCartRepository(ref.watch(apiClientProvider));
});

final cartControllerProvider = NotifierProvider<CartController, CartState>(
  CartController.new,
);

final posOrdersProvider = FutureProvider<List<PosOrder>>((ref) {
  final storeId = ref
      .watch(authControllerProvider)
      .when(
        data: (auth) => auth.user?.currentStoreId ?? 1,
        error: (_, _) => 1,
        loading: () => 1,
      );
  return ref.watch(orderRepositoryProvider).getOrders(storeId: storeId);
});

final posOrderDetailProvider = FutureProvider.family<PosOrder, int>((
  ref,
  orderId,
) {
  return ref.watch(orderRepositoryProvider).getOrderDetail(orderId: orderId);
});

class CartController extends Notifier<CartState> {
  static const _checkoutMaxAttempts = 3;
  static const _checkoutRetryDelay = Duration(seconds: 2);

  int? _loadedStoreId;
  bool _hasLocalChanges = false;
  final _deletedItemIds = <int>{};
  String? _checkoutIdempotencyKey;

  @override
  CartState build() => const CartState.empty();

  Future<void> load({bool force = false}) async {
    final storeId = _storeId;
    if (!force && _loadedStoreId == storeId) return;
    state = state.copyWith(isLoading: true);
    final List<PosCart> carts;
    try {
      carts = await ref.read(cartRepositoryProvider).getCarts(storeId: storeId);
    } catch (error) {
      AppLogger.error('CART', 'load carts failed', error);
      state = state.copyWith(isLoading: false);
      rethrow;
    }
    _loadedStoreId = storeId;
    _hasLocalChanges = false;
    _deletedItemIds.clear();
    _checkoutIdempotencyKey = null;
    state = state.copyWith(
      carts: carts,
      clearSelectedCart: true,
      items: const [],
      isLoading: false,
    );
  }

  Future<void> createCart(String name) async {
    _ensureMutable();
    _checkoutIdempotencyKey = null;
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      throw const ApiException('Nama cart wajib diisi.');
    }
    final storeId = _storeId;
    state = state.copyWith(isSaving: true);
    try {
      final cart = await ref
          .read(cartRepositoryProvider)
          .createCart(storeId: storeId, name: trimmedName);
      final carts = [cart, ...state.carts.where((item) => item.id != cart.id)];
      _loadedStoreId = storeId;
      _hasLocalChanges = false;
      _deletedItemIds.clear();
      state = state.copyWith(
        carts: carts,
        selectedCartId: cart.id,
        items: cart.items,
        isSaving: false,
      );
    } catch (error) {
      state = state.copyWith(isSaving: false);
      rethrow;
    }
  }

  Future<void> selectCart(int cartId) async {
    _ensureMutable();
    if (state.selectedCartId == cartId) return;
    _checkoutIdempotencyKey = null;
    final cart = await ref.read(cartRepositoryProvider).getCart(cartId: cartId);
    _hasLocalChanges = false;
    _deletedItemIds.clear();
    state = state.copyWith(
      carts: _upsertCart(state.carts, cart),
      selectedCartId: cart.id,
      items: cart.items,
    );
  }

  Future<void> renameCart(String name) async {
    final cartId = state.selectedCartId;
    final trimmedName = name.trim();
    if (cartId == null) throw const ApiException('Pilih cart terlebih dahulu.');
    if (trimmedName.isEmpty) throw const ApiException('Nama cart wajib diisi.');
    final cart = await ref
        .read(cartRepositoryProvider)
        .updateCart(cartId: cartId, name: trimmedName);
    state = state.copyWith(carts: _upsertCart(state.carts, cart));
  }

  Future<void> deleteSelectedCart() async {
    _ensureMutable();
    _checkoutIdempotencyKey = null;
    final cartId = state.selectedCartId;
    if (cartId == null) return;
    await ref.read(cartRepositoryProvider).deleteCart(cartId: cartId);
    final carts = state.carts.where((cart) => cart.id != cartId).toList();
    final selected = carts.isEmpty ? null : carts.first;
    _hasLocalChanges = false;
    _deletedItemIds.clear();
    state = state.copyWith(
      carts: carts,
      selectedCartId: selected?.id,
      clearSelectedCart: selected == null,
      items: selected?.items ?? const [],
    );
  }

  Future<void> addProduct(
    Product product, {
    List<PosModifier> modifiers = const [],
  }) async {
    _ensureMutable();
    _checkoutIdempotencyKey = null;
    AppLogger.info(
      'CART',
      'add product id=${product.id} name=${product.name} price=${product.priceAmount}',
    );
    final nextItem = CartItem(
      product: product,
      quantity: 1,
      modifiers: modifiers,
    );
    final index = state.items.indexWhere((item) => item.sameLineAs(nextItem));
    if (index == -1) {
      _hasLocalChanges = true;
      state = state.copyWith(items: [...state.items, nextItem]);
      return;
    }

    final nextItems = [...state.items];
    final item = nextItems[index];
    nextItems[index] = item.copyWith(quantity: item.quantity + 1);
    _hasLocalChanges = true;
    state = state.copyWith(items: nextItems);
  }

  Future<void> addCustomItem({
    required String name,
    required double unitPrice,
    String? notes,
  }) async {
    _ensureMutable();
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      throw const ApiException('Deskripsi produk wajib diisi.');
    }
    if (unitPrice <= 0) {
      throw const ApiException('Nominal manual wajib lebih dari 0.');
    }
    _checkoutIdempotencyKey = null;
    final nextItem = CartItem.custom(
      name: trimmedName,
      unitPrice: unitPrice,
      quantity: 1,
      notes: notes,
    );
    final index = state.items.indexWhere((item) => item.sameLineAs(nextItem));
    if (index == -1) {
      _hasLocalChanges = true;
      state = state.copyWith(items: [...state.items, nextItem]);
      return;
    }

    final nextItems = [...state.items];
    final item = nextItems[index];
    nextItems[index] = item.copyWith(quantity: item.quantity + 1);
    _hasLocalChanges = true;
    state = state.copyWith(items: nextItems);
  }

  Future<void> increaseItem(CartItem target) async {
    _ensureMutable();
    final index = state.items.indexWhere((item) => item.sameLineAs(target));
    if (index == -1) return;
    _checkoutIdempotencyKey = null;
    final nextItems = [...state.items];
    final item = nextItems[index];
    nextItems[index] = item.copyWith(quantity: item.quantity + 1);
    _hasLocalChanges = true;
    state = state.copyWith(items: nextItems);
  }

  Future<void> decreaseProduct(int productId) async {
    _ensureMutable();
    AppLogger.info('CART', 'decrease product id=$productId');
    CartItem? target;
    for (final item in state.items) {
      if (item.product.id == productId) {
        target = item;
        break;
      }
    }
    if (target == null) return;
    await decreaseItem(target);
  }

  Future<void> decreaseItem(CartItem target) async {
    _ensureMutable();
    _checkoutIdempotencyKey = null;
    AppLogger.info('CART', 'decrease item product id=${target.product.id}');
    final nextItems = <CartItem>[];
    for (final item in state.items) {
      if (!item.sameLineAs(target)) {
        nextItems.add(item);
      } else if (item.quantity > 1) {
        nextItems.add(item.copyWith(quantity: item.quantity - 1));
      } else if (item.id != null) {
        _deletedItemIds.add(item.id!);
      }
    }
    _hasLocalChanges = true;
    state = state.copyWith(items: nextItems);
  }

  void updateItemNotes(CartItem target, String notes) {
    _ensureMutable();
    _checkoutIdempotencyKey = null;
    final trimmedNotes = notes.trim();
    final updatedItem = target.copyWith(
      notes: trimmedNotes.isEmpty ? null : trimmedNotes,
      clearNotes: trimmedNotes.isEmpty,
    );
    final nextItems = <CartItem>[];
    var merged = false;
    for (final item in state.items) {
      if (item.sameLineAs(target)) {
        continue;
      }
      if (item.sameLineAs(updatedItem)) {
        nextItems.add(item.copyWith(quantity: item.quantity + target.quantity));
        merged = true;
      } else {
        nextItems.add(item);
      }
    }
    if (!merged) nextItems.add(updatedItem);
    _hasLocalChanges = true;
    state = state.copyWith(items: nextItems);
  }

  void updateProductNotes(int productId, String notes) {
    _ensureMutable();
    CartItem? target;
    for (final item in state.items) {
      if (item.product.id == productId) {
        target = item;
        break;
      }
    }
    if (target == null) return;
    updateItemNotes(target, notes);
  }

  Future<void> save({String? name, bool clearAfterSave = true}) async {
    if (state.isEmpty && _deletedItemIds.isEmpty) {
      throw const ApiException('Keranjang masih kosong.');
    }
    if (state.isSaving) return;

    final storeId = _storeId;
    final itemsToSave = List<CartItem>.of(state.items);
    state = state.copyWith(isSaving: true);
    try {
      final repository = ref.read(cartRepositoryProvider);
      var selectedCartId = state.selectedCartId;
      if (selectedCartId == null) {
        final cartName = name?.trim();
        final cart = await repository.createCart(
          storeId: storeId,
          name: cartName == null || cartName.isEmpty
              ? 'Cart ${state.carts.length + 1}'
              : cartName,
        );
        selectedCartId = cart.id;
        state = state.copyWith(
          carts: [cart, ...state.carts],
          selectedCartId: cart.id,
        );
      }

      AppLogger.info(
        'CART',
        'sync cartId=$selectedCartId itemLines=${itemsToSave.length} totalQty=${itemsToSave.fold<int>(0, (total, item) => total + item.quantity)} items=${itemsToSave.map((item) => '${item.type}:${item.displayName}x${item.quantity}').join(',')}',
      );
      final cart = await repository.syncItems(
        cartId: selectedCartId,
        items: itemsToSave,
      );
      AppLogger.info(
        'CART',
        'sync response cartId=${cart.id} itemLines=${cart.items.length} totalQty=${cart.items.fold<int>(0, (total, item) => total + item.quantity)} items=${cart.items.map((item) => '${item.type}:${item.displayName}x${item.quantity}').join(',')}',
      );
      _deletedItemIds.clear();
      _hasLocalChanges = false;
      _loadedStoreId = storeId;
      state = state.copyWith(
        carts: _upsertCart(state.carts, cart),
        selectedCartId: clearAfterSave ? null : cart.id,
        clearSelectedCart: clearAfterSave,
        items: clearAfterSave ? const [] : cart.items,
        isSaving: false,
      );
    } catch (error) {
      AppLogger.error('CART', 'save cart failed', error);
      state = state.copyWith(isSaving: false);
      rethrow;
    }
  }

  Future<void> clear() async {
    _ensureMutable();
    _checkoutIdempotencyKey = null;
    AppLogger.info('CART', 'clear cart items=${state.items.length}');
    final cartId = state.selectedCartId;
    if (cartId != null && state.items.isNotEmpty) {
      await ref.read(cartRepositoryProvider).clearCartItems(cartId: cartId);
    }
    _deletedItemIds.clear();
    _hasLocalChanges = false;
    final carts = state.carts
        .map(
          (cart) => cart.id == cartId ? cart.copyWith(items: const []) : cart,
        )
        .toList(growable: false);
    state = state.copyWith(carts: carts, items: const []);
  }

  void resetLocal() {
    _loadedStoreId = null;
    _deletedItemIds.clear();
    _hasLocalChanges = false;
    _checkoutIdempotencyKey = null;
    state = const CartState.empty();
  }

  Future<PosOrder> checkout({
    String orderType = 'takeaway',
    required String paymentMethod,
    required double amountPaid,
    double discount = 0,
    String? tableLabel,
    String? customerName,
  }) async {
    if (state.isEmpty || state.isCheckingOut) {
      throw const ApiException('Keranjang masih kosong.');
    }

    state = state.copyWith(isCheckingOut: true);
    try {
      final storeId = _storeId;
      if (_hasLocalChanges) {
        final cartName = _checkoutCartName(
          orderType: orderType,
          tableLabel: tableLabel,
          customerName: customerName,
        );
        await save(name: cartName, clearAfterSave: false);
      }
      final cartId = state.selectedCartId;
      if (cartId == null) {
        throw const ApiException('Pilih cart terlebih dahulu.');
      }

      AppLogger.info(
        'CHECKOUT',
        'submit cart checkout storeId=$storeId cartId=$cartId method=$paymentMethod total=${state.totalAmount} discount=$discount paid=$amountPaid items=${state.items.map((item) => '${item.type}:${item.displayName}x${item.quantity}').join(',')}',
      );
      final idempotencyKey = _checkoutIdempotencyKey ??= _newCheckoutKey();
      final order = await _checkoutWithRetry(
        cartId: cartId,
        orderType: orderType,
        paymentMethod: paymentMethod,
        amountPaid: amountPaid,
        discount: discount,
        idempotencyKey: idempotencyKey,
        tableLabel: tableLabel?.trim().isEmpty ?? true
            ? null
            : tableLabel!.trim(),
        customerName: customerName?.trim().isEmpty ?? true
            ? null
            : customerName!.trim(),
      );
      AppLogger.info(
        'CHECKOUT',
        'order response id=${order.id} details=${order.details.length} totalQty=${order.details.fold<int>(0, (total, detail) => total + detail.quantity)} items=${order.details.map((detail) => '${detail.productName}x${detail.quantity}').join(',')}',
      );
      AppLogger.info('CHECKOUT', 'order success, clearing cart');
      _loadedStoreId = storeId;
      final carts = state.carts.where((cart) => cart.id != cartId).toList();
      final selected = carts.isEmpty ? null : carts.first;
      _hasLocalChanges = false;
      _deletedItemIds.clear();
      _checkoutIdempotencyKey = null;
      state = state.copyWith(
        carts: carts,
        selectedCartId: selected?.id,
        clearSelectedCart: selected == null,
        items: selected?.items ?? const [],
        isCheckingOut: false,
      );
      return order;
    } catch (error) {
      AppLogger.error('CHECKOUT', 'order failed', error);
      if (error is ApiException && error.statusCode == 422) {
        _checkoutIdempotencyKey = null;
      }
      state = state.copyWith(isCheckingOut: false);
      rethrow;
    }
  }

  Future<PosOrder> _checkoutWithRetry({
    required int cartId,
    required String orderType,
    required String paymentMethod,
    required double amountPaid,
    required double discount,
    required String idempotencyKey,
    String? tableLabel,
    String? customerName,
  }) async {
    for (var attempt = 1; attempt <= _checkoutMaxAttempts; attempt++) {
      try {
        return await ref
            .read(cartRepositoryProvider)
            .checkout(
              cartId: cartId,
              orderType: orderType,
              paymentMethod: paymentMethod,
              amountPaid: amountPaid,
              discount: discount,
              idempotencyKey: idempotencyKey,
              tableLabel: tableLabel,
              customerName: customerName,
            );
      } on ApiException catch (error) {
        final retryable = error.statusCode == 409 || error.statusCode == null;
        if (!retryable || attempt == _checkoutMaxAttempts) rethrow;
        AppLogger.info(
          'CHECKOUT',
          'retry checkout attempt=${attempt + 1}/$_checkoutMaxAttempts status=${error.statusCode ?? 'network'} key=$idempotencyKey',
        );
        await Future<void>.delayed(_checkoutRetryDelay);
      }
    }
    throw const ApiException('Checkout gagal diproses.');
  }

  String _newCheckoutKey() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    String hex(int value) => value.toRadixString(16).padLeft(2, '0');
    final value = bytes.map(hex).join();
    return '${value.substring(0, 8)}-'
        '${value.substring(8, 12)}-'
        '${value.substring(12, 16)}-'
        '${value.substring(16, 20)}-'
        '${value.substring(20)}';
  }

  Future<PosOrder> checkoutCash() {
    return checkout(paymentMethod: 'cash', amountPaid: state.totalAmount);
  }

  String? _checkoutCartName({
    required String orderType,
    String? tableLabel,
    String? customerName,
  }) {
    final trimmedCustomerName = customerName?.trim();
    if (trimmedCustomerName != null && trimmedCustomerName.isNotEmpty) {
      return trimmedCustomerName;
    }
    final trimmedTableLabel = tableLabel?.trim();
    if (orderType == 'dine_in_cashier' &&
        trimmedTableLabel != null &&
        trimmedTableLabel.isNotEmpty) {
      return trimmedTableLabel;
    }
    return null;
  }

  int get _storeId {
    return ref
        .read(authControllerProvider)
        .when(
          data: (auth) => auth.user?.currentStoreId ?? 1,
          error: (_, _) => 1,
          loading: () => 1,
        );
  }

  void _ensureMutable() {
    if (state.isSaving || state.isCheckingOut) {
      throw const ApiException('Keranjang sedang diproses.');
    }
  }

  List<PosCart> _upsertCart(List<PosCart> carts, PosCart cart) {
    var updated = false;
    final next = carts
        .map((item) {
          if (item.id != cart.id) return item;
          updated = true;
          return cart;
        })
        .toList(growable: true);
    if (!updated) next.insert(0, cart);
    return next;
  }
}
