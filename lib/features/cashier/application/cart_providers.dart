import 'dart:async';

import 'package:calon_mantoe/core/debug/app_logger.dart';
import 'package:calon_mantoe/core/database/database_providers.dart';
import 'package:calon_mantoe/core/network/api_exception.dart';
import 'package:calon_mantoe/features/auth/application/auth_providers.dart';
import 'package:calon_mantoe/features/cashier/application/cashier_session_providers.dart';
import 'package:calon_mantoe/features/cashier/application/sync_refresh.dart';
import 'package:calon_mantoe/features/cashier/data/local/local_cart_repository.dart';
import 'package:calon_mantoe/features/cashier/data/local/local_order_repository.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cart_item.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cart_state.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_cart.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/place_order_request.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_order.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_modifier.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/product.dart';
import 'package:calon_mantoe/features/cashier/domain/repositories/cart_repository.dart';
import 'package:calon_mantoe/features/cashier/domain/repositories/order_repository.dart';
import 'package:calon_mantoe/features/sync/application/sync_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final orderRepositoryProvider = Provider<OrderRepository>((ref) {
  return LocalOrderRepository(
    ref.watch(localDatabaseProvider),
    ref.watch(clockProvider),
  );
});

final cartRepositoryProvider = Provider<CartRepository>((ref) {
  return LocalCartRepository(
    ref.watch(localDatabaseProvider),
    ref.watch(clockProvider),
  );
});

final cartControllerProvider = NotifierProvider<CartController, CartState>(
  CartController.new,
);

final posOrdersProvider = FutureProvider<List<PosOrder>>((ref) {
  watchSyncedData(ref);
  final storeId = ref
      .watch(authControllerProvider)
      .when(
        data: (auth) => auth.user?.currentStoreId ?? 1,
        error: (_, _) => 1,
        loading: () => 1,
      );
  return ref.watch(orderRepositoryProvider).getOrders(storeId: storeId);
});

/// What the cashier typed in the Riwayat search field. It resets when
/// Riwayat closes.
final orderSearchQueryProvider =
    NotifierProvider.autoDispose<OrderSearchQueryController, String>(
      OrderSearchQueryController.new,
    );

class OrderSearchQueryController extends Notifier<String> {
  @override
  String build() => '';

  void set(String query) => state = query;
}

/// Whether [order] matches the Riwayat search [query]: its order number,
/// its temporary receipt number or its customer name contains it, ignoring
/// case. An empty query matches everything.
bool matchesOrderSearch(PosOrder order, String query) {
  final needle = query.trim().toLowerCase();
  if (needle.isEmpty) return true;
  return [
    order.orderNumber,
    order.clientOrderNumber,
    order.customerName,
  ].any((field) => field != null && field.toLowerCase().contains(needle));
}

/// The Riwayat list: [posOrdersProvider] filtered by
/// [orderSearchQueryProvider].
final filteredPosOrdersProvider =
    Provider.autoDispose<AsyncValue<List<PosOrder>>>((ref) {
      final query = ref.watch(orderSearchQueryProvider);
      return ref
          .watch(posOrdersProvider)
          .whenData(
            (orders) => orders
                .where((order) => matchesOrderSearch(order, query))
                .toList(growable: false),
          );
    });

final posOrderDetailProvider = FutureProvider.family<PosOrder, int>((
  ref,
  orderId,
) {
  watchSyncedData(ref);
  return ref.watch(orderRepositoryProvider).getOrderDetail(orderId: orderId);
});

class CartController extends Notifier<CartState> {
  int? _loadedStoreId;
  final _deletedItemIds = <int>{};

  @override
  CartState build() => const CartState.empty();

  /// Loads the saved carts of the current store. Reloading the same store
  /// (opening Keranjang, pull to refresh) keeps the order being built, and
  /// its cart while that cart still exists.
  Future<void> load({bool force = false}) async {
    final storeId = _storeId;
    if (!force && _loadedStoreId == storeId) return;
    final sameStore = _loadedStoreId == storeId;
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
    final selectedId = state.selectedCartId;
    final keepsCart = sameStore && carts.any((cart) => cart.id == selectedId);
    if (!keepsCart) _deletedItemIds.clear();
    state = state.copyWith(
      carts: carts,
      clearSelectedCart: !keepsCart,
      items: sameStore ? null : const [],
      isLoading: false,
    );
  }

  Future<void> createCart(String name) async {
    _ensureMutable();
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
    final cart = await ref.read(cartRepositoryProvider).getCart(cartId: cartId);
    _deletedItemIds.clear();
    state = state.copyWith(
      carts: [
        for (final item in state.carts)
          if (item.id == cart.id) cart else item,
      ],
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
    final cartId = state.selectedCartId;
    if (cartId == null) return;
    await ref.read(cartRepositoryProvider).deleteCart(cartId: cartId);
    final carts = state.carts.where((cart) => cart.id != cartId).toList();
    final selected = carts.isEmpty ? null : carts.first;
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
      state = state.copyWith(items: [...state.items, nextItem]);
      return;
    }

    final nextItems = [...state.items];
    final item = nextItems[index];
    nextItems[index] = item.copyWith(quantity: item.quantity + 1);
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
    final nextItem = CartItem.custom(
      name: trimmedName,
      unitPrice: unitPrice,
      quantity: 1,
      notes: notes,
    );
    final index = state.items.indexWhere((item) => item.sameLineAs(nextItem));
    if (index == -1) {
      state = state.copyWith(items: [...state.items, nextItem]);
      return;
    }

    final nextItems = [...state.items];
    final item = nextItems[index];
    nextItems[index] = item.copyWith(quantity: item.quantity + 1);
    state = state.copyWith(items: nextItems);
  }

  Future<void> increaseItem(CartItem target) async {
    _ensureMutable();
    final index = state.items.indexWhere((item) => item.sameLineAs(target));
    if (index == -1) return;
    final nextItems = [...state.items];
    final item = nextItems[index];
    nextItems[index] = item.copyWith(quantity: item.quantity + 1);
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
    state = state.copyWith(items: nextItems);
  }

  void updateItemNotes(CartItem target, String notes) {
    _ensureMutable();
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
    AppLogger.info('CART', 'clear cart items=${state.items.length}');
    final cartId = state.selectedCartId;
    final touchesStoredCart = cartId != null && state.items.isNotEmpty;
    if (touchesStoredCart) {
      await ref.read(cartRepositoryProvider).clearCartItems(cartId: cartId);
    }
    _deletedItemIds.clear();
    var carts = state.carts
        .map(
          (cart) => cart.id == cartId ? cart.copyWith(items: const []) : cart,
        )
        .toList(growable: false);
    if (touchesStoredCart) {
      final cleared = carts.firstWhere((cart) => cart.id == cartId);
      carts = _upsertCart(carts, cleared);
    }
    state = state.copyWith(carts: carts, items: const []);
  }

  void resetLocal() {
    _loadedStoreId = null;
    _deletedItemIds.clear();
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
    final storeId = _storeId;
    final cartId = state.selectedCartId;
    final int sessionId;
    final PosOrder order;
    try {
      final session = ref.read(currentCashierSessionProvider).value;
      final employeeId = ref
          .read(authControllerProvider)
          .value
          ?.user
          ?.employeeId;
      if (session == null) {
        throw const ApiException('Buka kasir terlebih dahulu di Rekap Kas.');
      }
      if (employeeId == null) {
        throw const ApiException('Akun ini belum terhubung dengan karyawan.');
      }
      sessionId = session.id;

      AppLogger.info(
        'CHECKOUT',
        'place order storeId=$storeId cartId=$cartId method=$paymentMethod total=${state.totalAmount} discount=$discount paid=$amountPaid items=${state.items.map((item) => '${item.type}:${item.displayName}x${item.quantity}').join(',')}',
      );
      order = await ref
          .read(orderRepositoryProvider)
          .placeOrder(
            PlaceOrderRequest(
              storeId: storeId,
              employeeId: employeeId,
              sessionId: sessionId,
              orderType: orderType,
              paymentMethod: paymentMethod,
              discount: discount,
              amountPaid: paymentMethod == 'cash' ? amountPaid : null,
              items: List<CartItem>.of(state.items),
              tableLabel: tableLabel,
              customerName: customerName,
              savedCartId: cartId,
            ),
          );
    } catch (error) {
      AppLogger.error('CHECKOUT', 'order failed', error);
      state = state.copyWith(isCheckingOut: false);
      rethrow;
    }

    // The order is committed and queued: nothing below may report failure.
    AppLogger.info('CHECKOUT', 'order saved id=${order.id}, clearing cart');
    _loadedStoreId = storeId;
    _deletedItemIds.clear();
    state = state.copyWith(
      carts: state.carts.where((cart) => cart.id != cartId).toList(),
      clearSelectedCart: true,
      items: const [],
      isCheckingOut: false,
    );
    ref.invalidate(posOrdersProvider);
    ref.invalidate(cashierSessionSummaryProvider(sessionId));
    ref.invalidate(cashierSessionOrdersProvider(sessionId));
    ref.invalidate(cashierSessionPrintSummaryProvider(sessionId));
    unawaited(ref.read(syncControllerProvider.notifier).nudge());
    return order;
  }

  Future<PosOrder> checkoutCash() {
    return checkout(paymentMethod: 'cash', amountPaid: state.totalAmount);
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

  /// Puts [cart] first, like a reload that lists carts by `updated_at` desc.
  List<PosCart> _upsertCart(List<PosCart> carts, PosCart cart) {
    return [cart, ...carts.where((item) => item.id != cart.id)];
  }
}
