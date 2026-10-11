import 'dart:convert';
import 'dart:typed_data';

import 'package:calon_mantoe/app/app.dart';
import 'package:calon_mantoe/core/network/api_client.dart';
import 'package:calon_mantoe/core/network/api_exception.dart';
import 'package:calon_mantoe/core/network/network_providers.dart';
import 'package:calon_mantoe/core/storage/storage_providers.dart';
import 'package:calon_mantoe/core/storage/token_storage.dart';
import 'package:calon_mantoe/features/attendance/application/attendance_providers.dart';
import 'package:calon_mantoe/features/attendance/domain/entities/attendance.dart';
import 'package:calon_mantoe/features/attendance/domain/repositories/attendance_repository.dart';
import 'package:calon_mantoe/features/auth/application/auth_providers.dart';
import 'package:calon_mantoe/features/auth/domain/entities/auth_state.dart';
import 'package:calon_mantoe/features/auth/domain/entities/auth_store.dart';
import 'package:calon_mantoe/features/auth/domain/entities/auth_user.dart';
import 'package:calon_mantoe/features/auth/domain/entities/login_result.dart';
import 'package:calon_mantoe/features/auth/domain/repositories/auth_repository.dart';
import 'package:calon_mantoe/features/cashier/application/cart_providers.dart';
import 'package:calon_mantoe/features/cashier/application/cashier_session_providers.dart';
import 'package:calon_mantoe/features/cashier/application/menu_cache_refresher.dart';
import 'package:calon_mantoe/features/cashier/application/menu_providers.dart';
import 'package:calon_mantoe/features/cashier/application/printer_providers.dart';
import 'package:calon_mantoe/features/cashier/data/models/pos_menu_product_model.dart';
import 'package:calon_mantoe/features/cashier/data/repositories/api_cart_repository.dart';
import 'package:calon_mantoe/features/cashier/data/repositories/api_menu_repository.dart';
import 'package:calon_mantoe/features/cashier/data/models/create_cash_order_request.dart';
import 'package:calon_mantoe/features/cashier/data/models/pos_cart_model.dart';
import 'package:calon_mantoe/features/cashier/data/models/pos_order_model.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cart_item.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cash_movement.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cashier_session.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cashier_session_print_summary.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cashier_session_summary.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_cart.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_modifier.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_order.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/printer_connection.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/product.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/product_category.dart';
import 'package:calon_mantoe/features/cashier/domain/repositories/cart_repository.dart';
import 'package:calon_mantoe/features/cashier/domain/repositories/cashier_session_repository.dart';
import 'package:calon_mantoe/features/cashier/domain/repositories/menu_repository.dart';
import 'package:calon_mantoe/features/cashier/domain/repositories/order_repository.dart';
import 'package:calon_mantoe/features/products/application/menu_product_providers.dart';
import 'package:calon_mantoe/features/products/data/repositories/api_menu_product_repository.dart';
import 'package:calon_mantoe/features/products/domain/entities/menu_product.dart';
import 'package:calon_mantoe/features/products/domain/repositories/menu_product_repository.dart';
import 'package:calon_mantoe/features/stock/application/stock_providers.dart';
import 'package:calon_mantoe/features/stock/domain/entities/stock_item.dart';
import 'package:calon_mantoe/features/stock/domain/entities/stock_transaction.dart';
import 'package:calon_mantoe/features/stock/domain/repositories/stock_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('cash order request sends integer quantity', () {
    final request = CreateCashOrderRequest(
      storeId: 1,
      employeeId: 3,
      amountPaid: 22000,
      paymentMethod: 'cash',
      items: [CartItem(product: _fakeProducts.first, quantity: 2)],
    );

    final items = request.toJson()['items'] as List<Object?>;
    final item = items.single as Map<String, dynamic>;

    expect(item['quantity'], 2);
    expect(item['quantity'], isA<int>());
  });

  test('cart item update sends null notes when empty', () async {
    dotenv.loadFromString(envString: 'API_BASE_URL=https://api.test');
    final dio = Dio(BaseOptions(baseUrl: 'https://api.test'));
    Map<String, dynamic>? patchBody;
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          if (options.method == 'PATCH' &&
              options.path == '/pos/carts/12/items/34') {
            patchBody = Map<String, dynamic>.from(options.data as Map);
            handler.resolve(
              Response<Map<String, dynamic>>(
                requestOptions: options,
                statusCode: 200,
                data: _cartApiResponse(notes: null),
              ),
            );
            return;
          }
          if (options.method == 'GET' && options.path == '/pos/carts/12') {
            handler.resolve(
              Response<Map<String, dynamic>>(
                requestOptions: options,
                statusCode: 200,
                data: _cartApiResponse(notes: null),
              ),
            );
            return;
          }
          handler.reject(DioException(requestOptions: options));
        },
      ),
    );

    final repository = ApiCartRepository(ApiClient(dio: dio));
    await repository.updateItem(
      cartId: 12,
      itemId: 34,
      quantity: 2,
      notes: '   ',
    );

    expect(patchBody, {'quantity': 2, 'notes': null});
    expect(patchBody?['quantity'], isA<int>());
  });

  test('cart sync sends final items with put request', () async {
    dotenv.loadFromString(envString: 'API_BASE_URL=https://api.test');
    final dio = Dio(BaseOptions(baseUrl: 'https://api.test'));
    Map<String, dynamic>? putBody;
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          if (options.method == 'PUT' &&
              options.path == '/pos/carts/12/items') {
            putBody = Map<String, dynamic>.from(options.data as Map);
            handler.resolve(
              Response<Map<String, dynamic>>(
                requestOptions: options,
                statusCode: 200,
                data: _cartApiResponse(notes: null),
              ),
            );
            return;
          }
          handler.reject(DioException(requestOptions: options));
        },
      ),
    );

    final repository = ApiCartRepository(ApiClient(dio: dio));
    await repository.syncItems(
      cartId: 12,
      items: [
        CartItem(product: _fakeProducts.first, quantity: 2, notes: '   '),
      ],
    );

    expect(putBody, {
      'items': [
        {
          'type': 'menu',
          'product_id': 1,
          'quantity': 2,
          'notes': null,
          'modifiers': [],
        },
      ],
    });
  });

  test('menu response maps product modifiers', () {
    final product = PosMenuProductModel.fromJson({
      'id': 50,
      'product_name': 'Americano',
      'selling_price': '16000.00',
      'modifiers': [
        {
          'id': 1,
          'name': 'Upsize',
          'price_delta': '3000.00',
          'is_active': true,
        },
      ],
    }).toEntity();

    expect(product.modifiers.single.name, 'Upsize');
    expect(product.modifiers.single.priceDelta, 3000);
  });

  test('cart item subtotal includes modifier price per quantity', () {
    final item = CartItem(
      product: _fakeProducts.first,
      quantity: 2,
      modifiers: const [PosModifier(id: 1, name: 'Upsize', priceDelta: 3000)],
    );

    expect(item.subtotal, 28000);
  });

  test('cart sync sends item modifiers', () async {
    dotenv.loadFromString(envString: 'API_BASE_URL=https://api.test');
    final dio = Dio(BaseOptions(baseUrl: 'https://api.test'));
    Map<String, dynamic>? putBody;
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          if (options.method == 'PUT' &&
              options.path == '/pos/carts/12/items') {
            putBody = Map<String, dynamic>.from(options.data as Map);
            handler.resolve(
              Response<Map<String, dynamic>>(
                requestOptions: options,
                statusCode: 200,
                data: _cartApiResponse(notes: null),
              ),
            );
            return;
          }
          handler.reject(DioException(requestOptions: options));
        },
      ),
    );

    final repository = ApiCartRepository(ApiClient(dio: dio));
    await repository.syncItems(
      cartId: 12,
      items: [
        CartItem(
          product: _fakeProducts.first,
          quantity: 2,
          modifiers: const [
            PosModifier(id: 1, name: 'Upsize', priceDelta: 3000),
          ],
        ),
      ],
    );

    expect(putBody, {
      'items': [
        {
          'type': 'menu',
          'product_id': 1,
          'quantity': 2,
          'notes': null,
          'modifiers': [
            {'modifier_id': 1, 'quantity': 1},
          ],
        },
      ],
    });
  });

  test('cart sync sends custom items without product or modifiers', () async {
    dotenv.loadFromString(envString: 'API_BASE_URL=https://api.test');
    final dio = Dio(BaseOptions(baseUrl: 'https://api.test'));
    Map<String, dynamic>? putBody;
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          if (options.method == 'PUT' &&
              options.path == '/pos/carts/12/items') {
            putBody = Map<String, dynamic>.from(options.data as Map);
            handler.resolve(
              Response<Map<String, dynamic>>(
                requestOptions: options,
                statusCode: 200,
                data: _customCartApiResponse(),
              ),
            );
            return;
          }
          handler.reject(DioException(requestOptions: options));
        },
      ),
    );

    final repository = ApiCartRepository(ApiClient(dio: dio));
    final cart = await repository.syncItems(
      cartId: 12,
      items: [
        CartItem.custom(
          name: 'Menu custom',
          unitPrice: 25000,
          quantity: 1,
          notes: 'Pesanan manual kasir',
        ),
      ],
    );

    expect(putBody, {
      'items': [
        {
          'type': 'custom',
          'custom_name': 'Menu custom',
          'unit_price': 25000,
          'quantity': 1,
          'notes': 'Pesanan manual kasir',
        },
      ],
    });
    expect(cart.items.single.isCustom, true);
    expect(cart.items.single.displayName, 'Menu custom');
  });

  test('cart checkout sends idempotency key', () async {
    dotenv.loadFromString(envString: 'API_BASE_URL=https://api.test');
    final dio = Dio(BaseOptions(baseUrl: 'https://api.test'));
    Map<String, dynamic>? postBody;
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          if (options.method == 'POST' &&
              options.path == '/pos/carts/12/checkout') {
            postBody = Map<String, dynamic>.from(options.data as Map);
            handler.resolve(
              Response<Map<String, dynamic>>(
                requestOptions: options,
                statusCode: 201,
                data: _orderApiResponse(),
              ),
            );
            return;
          }
          handler.reject(DioException(requestOptions: options));
        },
      ),
    );

    final repository = ApiCartRepository(ApiClient(dio: dio));
    await repository.checkout(
      cartId: 12,
      orderType: 'take_away',
      paymentMethod: 'cash',
      amountPaid: 22000,
      discount: 0,
      idempotencyKey: 'checkout-key-1',
    );

    expect(postBody?['idempotency_key'], 'checkout-key-1');
    expect(postBody?['amount_paid'], 22000);
  });

  test('menu product create sends menu defaults and generated sku', () async {
    dotenv.loadFromString(envString: 'API_BASE_URL=https://api.test');
    final dio = Dio(BaseOptions(baseUrl: 'https://api.test'));
    Map<String, dynamic>? postBody;
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          if (options.method == 'POST' && options.path == '/products') {
            postBody = Map<String, dynamic>.from(options.data as Map);
            handler.resolve(
              Response<Map<String, dynamic>>(
                requestOptions: options,
                statusCode: 201,
                data: _productApiResponse(),
              ),
            );
            return;
          }
          handler.reject(DioException(requestOptions: options));
        },
      ),
    );

    final repository = ApiMenuProductRepository(ApiClient(dio: dio));
    await repository.createProduct(
      storeId: 3,
      productName: 'Americano',
      sku: 'CM-AMERICANO-12345678',
      categoryId: 2,
      sellingPrice: 16000,
    );

    expect(postBody?['store_id'], 3);
    expect(postBody?['sku'], 'CM-AMERICANO-12345678');
    expect(postBody?['product_type'], 'menu');
    expect(postBody?['unit_of_measure'], 'pcs');
    expect(postBody?['current_stock'], 1000000);
    expect(postBody?['minimum_stock'], 0);
    expect(postBody?['cost_price'], 0);
  });

  test('menu product update sends menu type without sku', () async {
    dotenv.loadFromString(envString: 'API_BASE_URL=https://api.test');
    final dio = Dio(BaseOptions(baseUrl: 'https://api.test'));
    Map<String, dynamic>? putBody;
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          if (options.method == 'PUT' && options.path == '/products/50') {
            putBody = Map<String, dynamic>.from(options.data as Map);
            handler.resolve(
              Response<Map<String, dynamic>>(
                requestOptions: options,
                statusCode: 200,
                data: _productApiResponse(name: 'Americano Large'),
              ),
            );
            return;
          }
          handler.reject(DioException(requestOptions: options));
        },
      ),
    );

    final repository = ApiMenuProductRepository(ApiClient(dio: dio));
    await repository.updateProduct(
      productId: 50,
      storeId: 3,
      productName: 'Americano Large',
      categoryId: 2,
      sellingPrice: 19000,
      isActive: true,
    );

    expect(putBody?['store_id'], 3);
    expect(putBody?['product_type'], 'menu');
    expect(putBody?['current_stock'], 1000000);
    expect(putBody?.containsKey('sku'), false);
  });

  test('categories parse paginated and plain list responses', () async {
    dotenv.loadFromString(envString: 'API_BASE_URL=https://api.test');

    Dio dioReturning(Object? categoryData) {
      final dio = Dio(BaseOptions(baseUrl: 'https://api.test'));
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            if (options.method == 'GET' && options.path == '/categories') {
              handler.resolve(
                Response<Map<String, dynamic>>(
                  requestOptions: options,
                  statusCode: 200,
                  data: {
                    'status': 'sukses',
                    'message': 'ok',
                    'data': categoryData,
                  },
                ),
              );
              return;
            }
            handler.reject(DioException(requestOptions: options));
          },
        ),
      );
      return dio;
    }

    const category = {
      'id': 5,
      'store_id': 3,
      'category_name': 'Signature Series',
      'description': null,
    };

    final paginated = await ApiMenuRepository(
      ApiClient(
        dio: dioReturning({
          'current_page': 1,
          'last_page': 1,
          'per_page': 15,
          'total': 1,
          'data': [category],
        }),
      ),
    ).getCategories(storeId: 3);

    final plain = await ApiMenuRepository(
      ApiClient(dio: dioReturning([category])),
    ).getCategories(storeId: 3);

    expect(paginated.single.id, 5);
    expect(paginated.single.name, 'Signature Series');
    expect(plain.single.name, 'Signature Series');
  });

  test(
    'deleted menu products filter store and restore hits endpoint',
    () async {
      dotenv.loadFromString(envString: 'API_BASE_URL=https://api.test');
      final dio = Dio(BaseOptions(baseUrl: 'https://api.test'));
      Map<String, dynamic>? deletedQuery;
      var restoreCalled = false;
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            if (options.method == 'GET' &&
                options.path == '/products/deleted') {
              deletedQuery = Map<String, dynamic>.from(options.queryParameters);
              handler.resolve(
                Response<Map<String, dynamic>>(
                  requestOptions: options,
                  statusCode: 200,
                  data: {
                    'status': 'sukses',
                    'message': 'ok',
                    'data': {
                      'current_page': 1,
                      'last_page': 1,
                      'per_page': 15,
                      'total': 2,
                      'data': [
                        {
                          'id': 50,
                          'store_id': 3,
                          'product_name': 'Americano',
                          'sku': 'CM-AMERICANO',
                          'deleted_at': '2026-08-25T10:00:00.000000Z',
                        },
                        {
                          'id': 51,
                          'store_id': 9,
                          'product_name': 'Produk Store Lain',
                          'sku': 'CM-LAIN',
                          'deleted_at': '2026-08-25T10:00:00.000000Z',
                        },
                      ],
                    },
                  },
                ),
              );
              return;
            }
            if (options.method == 'POST' &&
                options.path == '/products/50/restore') {
              restoreCalled = true;
              handler.resolve(
                Response<Map<String, dynamic>>(
                  requestOptions: options,
                  statusCode: 200,
                  data: {
                    'status': 'sukses',
                    'message': 'restored',
                    'data': null,
                  },
                ),
              );
              return;
            }
            handler.reject(DioException(requestOptions: options));
          },
        ),
      );

      final repository = ApiMenuProductRepository(ApiClient(dio: dio));
      final result = await repository.getDeletedProducts(storeId: 3);
      await repository.restoreProduct(productId: 50);

      expect(deletedQuery?['page'], 1);
      expect(deletedQuery?['per_page'], 15);
      expect(result.items.length, 1);
      expect(result.items.single.id, 50);
      expect(restoreCalled, true);
    },
  );

  test('cart response uses integer quantity', () {
    final cart = PosCartModel.fromJson({
      'id': 1,
      'store_id': 1,
      'name': 'Cart 1',
      'status': 'active',
      'items': [
        {
          'id': 10,
          'product_id': 1,
          'product_name': 'Jeruk Yakult',
          'quantity': 2,
          'unit_price': '11000.00',
        },
      ],
    }).toEntity();

    expect(cart.items.single.quantity, 2);
  });

  test('cart response rejects string quantity', () {
    expect(
      () => PosCartModel.fromJson({
        'id': 1,
        'store_id': 1,
        'name': 'Cart 1',
        'status': 'active',
        'items': [
          {
            'id': 10,
            'product_id': 1,
            'product_name': 'Jeruk Yakult',
            'quantity': '2.0000',
            'unit_price': '11000.00',
          },
        ],
      }),
      throwsFormatException,
    );
  });

  test('maps latest order response fields', () {
    final order = PosOrderModel.fromJson({
      'id': 2,
      'order_number': 'ORD-20260813-0002',
      'order_date': '2026-08-13 11:30:00',
      'table_label': 'Take Away',
      'customer_name': 'Sari',
      'order_type': 'takeaway',
      'order_status': 'preparing',
      'payment_status': 'paid',
      'subtotal': '22000.00',
      'discount_amount': '0.00',
      'total_amount': '22000.00',
      'details': [
        {
          'product_id': 12,
          'quantity': '1.0000',
          'unit_price': '22000.00',
          'subtotal': '22000.00',
          'notes': 'Less ice',
          'product': {'product_name': 'Mochaccino'},
          'modifiers': [
            {
              'id': 1,
              'modifier_id': 1,
              'name': 'Upsize',
              'price_delta': '3000.00',
              'quantity': '1.0000',
              'subtotal': '3000.00',
            },
          ],
        },
      ],
      'payment': {
        'payment_method': 'qris',
        'payment_status': 'paid',
        'amount': '22000.00',
      },
    }).toEntity();

    expect(order.orderNumber, 'ORD-20260813-0002');
    expect(order.paymentMethod, 'qris');
    expect(order.discount, 0);
    expect(order.amountPaid, 22000);
    expect(order.createdAt, '2026-08-13 11:30:00');
    expect(order.details.single.productName, 'Mochaccino');
    expect(order.details.single.quantity, 1);
    expect(order.details.single.quantity, isA<int>());
    expect(order.details.single.notes, 'Less ice');
    expect(order.details.single.modifiers.single.name, 'Upsize');
    expect(order.details.single.modifiers.single.priceDelta, 3000);
  });

  test(
    'order response keeps quantity as int when backend sends numeric string',
    () {
      final order = PosOrderModel.fromJson({
        'id': 2,
        'order_number': 'ORD-20260813-0002',
        'order_status': 'preparing',
        'payment_status': 'paid',
        'subtotal': '22000.00',
        'discount_amount': '0.00',
        'total_amount': '22000.00',
        'details': [
          {
            'product_id': 12,
            'quantity': '1.0000',
            'unit_price': '22000.00',
            'subtotal': '22000.00',
          },
        ],
      }).toEntity();

      expect(order.details.single.quantity, 1);
      expect(order.details.single.quantity, isA<int>());
    },
  );

  testWidgets('renders login page when unauthenticated', (tester) async {
    await tester.pumpWidget(_testApp(authenticated: false));
    await tester.pumpAndSettle();

    expect(find.text('Calon Mantoe Taste'), findsOneWidget);
    expect(find.text('Username'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.text('Masuk'), findsOneWidget);
  });

  testWidgets('renders transaction screen when session is null', (
    tester,
  ) async {
    await tester.pumpWidget(_testApp(hasOpenSession: false));
    await tester.pumpAndSettle();

    expect(find.text('Cari Produk'), findsOneWidget);
    expect(find.text('Bayar'), findsOneWidget);
  });

  testWidgets('opens cashier from cash recap when session is null', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_testApp(hasOpenSession: false));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.account_balance_wallet_outlined).first);
    await tester.pumpAndSettle();

    expect(find.text('Belum ada sesi kasir aktif'), findsOneWidget);
    expect(find.text('Buka Kasir'), findsOneWidget);

    await tester.tap(find.text('Buka Kasir'));
    await tester.pumpAndSettle();

    expect(find.text('Jumlah Uang Awal'), findsOneWidget);
    expect(find.text('Catatan'), findsOneWidget);
  });

  testWidgets('pay is blocked when cashier session is not open', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_testApp(hasOpenSession: false));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Jeruk Yakult').first);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Bayar'));
    await tester.pumpAndSettle();

    expect(find.text('Rekap Kas'), findsOneWidget);
    expect(find.text('Pembayaran'), findsNothing);
  });

  testWidgets('renders cashier transaction screen', (tester) async {
    await tester.pumpWidget(_testApp());
    await tester.pumpAndSettle();

    expect(find.text('Cari Produk'), findsOneWidget);
    expect(find.text('Semua'), findsOneWidget);
    expect(find.text('Minuman'), findsOneWidget);
    expect(find.text('Jeruk Yakult'), findsWidgets);
    expect(find.text('Kopi Original'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Cari Produk'),
      'kopi',
    );
    await tester.pumpAndSettle();

    expect(find.text('Jeruk Yakult'), findsNothing);
    expect(find.text('Kopi Original'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, 'Cari Produk'), '');
    await tester.pumpAndSettle();

    await tester.tap(find.text('Minuman'));
    await tester.pumpAndSettle();

    expect(find.text('Jeruk Yakult'), findsWidgets);
    expect(find.text('Kopi Original'), findsNothing);
    expect(find.text('Bayar'), findsOneWidget);
  });

  testWidgets('manual tab adds custom item to cart', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_testApp());
    await tester.pumpAndSettle();
    await _openManualTab(tester);

    expect(find.text('Manual'), findsOneWidget);
    expect(find.text('Rp0'), findsWidgets);

    await tester.tap(find.text('1').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('000'));
    await tester.pumpAndSettle();
    expect(find.text('Rp1.000'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.add_shopping_cart_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Deskripsi Produk'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Deskripsi'),
      'Menu custom',
    );
    await tester.tap(
      find.descendant(of: find.byType(Dialog), matching: find.text('Simpan')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Menu custom'), findsOneWidget);
    expect(find.text('Rp1.000 x 1'), findsOneWidget);
    expect(find.text('Total (1)  ^'), findsOneWidget);
  });

  testWidgets('pull refresh reloads transaction data', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final menuRepository = _FakeMenuRepository();
    final cartRepository = _FakeCartRepository();

    await tester.pumpWidget(
      _testApp(menuRepository: menuRepository, cartRepository: cartRepository),
    );
    await tester.pumpAndSettle();

    expect(menuRepository.getMenuCallCount, 1);
    expect(cartRepository.getCartsCallCount, 1);

    await tester
        .widget<RefreshIndicator>(find.byType(RefreshIndicator))
        .onRefresh();
    await tester.pumpAndSettle();

    expect(menuRepository.getMenuCallCount, greaterThan(1));
    expect(cartRepository.getCartsCallCount, greaterThan(1));
  });

  testWidgets('opens cash detail from cashier session history row', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_testApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.account_balance_wallet_outlined).first);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Budi Operator').last);
    await tester.pumpAndSettle();

    expect(find.text('Detail Kas'), findsOneWidget);
    expect(find.text('Nama Pegawai'), findsOneWidget);
    expect(find.text('Lihat Daftar Produk Terjual'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Tambah uang kas awal'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Tambah uang kas awal'), findsOneWidget);
    expect(find.text('Beli kantong plastik'), findsOneWidget);
    expect(find.text('Cetak'), findsOneWidget);
  });

  testWidgets('prints receipt from cash detail', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final printerController = _FakePrinterController();

    await tester.pumpWidget(_testApp(printerController: printerController));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.account_balance_wallet_outlined).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Budi Operator').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cetak'));
    await tester.pumpAndSettle();

    expect(printerController.lastCashSummarySessionId, 7);
    expect(printerController.lastCashSummaryOperatorName, 'Kasir Test');
    expect(printerController.lastCashSummaryMovementCount, 2);
    expect(find.text('Struk detail kas dikirim ke printer'), findsOneWidget);
  });

  testWidgets('opens cash movement detail from cash recap card', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_testApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.account_balance_wallet_outlined).first);
    await tester.pumpAndSettle();

    expect(find.text('Kasir Test'), findsOneWidget);
    expect(find.text('Status kasir: Terbuka'), findsOneWidget);
    expect(find.text('Lihat detail uang masuk dan keluar'), findsOneWidget);

    await tester.tap(find.text('Lihat detail uang masuk dan keluar'));
    await tester.pumpAndSettle();

    expect(find.text('Detail Uang Masuk/Keluar'), findsOneWidget);
    expect(find.text('Uang Masuk'), findsWidgets);
    expect(find.text('Uang Keluar'), findsWidgets);
    expect(find.text('Tambahan modal'), findsOneWidget);
    expect(find.text('Beli kantong plastik'), findsOneWidget);
  });

  testWidgets('cash movement modal sends category and description', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = _FakeCashierSessionRepository(hasOpenSession: true);

    await tester.pumpWidget(_testApp(cashierSessionRepository: repository));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.account_balance_wallet_outlined).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Uang Masuk'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Jumlah Uang Masuk'),
      '50000',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Kategori'),
      'Deposit',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Catatan'),
      'Tambah modal kas',
    );
    await tester.tap(
      find.descendant(of: find.byType(Dialog), matching: find.text('Simpan')),
    );
    await tester.pumpAndSettle();

    expect(repository.lastCashMovementType, 'cash_in');
    expect(repository.lastCashMovementAmount, 50000);
    expect(repository.lastCashMovementCategory, 'Deposit');
    expect(repository.lastCashMovementDescription, 'Tambah modal kas');
  });

  testWidgets('desktop sidebar navigates and toggles', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_testApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.receipt_long_outlined).first);
    await tester.pumpAndSettle();
    expect(find.text('Riwayat Transaksi'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.account_balance_wallet_outlined).first);
    await tester.pumpAndSettle();
    expect(find.text('Rekap Kas'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.access_time).first);
    await tester.pumpAndSettle();
    expect(find.text('Absen Masuk'), findsOneWidget);
    expect(find.text('Absen Pulang'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.inventory_2_outlined).first);
    await tester.pumpAndSettle();
    expect(find.text('Matcha Powder'), findsOneWidget);
    expect(find.text('Sisa 75 gram'), findsOneWidget);
    expect(find.text('Bahan Baku'), findsOneWidget);
    expect(find.text('Stok Rendah'), findsWidgets);

    await tester.tap(find.text('Tambah'));
    await tester.pumpAndSettle();
    expect(find.text('Tambah Stock'), findsOneWidget);

    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Buka sidebar'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Tutup sidebar'), findsOneWidget);
  });

  testWidgets('adds ingredient from stock page', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final stockRepository = _FakeStockRepository();

    await tester.pumpWidget(_testApp(stockRepository: stockRepository));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.inventory_2_outlined).first);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tambah Ingredient'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Nama bahan'),
      'Gula Aren',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bahan Baku').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Stok saat ini'),
      '12',
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.descendant(of: find.byType(Dialog), matching: find.text('Simpan')),
    );
    await tester.pumpAndSettle();

    expect(stockRepository.lastCreatedProductName, 'Gula Aren');
    expect(stockRepository.lastCreatedStoreId, 1);
    expect(stockRepository.lastCreatedCategoryId, 8);
    expect(stockRepository.lastCreatedUnitOfMeasure, 'gram');
    expect(stockRepository.lastCreatedCurrentStock, 12);
    expect(
      stockRepository.lastCreatedSku?.startsWith('ING-1-GULA-AREN-'),
      true,
    );
    expect(find.text('Ingredient berhasil ditambahkan.'), findsOneWidget);
  });

  testWidgets('opens product page from cart pane shortcut', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_testApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Produk'));
    await tester.pumpAndSettle();

    expect(find.text('Tambah Produk'), findsOneWidget);
    expect(find.text('Americano'), findsOneWidget);
  });

  testWidgets('restores product from deleted product list', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final menuProductRepository = _FakeMenuProductRepository();

    await tester.pumpWidget(
      _testApp(menuProductRepository: menuProductRepository),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Produk'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Produk terhapus'));
    await tester.pumpAndSettle();

    expect(find.text('Produk Terhapus'), findsOneWidget);
    expect(find.text('1 produk terhapus'), findsOneWidget);
    expect(find.text('Kopi Susu Lama'), findsOneWidget);
    expect(find.text('Tambah Produk'), findsNothing);

    await tester.tap(find.text('Pulihkan'));
    await tester.pumpAndSettle();

    await tester.tap(
      find.descendant(of: find.byType(Dialog), matching: find.text('Pulihkan')),
    );
    await tester.pumpAndSettle();

    expect(menuProductRepository.restoredProductId, 90);
    expect(find.text('Produk dipulihkan.'), findsOneWidget);
    expect(find.text('Tidak ada produk terhapus'), findsOneWidget);
  });

  testWidgets('opens transaction detail from history row', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_testApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.receipt_long_outlined).first);
    await tester.pumpAndSettle();

    await tester.tap(find.text('ORD-101'));
    await tester.pumpAndSettle();

    expect(find.text('Detail Transaksi'), findsOneWidget);
    expect(find.text('Nomor Transaksi'), findsOneWidget);
    expect(find.text('ORD-101'), findsOneWidget);
    expect(find.text('Metode Pembayaran'), findsOneWidget);
    expect(find.text('Total Bayar'), findsOneWidget);
    expect(find.text('Catatan: less ice'), findsOneWidget);
    expect(find.text('Cetak Struk'), findsOneWidget);
  });

  testWidgets('prints receipt from transaction detail', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final printerController = _FakePrinterController();

    await tester.pumpWidget(_testApp(printerController: printerController));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.receipt_long_outlined).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('ORD-101'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cetak Struk'));
    await tester.pumpAndSettle();

    expect(printerController.lastReceiptOrderNumber, 'ORD-101');
    expect(find.text('Struk ORD-101 dikirim ke printer'), findsOneWidget);
  });

  testWidgets('tapping product adds it to cart and checkout clears cart', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_testApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Jeruk Yakult').first);
    await tester.pumpAndSettle();

    expect(find.text('Total (1)  ^'), findsOneWidget);
    expect(find.text('Rp11.000 x 1'), findsOneWidget);

    await tester.tap(find.text('Jeruk Yakult').first);
    await tester.pumpAndSettle();

    expect(find.text('Total (2)  ^'), findsOneWidget);
    expect(find.text('Rp11.000 x 2'), findsOneWidget);

    await tester.tap(find.text('Bayar'));
    await tester.pumpAndSettle();

    expect(find.text('Pembayaran'), findsOneWidget);
    expect(find.text('Ringkasan Pesanan'), findsOneWidget);
    expect(find.text('Nominal'), findsOneWidget);
    expect(find.text('Persen'), findsOneWidget);
    expect(find.text('Tunai'), findsOneWidget);

    await tester.enterText(find.byType(TextField).last, '22000');
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Simpan Pembayaran Tunai'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Simpan Pembayaran Tunai'));
    await tester.pumpAndSettle();

    expect(find.text('Struk Pembayaran'), findsWidgets);
    expect(find.text('Cetak Struk'), findsOneWidget);
    expect(find.text('Cetak Pesanan'), findsOneWidget);
    expect(find.text('ORD-TEST'), findsOneWidget);
  });

  testWidgets('item notes appear in cart and receipt', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_testApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Jeruk Yakult').first);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tambah catatan'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Contoh: less ice, less sugar'),
      'less ice',
    );
    await tester.tap(
      find.descendant(of: find.byType(Dialog), matching: find.text('Simpan')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Catatan: less ice'), findsOneWidget);

    await tester.tap(find.text('Bayar'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '11000');
    await tester.ensureVisible(find.text('Simpan Pembayaran Tunai'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Simpan Pembayaran Tunai'));
    await tester.pumpAndSettle();

    expect(find.text('Struk Pembayaran'), findsWidgets);
    expect(find.text('Catatan: less ice'), findsOneWidget);
  });

  testWidgets('save button persists current cart', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_testApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Jeruk Yakult').first);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(find.text('Simpan Pesanan'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'Meja 01');
    await tester.pumpAndSettle();

    await tester.tap(
      find.descendant(of: find.byType(Dialog), matching: find.text('Simpan')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Card pesanan berhasil disimpan'), findsOneWidget);
    expect(
      find.text('Tekan produk untuk menambahkan ke transaksi.'),
      findsOneWidget,
    );
    expect(find.text('Total (0)  ^'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.receipt_long_outlined).last);
    await tester.pumpAndSettle();

    expect(find.text('Keranjang'), findsOneWidget);
    expect(find.text('Meja 01'), findsOneWidget);

    await tester.tap(find.text('Meja 01'));
    await tester.pumpAndSettle();

    expect(find.text('Total (1)  ^'), findsOneWidget);
    expect(find.text('Rp11.000 x 1'), findsOneWidget);
  });

  testWidgets('transfer payment opens printable receipt', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_testApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Jeruk Yakult').first);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Bayar'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Transfer'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Transfer'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Simpan Pembayaran Transfer'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Simpan Pembayaran Transfer'));
    await tester.pumpAndSettle();

    expect(find.text('Struk Pembayaran'), findsWidgets);
    expect(find.text('Cetak Struk'), findsOneWidget);
    expect(find.text('Cetak Pesanan'), findsOneWidget);
    expect(find.text('ORD-TEST'), findsOneWidget);
  });

  testWidgets('dine-in checkout sends table label and customer name', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final cartRepository = _FakeCartRepository();

    await tester.pumpWidget(_testApp(cartRepository: cartRepository));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Jeruk Yakult').first);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Bayar'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Dine-In Kasir'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Label meja, contoh: Meja 01'),
      'Meja 01',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Nama customer (opsional)'),
      'Pelanggan Meja 3',
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('QRIS'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('QRIS'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Simpan Pembayaran QRIS'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Simpan Pembayaran QRIS'));
    await tester.pumpAndSettle();

    expect(cartRepository.lastCheckoutOrderType, 'dine_in_cashier');
    expect(cartRepository.lastCheckoutTableLabel, 'Meja 01');
    expect(cartRepository.lastCheckoutCustomerName, 'Pelanggan Meja 3');
    expect(cartRepository.lastCheckoutPaymentMethod, 'qris');
    expect(cartRepository.lastCheckoutIdempotencyKey, isNotEmpty);
    expect(find.text('Meja'), findsOneWidget);
    expect(find.text('Meja 01'), findsOneWidget);
    expect(find.text('Pemesan'), findsOneWidget);
    expect(find.text('Pelanggan Meja 3'), findsOneWidget);
  });

  testWidgets('open cashier failure shows the error and keeps dialog open', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = _FakeCashierSessionRepository(
      hasOpenSession: false,
      openSessionError: const ApiException(
        'Kasir sudah dibuka di perangkat lain.',
        statusCode: 422,
      ),
    );

    await tester.pumpWidget(_testApp(cashierSessionRepository: repository));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.account_balance_wallet_outlined).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Buka Kasir'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(Dialog), matching: find.text('Simpan')),
    );
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byType(SnackBar),
        matching: find.text('Kasir sudah dibuka di perangkat lain.'),
      ),
      findsOneWidget,
    );
    expect(find.text('Kasir berhasil dibuka.'), findsNothing);
    expect(find.text('Jumlah Uang Awal'), findsOneWidget);
    expect(find.text('Belum ada sesi kasir aktif'), findsOneWidget);
  });

  testWidgets('cash detail shows cashier and outlet of the selected session', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = _FakeCashierSessionRepository(
      hasOpenSession: true,
      pastSessions: const [
        CashierSession(
          id: 6,
          storeId: 1,
          employeeId: 4,
          openingCash: 300000,
          status: 'closed',
          openedAt: '2026-07-28T09:00:00.000000Z',
          storeName: 'Calon Mantu Cabang',
          employeeName: 'Sari Kasir',
        ),
      ],
    );

    await tester.pumpWidget(_testApp(cashierSessionRepository: repository));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.account_balance_wallet_outlined).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sari Kasir'));
    await tester.pumpAndSettle();

    expect(find.text('Detail Kas'), findsOneWidget);
    expect(find.text('Sari Kasir'), findsOneWidget);
    expect(find.text('Calon Mantu Cabang'), findsOneWidget);
    expect(find.text('Budi Operator'), findsNothing);
    expect(find.text('Calon Mantu Main Store'), findsNothing);
  });

  testWidgets('cash movement detail formats a negative difference', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = _FakeCashierSessionRepository(
      hasOpenSession: true,
      cashMovements: const [
        CashMovement(
          id: 3,
          cashierSessionId: 7,
          type: 'cash_out',
          amount: 200000,
          category: 'Operasional',
          description: 'Bayar supplier',
          createdAt: '2026-08-16T08:00:00.000000Z',
        ),
        CashMovement(
          id: 1,
          cashierSessionId: 7,
          type: 'cash_in',
          amount: 50000,
          category: 'Tambahan modal',
          description: 'Tambah uang kas awal',
          createdAt: '2026-08-16T07:00:00.000000Z',
        ),
      ],
    );

    await tester.pumpWidget(_testApp(cashierSessionRepository: repository));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.account_balance_wallet_outlined).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lihat detail uang masuk dan keluar'));
    await tester.pumpAndSettle();

    expect(find.text('-Rp150.000'), findsOneWidget);
  });

  test('cart load failure clears the loading flag', () async {
    final cartRepository = _FakeCartRepository()
      ..getCartsError = const ApiException(
        'Tidak dapat terhubung ke server POS.',
      );
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(
          () => _FakeAuthController(authenticated: true),
        ),
        cartRepositoryProvider.overrideWith((ref) => cartRepository),
      ],
    );
    addTearDown(container.dispose);
    await container.read(authControllerProvider.future);

    await expectLater(
      container.read(cartControllerProvider.notifier).load(),
      throwsA(isA<ApiException>()),
    );

    expect(container.read(cartControllerProvider).isLoading, isFalse);
  });

  test('rejected token on any request logs the user out', () async {
    dotenv.loadFromString(envString: 'API_BASE_URL=https://api.test');
    final tokenStorage = _FakeTokenStorage('expired-token');
    final dio = Dio(BaseOptions(baseUrl: 'https://api.test'))
      ..httpClientAdapter = _FakeHttpAdapter({
        '/me': (
          200,
          {
            'status': 'sukses',
            'message': 'ok',
            'data': {
              'id': 1,
              'name': 'Kasir Test',
              'username': 'operator',
              'employee_id': 3,
              'current_store_id': 1,
            },
          },
        ),
        '/pos/carts': (401, {'message': 'Unauthenticated.'}),
      });
    final container = ProviderContainer(
      overrides: [
        tokenStorageProvider.overrideWithValue(tokenStorage),
        apiClientProvider.overrideWithValue(
          ApiClient(tokenStorage: tokenStorage, dio: dio),
        ),
      ],
    );
    addTearDown(container.dispose);
    final initial = await container.read(authControllerProvider.future);
    expect(initial.isAuthenticated, isTrue);

    await expectLater(
      container.read(apiClientProvider).getJson('/pos/carts'),
      throwsA(isA<ApiException>()),
    );
    await pumpEventQueue();

    expect(
      container.read(authControllerProvider).value?.isAuthenticated,
      isFalse,
    );
    expect(await tokenStorage.readToken(), isNull);
  });

  test('rejected token uses the session expired message', () async {
    dotenv.loadFromString(envString: 'API_BASE_URL=https://api.test');
    final dio = Dio(BaseOptions(baseUrl: 'https://api.test'))
      ..httpClientAdapter = _FakeHttpAdapter({
        '/pos/carts': (401, {'message': 'Unauthenticated.'}),
      });
    final client = ApiClient(
      tokenStorage: _FakeTokenStorage('expired-token'),
      dio: dio,
    );

    await expectLater(
      client.getJson('/pos/carts'),
      throwsA(
        isA<ApiException>().having(
          (error) => error.message,
          'message',
          'Sesi login tidak valid. Silakan login ulang.',
        ),
      ),
    );
  });

  test('failed login keeps the backend message', () async {
    dotenv.loadFromString(envString: 'API_BASE_URL=https://api.test');
    final dio = Dio(BaseOptions(baseUrl: 'https://api.test'))
      ..httpClientAdapter = _FakeHttpAdapter({
        '/auth/login': (
          401,
          {'status': 'gagal', 'message': 'invalid credentials', 'data': null},
        ),
      });
    final client = ApiClient(tokenStorage: _FakeTokenStorage(null), dio: dio);

    await expectLater(
      client.postJson(
        '/auth/login',
        body: {'username': 'operator', 'password': 'salah'},
      ),
      throwsA(
        isA<ApiException>().having(
          (error) => error.message,
          'message',
          'invalid credentials',
        ),
      ),
    );
  });
}

Future<void> _openManualTab(WidgetTester tester) async {
  await tester.tap(find.text('Manual').first);
  await tester.pumpAndSettle();
}

Widget _testApp({
  bool authenticated = true,
  bool hasOpenSession = true,
  CartRepository? cartRepository,
  CashierSessionRepository? cashierSessionRepository,
  MenuRepository? menuRepository,
  MenuProductRepository? menuProductRepository,
  StockRepository? stockRepository,
  PrinterController? printerController,
}) {
  return ProviderScope(
    overrides: [
      authControllerProvider.overrideWith(
        () => _FakeAuthController(authenticated: authenticated),
      ),
      authRepositoryProvider.overrideWith((ref) => _FakeAuthRepository()),
      cashierSessionRepositoryProvider.overrideWith(
        (ref) =>
            cashierSessionRepository ??
            _FakeCashierSessionRepository(hasOpenSession: hasOpenSession),
      ),
      attendanceRepositoryProvider.overrideWith(
        (ref) => _FakeAttendanceRepository(),
      ),
      stockRepositoryProvider.overrideWith(
        (ref) => stockRepository ?? _FakeStockRepository(),
      ),
      menuRepositoryProvider.overrideWith(
        (ref) => menuRepository ?? _FakeMenuRepository(),
      ),
      menuCacheRefresherProvider.overrideWith(
        (ref) => _FakeMenuCacheRefresher(),
      ),
      menuProductRepositoryProvider.overrideWith(
        (ref) => menuProductRepository ?? _FakeMenuProductRepository(),
      ),
      cartRepositoryProvider.overrideWith(
        (ref) => cartRepository ?? _FakeCartRepository(),
      ),
      orderRepositoryProvider.overrideWith((ref) => _FakeOrderRepository()),
      printerControllerProvider.overrideWith(
        () => printerController ?? _FakePrinterController(),
      ),
    ],
    child: const CalonMantoeApp(),
  );
}

class _FakeCashierSessionRepository implements CashierSessionRepository {
  _FakeCashierSessionRepository({
    required this.hasOpenSession,
    this.openSessionError,
    this.pastSessions = const [],
    this.cashMovements,
  });

  final bool hasOpenSession;
  final ApiException? openSessionError;
  final List<CashierSession> pastSessions;
  final List<CashMovement>? cashMovements;
  String? lastCashMovementType;
  double? lastCashMovementAmount;
  String? lastCashMovementCategory;
  String? lastCashMovementDescription;

  @override
  Future<CashierSession?> getCurrentSession({required int storeId}) async {
    if (!hasOpenSession) return null;
    return CashierSession(
      id: 7,
      storeId: storeId,
      employeeId: 3,
      openingCash: 500000,
      status: 'open',
      openedAt: '2026-07-29T09:00:00.000000Z',
      storeName: 'Calon Mantu Main Store',
      employeeName: 'Budi Operator',
    );
  }

  @override
  Future<List<CashierSession>> getSessions({
    required int storeId,
    String? status,
    int perPage = 100,
  }) async {
    return [
      CashierSession(
        id: 7,
        storeId: storeId,
        employeeId: 3,
        openingCash: 500000,
        status: 'open',
        openedAt: '2026-07-29T09:00:00.000000Z',
        storeName: 'Calon Mantu Main Store',
        employeeName: 'Budi Operator',
      ),
      ...pastSessions,
    ];
  }

  @override
  Future<CashierSessionSummary> getSummary({required int sessionId}) async {
    return CashierSessionSummary(
      cashierSessionId: sessionId,
      storeId: 1,
      employeeId: 3,
      status: 'open',
      openedAt: '2026-07-29T09:00:00.000000Z',
      openingCash: 500000,
      cashSales: 22000,
      qrisSales: 0,
      transferSales: 0,
      cashIn: 0,
      cashOut: 0,
      expectedCash: 522000,
      totalOrders: 1,
    );
  }

  @override
  Future<CashierSessionPrintSummary> getPrintSummary({
    required int sessionId,
  }) async {
    final session = await getCurrentSession(storeId: 1);
    return CashierSessionPrintSummary(
      session:
          session ??
          CashierSession(
            id: sessionId,
            storeId: 1,
            employeeId: 3,
            openingCash: 500000,
            status: 'closed',
            openedAt: '2026-07-29T09:00:00.000000Z',
            storeName: 'Calon Mantu Main Store',
            employeeName: 'Budi Operator',
          ),
      summary: await getSummary(sessionId: sessionId),
      orders: await getOrders(sessionId: sessionId),
      cashMovements: await getCashMovements(sessionId: sessionId),
    );
  }

  @override
  Future<List<PosOrder>> getOrders({
    required int sessionId,
    int perPage = 100,
  }) async {
    return _fakeOrders;
  }

  @override
  Future<void> addCashMovement({
    required int sessionId,
    required String type,
    required double amount,
    String? category,
    String? description,
  }) async {
    lastCashMovementType = type;
    lastCashMovementAmount = amount;
    lastCashMovementCategory = category;
    lastCashMovementDescription = description;
  }

  @override
  Future<List<CashMovement>> getCashMovements({
    required int sessionId,
    int perPage = 100,
  }) async {
    return cashMovements ??
        const [
          CashMovement(
            id: 2,
            cashierSessionId: 7,
            type: 'cash_out',
            amount: 20000,
            category: 'Operasional',
            description: 'Beli kantong plastik',
            createdAt: '2026-08-16T07:30:00.000000Z',
          ),
          CashMovement(
            id: 1,
            cashierSessionId: 7,
            type: 'cash_in',
            amount: 50000,
            category: 'Tambahan modal',
            description: 'Tambah uang kas awal',
            createdAt: '2026-08-16T07:00:00.000000Z',
          ),
        ];
  }

  @override
  Future<CashierSession> openSession({
    required int storeId,
    required int employeeId,
    required double openingCash,
    String? openingNotes,
    String? employeeName,
    String? storeName,
  }) async {
    final error = openSessionError;
    if (error != null) throw error;
    return CashierSession(
      id: 8,
      storeId: storeId,
      employeeId: 3,
      openingCash: openingCash,
      status: 'open',
      openedAt: '2026-07-29T09:00:00.000000Z',
    );
  }

  @override
  Future<CashierSession> closeSession({
    required int sessionId,
    required double closingCash,
    String? closingNotes,
  }) async {
    return CashierSession(
      id: sessionId,
      storeId: 1,
      employeeId: 3,
      openingCash: 500000,
      status: 'closed',
      openedAt: '2026-07-29T09:00:00.000000Z',
    );
  }
}

class _FakeAttendanceRepository implements AttendanceRepository {
  @override
  Future<Attendance?> today({int? employeeId}) async => null;

  @override
  Future<Attendance> clockIn({
    int? employeeId,
    String? photoPath,
    String? locationCoordinates,
    String? notes,
  }) async {
    return Attendance(
      id: 1,
      employeeId: employeeId ?? 3,
      storeId: 1,
      date: '2026-07-31T00:00:00.000000Z',
      clockIn: '08:15:30',
      status: 'hadir',
      locationCoordinates: locationCoordinates,
      notes: notes,
      employeeName: 'Kasir Test',
      storeName: 'Calon Mantu Main Store',
    );
  }

  @override
  Future<Attendance> clockOut({
    int? employeeId,
    String? locationCoordinates,
    String? notes,
  }) async {
    return Attendance(
      id: 1,
      employeeId: employeeId ?? 3,
      storeId: 1,
      date: '2026-07-31T00:00:00.000000Z',
      clockIn: '08:15:30',
      clockOut: '17:02:10',
      status: 'hadir',
      locationCoordinates: locationCoordinates,
      notes: notes,
      employeeName: 'Kasir Test',
      storeName: 'Calon Mantu Main Store',
    );
  }
}

class _FakeStockRepository implements StockRepository {
  int? lastCreatedStoreId;
  String? lastCreatedProductName;
  String? lastCreatedSku;
  int? lastCreatedCategoryId;
  String? lastCreatedUnitOfMeasure;
  double? lastCreatedCurrentStock;

  @override
  Future<StockResult> getStockReport({
    int? storeId,
    int? categoryId,
    int? productId,
    bool? lowStockOnly,
    String? search,
    int page = 1,
    int perPage = 15,
  }) async {
    var items = [
      const StockItem(
        productId: 10,
        productName: 'Matcha Powder',
        sku: 'JERUCHA-ING-MATCHA-POWDER',
        storeId: 1,
        storeName: 'Calon Mantu Main Store',
        categoryId: 8,
        categoryName: 'Bahan Baku',
        unitOfMeasure: 'gram',
        minimumStock: 80,
        stockInTotal: 100,
        stockOutTotal: 25,
        currentStock: 75,
        costPrice: 0,
        productType: 'ingredient',
        isLowStock: true,
        lastTransactionDate: '2026-08-01 10:30:00',
      ),
    ];
    if (lowStockOnly == true) {
      items = items.where((item) => item.isLowStock).toList(growable: false);
    }
    if (search != null && search.isNotEmpty) {
      final normalized = search.toLowerCase();
      items = items
          .where((item) => item.productName.toLowerCase().contains(normalized))
          .toList(growable: false);
    }
    return StockResult(
      items: items,
      currentPage: page,
      lastPage: 1,
      perPage: perPage,
      total: items.length,
    );
  }

  @override
  Future<StockTransaction> createStockTransaction({
    required int productId,
    int? storeId,
    required String transactionType,
    required double quantity,
    String referenceType = 'adjustment',
    int? referenceId,
    int? employeeId,
    String? notes,
    String? transactionDate,
  }) async {
    return StockTransaction(
      id: 9,
      storeId: storeId ?? 1,
      productId: productId,
      transactionType: transactionType,
      quantity: quantity,
      referenceType: referenceType,
      referenceId: referenceId,
      employeeId: employeeId,
      notes: notes,
      transactionDate: transactionDate ?? '2026-08-01T10:10:00.000000Z',
      createdAt: '2026-08-01T10:10:00.000000Z',
    );
  }

  @override
  Future<StockItem> createIngredient({
    required int storeId,
    required String productName,
    required String sku,
    required int categoryId,
    required String unitOfMeasure,
    required double currentStock,
    double minimumStock = 0,
    double costPrice = 0,
    String? description,
  }) async {
    lastCreatedStoreId = storeId;
    lastCreatedProductName = productName;
    lastCreatedSku = sku;
    lastCreatedCategoryId = categoryId;
    lastCreatedUnitOfMeasure = unitOfMeasure;
    lastCreatedCurrentStock = currentStock;
    return StockItem(
      productId: 11,
      productName: productName,
      sku: sku,
      storeId: storeId,
      categoryId: categoryId,
      categoryName: 'Bahan Baku',
      unitOfMeasure: unitOfMeasure,
      minimumStock: minimumStock,
      currentStock: currentStock,
      costPrice: costPrice,
      productType: 'ingredient',
      stockInTotal: currentStock,
      stockOutTotal: 0,
    );
  }
}

class _FakeAuthController extends AuthController {
  _FakeAuthController({required this.authenticated});

  final bool authenticated;

  @override
  Future<AuthState> build() async {
    if (!authenticated) return const AuthState.unauthenticated();
    return const AuthState.authenticated(
      user: AuthUser(
        id: 1,
        name: 'Kasir Test',
        username: 'operator',
        employeeId: 3,
        currentStoreId: 1,
      ),
      token: 'test-token',
    );
  }
}

class _FakeAuthRepository implements AuthRepository {
  @override
  Future<LoginResult> login({
    required String username,
    required String password,
  }) async {
    return const LoginResult(
      user: AuthUser(
        id: 1,
        name: 'Kasir Test',
        username: 'operator',
        employeeId: 3,
        currentStoreId: 1,
      ),
      token: 'test-token',
    );
  }

  @override
  Future<AuthUser> getMe() async {
    return const AuthUser(
      id: 1,
      name: 'Kasir Test',
      username: 'operator',
      employeeId: 3,
      currentStoreId: 1,
    );
  }

  @override
  Future<List<AuthStore>> getStores() async {
    return const [
      AuthStore(
        id: 1,
        name: 'Calon Mantu Main Store',
        code: 'MAIN',
        address: 'Jl. Contoh No. 1',
      ),
      AuthStore(
        id: 2,
        name: 'Calon Mantu Cabang',
        code: 'BRANCH',
        address: 'Jl. Cabang No. 2',
      ),
    ];
  }

  @override
  Future<AuthUser> updateCurrentStore({required int storeId}) async {
    return AuthUser(
      id: 1,
      name: 'Kasir Test',
      username: 'operator',
      employeeId: 3,
      currentStoreId: storeId,
    );
  }

  @override
  Future<void> logout() async {}
}

class _FakePrinterController extends PrinterController {
  String? lastReceiptOrderNumber;
  int? lastCashSummarySessionId;
  String? lastCashSummaryOperatorName;
  int? lastCashSummaryMovementCount;

  @override
  Future<PrinterConnection> build() async {
    return const PrinterConnection(
      type: PrinterConnectionType.bluetooth,
      connected: true,
      name: 'Printer Test',
      address: '00:11:22:33:44:55',
    );
  }

  @override
  Future<void> printReceipt(PosOrder order, {String? operatorName}) async {
    lastReceiptOrderNumber = order.orderNumber;
  }

  @override
  Future<void> printKitchenOrder(PosOrder order) async {}

  @override
  Future<void> printCashSummary({
    required CashierSessionSummary summary,
    required List<PosOrder> orders,
    required List<CashMovement> cashMovements,
    CashierSession? session,
    String? operatorName,
  }) async {
    lastCashSummarySessionId = summary.cashierSessionId;
    lastCashSummaryOperatorName = operatorName;
    lastCashSummaryMovementCount = cashMovements.length;
  }
}

class _FakeCartRepository implements CartRepository {
  final _carts = <PosCart>[];
  int _nextId = 1;
  int _nextCartId = 1;
  int getCartsCallCount = 0;
  ApiException? getCartsError;
  String? lastCheckoutOrderType;
  String? lastCheckoutPaymentMethod;
  double? lastCheckoutAmountPaid;
  double? lastCheckoutDiscount;
  String? lastCheckoutTableLabel;
  String? lastCheckoutCustomerName;
  String? lastCheckoutIdempotencyKey;

  @override
  Future<List<PosCart>> getCarts({
    required int storeId,
    String status = 'active',
  }) async {
    getCartsCallCount++;
    final error = getCartsError;
    if (error != null) throw error;
    return _carts
        .where((cart) => cart.storeId == storeId && cart.status == status)
        .toList(growable: false);
  }

  @override
  Future<PosCart> createCart({
    required int storeId,
    required String name,
  }) async {
    final cart = PosCart(
      id: _nextCartId++,
      storeId: storeId,
      name: name,
      status: 'active',
      items: const [],
    );
    _carts.insert(0, cart);
    return cart;
  }

  @override
  Future<PosCart> getCart({required int cartId}) async {
    return _carts.firstWhere((cart) => cart.id == cartId);
  }

  @override
  Future<PosCart> updateCart({
    required int cartId,
    required String name,
  }) async {
    final cart = await getCart(cartId: cartId);
    final updated = cart.copyWith(name: name);
    _replaceCart(updated);
    return updated;
  }

  @override
  Future<void> deleteCart({required int cartId}) async {
    _carts.removeWhere((cart) => cart.id == cartId);
  }

  @override
  Future<List<CartItem>> addItem({
    required int cartId,
    required int productId,
    required int quantity,
    String? notes,
  }) async {
    final cart = await getCart(cartId: cartId);
    final items = [...cart.items];
    final product = _fakeProducts.firstWhere(
      (product) => product.id == productId,
    );
    final index = items.indexWhere((item) => item.product.id == productId);
    if (index == -1) {
      items.add(
        CartItem(
          id: _nextId++,
          product: product,
          quantity: quantity,
          notes: notes,
        ),
      );
    } else {
      final item = items[index];
      items[index] = item.copyWith(
        quantity: item.quantity + quantity,
        notes: notes,
        clearNotes: notes == null || notes.isEmpty,
      );
    }
    _replaceCart(cart.copyWith(items: items));
    return items;
  }

  @override
  Future<List<CartItem>> updateItem({
    required int cartId,
    required int itemId,
    required int quantity,
    String? notes,
  }) async {
    final cart = await getCart(cartId: cartId);
    final items = [...cart.items];
    final index = items.indexWhere((item) => item.id == itemId);
    if (index != -1) {
      items[index] = items[index].copyWith(
        quantity: quantity,
        notes: notes,
        clearNotes: notes == null || notes.isEmpty,
      );
    }
    _replaceCart(cart.copyWith(items: items));
    return items;
  }

  @override
  Future<List<CartItem>> deleteItem({
    required int cartId,
    required int itemId,
  }) async {
    final cart = await getCart(cartId: cartId);
    final items = cart.items.where((item) => item.id != itemId).toList();
    _replaceCart(cart.copyWith(items: items));
    return items;
  }

  @override
  Future<List<CartItem>> clearCartItems({required int cartId}) async {
    final cart = await getCart(cartId: cartId);
    _replaceCart(cart.copyWith(items: const []));
    return const [];
  }

  @override
  Future<PosCart> syncItems({
    required int cartId,
    required List<CartItem> items,
  }) async {
    final cart = await getCart(cartId: cartId);
    final syncedItems = [
      for (final item in items)
        item.isCustom
            ? CartItem.custom(
                id: item.id ?? _nextId++,
                name: item.displayName,
                unitPrice: item.unitPriceAmount,
                quantity: item.quantity,
                notes: item.notes,
              )
            : CartItem(
                id: item.id ?? _nextId++,
                product: item.product,
                quantity: item.quantity,
                notes: item.notes,
                modifiers: item.modifiers,
              ),
    ];
    final updated = cart.copyWith(items: syncedItems);
    _replaceCart(updated);
    return updated;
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
    lastCheckoutOrderType = orderType;
    lastCheckoutPaymentMethod = paymentMethod;
    lastCheckoutAmountPaid = amountPaid;
    lastCheckoutDiscount = discount;
    lastCheckoutTableLabel = tableLabel;
    lastCheckoutCustomerName = customerName;
    lastCheckoutIdempotencyKey = idempotencyKey;
    final cart = await getCart(cartId: cartId);
    final items = List<CartItem>.from(cart.items);
    final subtotal = items.fold<double>(
      0,
      (total, item) => total + item.subtotal,
    );
    _replaceCart(cart.copyWith(status: 'checked_out'));
    return PosOrder(
      id: 102,
      orderNumber: 'ORD-TEST',
      subtotal: subtotal,
      discount: discount,
      totalAmount: subtotal - discount,
      paymentMethod: paymentMethod,
      paymentStatus: 'paid',
      orderStatus: 'preparing',
      amountPaid: amountPaid,
      changeAmount: paymentMethod == 'cash'
          ? amountPaid - (subtotal - discount)
          : 0,
      cashierSessionId: 7,
      orderType: orderType,
      tableLabel: tableLabel,
      customerName: customerName,
      createdAt: '2026-07-29T10:00:00.000000Z',
      details: items
          .map(
            (item) => PosOrderItem(
              productId: item.isCustom ? 0 : item.product.id,
              productName: item.displayName,
              quantity: item.quantity,
              unitPrice: item.unitPriceAmount,
              subtotal: item.subtotal,
              notes: item.notes,
              modifiers: item.modifiers,
            ),
          )
          .toList(growable: false),
    );
  }

  void _replaceCart(PosCart cart) {
    final index = _carts.indexWhere((item) => item.id == cart.id);
    if (index == -1) {
      _carts.insert(0, cart);
    } else {
      _carts[index] = cart;
    }
  }
}

class _FakeOrderRepository implements OrderRepository {
  @override
  Future<PosOrder> createCashOrder(CreateCashOrderRequest request) async {
    return PosOrder(
      id: 102,
      orderNumber: 'ORD-TEST',
      subtotal: request.items.fold<double>(
        0,
        (total, item) => total + item.subtotal,
      ),
      discount: request.discount,
      totalAmount: request.amountPaid,
      paymentMethod: request.paymentMethod,
      paymentStatus: 'paid',
      orderStatus: 'preparing',
      amountPaid: request.amountPaid,
      changeAmount: 0,
      cashierSessionId: 7,
      createdAt: '2026-07-29T10:00:00.000000Z',
      details: request.items
          .map(
            (item) => PosOrderItem(
              productId: item.product.id,
              productName: item.product.name,
              quantity: item.quantity,
              unitPrice: item.product.priceAmount,
              subtotal: item.subtotal,
              notes: item.notes,
            ),
          )
          .toList(growable: false),
    );
  }

  @override
  Future<List<PosOrder>> getOrders({
    required int storeId,
    String? date,
    int perPage = 100,
  }) async {
    return _fakeOrders;
  }

  @override
  Future<PosOrder> getOrderDetail({required int orderId}) async {
    return _fakeOrders.firstWhere((order) => order.id == orderId);
  }
}

class _FakeMenuCacheRefresher implements MenuCacheRefresher {
  @override
  Future<void> refresh(int storeId) async {}

  @override
  Future<void> ensureFilled(int storeId) async {}
}

class _FakeMenuRepository implements MenuRepository {
  int getMenuCallCount = 0;

  @override
  Future<List<Product>> getMenu({
    required int storeId,
    int? categoryId,
    String? search,
    int perPage = 100,
  }) async {
    getMenuCallCount++;
    var products = _fakeProducts.toList(growable: false);
    if (categoryId == 1) products = [_fakeProducts.first];
    if (search != null && search.isNotEmpty) {
      final normalized = search.toLowerCase();
      products = products
          .where((product) => product.name.toLowerCase().contains(normalized))
          .toList(growable: false);
    }
    return products;
  }

  @override
  Future<List<ProductCategory>> getCategories({required int storeId}) async {
    return [
      ProductCategory(
        id: 1,
        storeId: storeId,
        name: 'Minuman',
        description: 'Kategori minuman',
      ),
      ProductCategory(
        id: 8,
        storeId: storeId,
        name: 'Bahan Baku',
        description: 'Kategori bahan baku',
      ),
    ];
  }
}

class _FakeMenuProductRepository implements MenuProductRepository {
  final _products = <MenuProduct>[
    const MenuProduct(
      id: 50,
      storeId: 1,
      productName: 'Americano',
      sku: 'CM-AMERICANO',
      categoryId: 1,
      categoryName: 'Minuman',
      productType: 'menu',
      unitOfMeasure: 'pcs',
      sellingPrice: 16000,
      isActive: true,
    ),
  ];
  final _deletedProducts = <MenuProduct>[
    const MenuProduct(
      id: 90,
      storeId: 1,
      productName: 'Kopi Susu Lama',
      sku: 'CM-KOPI-SUSU-LAMA',
      categoryId: 1,
      categoryName: 'Minuman',
      productType: 'menu',
      unitOfMeasure: 'pcs',
      sellingPrice: 18000,
      isActive: false,
      deletedAt: '2026-08-25T10:00:00.000000Z',
    ),
  ];
  int _nextId = 51;
  int? restoredProductId;
  String? lastCreatedSku;
  double? lastCreatedCurrentStock;
  String? lastCreatedProductType;
  String? lastUpdatedProductType;
  String? lastUpdatedSku;

  @override
  Future<MenuProductResult> getProducts({
    required int storeId,
    int? categoryId,
    bool? isActive,
    String? search,
    int page = 1,
    int perPage = 15,
  }) async {
    var items = _products.where((product) => product.storeId == storeId);
    if (categoryId != null) {
      items = items.where((product) => product.categoryId == categoryId);
    }
    if (isActive != null) {
      items = items.where((product) => product.isActive == isActive);
    }
    if (search != null && search.trim().isNotEmpty) {
      final normalized = search.toLowerCase();
      items = items.where(
        (product) => product.productName.toLowerCase().contains(normalized),
      );
    }
    final list = items.toList(growable: false);
    return MenuProductResult(
      items: list,
      currentPage: page,
      lastPage: 1,
      perPage: perPage,
      total: list.length,
    );
  }

  @override
  Future<MenuProduct> getProduct({required int productId}) async {
    return _products.firstWhere((product) => product.id == productId);
  }

  @override
  Future<MenuProduct> createProduct({
    required int storeId,
    required String productName,
    required int categoryId,
    required double sellingPrice,
    required String sku,
    String? description,
  }) async {
    lastCreatedSku = sku;
    lastCreatedCurrentStock = 1000000;
    lastCreatedProductType = 'menu';
    final product = MenuProduct(
      id: _nextId++,
      storeId: storeId,
      productName: productName,
      sku: sku,
      categoryId: categoryId,
      categoryName: 'Minuman',
      productType: 'menu',
      unitOfMeasure: 'pcs',
      sellingPrice: sellingPrice,
      isActive: true,
      description: description,
    );
    _products.insert(0, product);
    return product;
  }

  @override
  Future<MenuProduct> updateProduct({
    required int productId,
    required int storeId,
    required String productName,
    required int categoryId,
    required double sellingPrice,
    required bool isActive,
    String? description,
  }) async {
    lastUpdatedProductType = 'menu';
    lastUpdatedSku = null;
    final index = _products.indexWhere((product) => product.id == productId);
    final updated = MenuProduct(
      id: productId,
      storeId: storeId,
      productName: productName,
      sku: index == -1 ? 'CM-UPDATED' : _products[index].sku,
      categoryId: categoryId,
      categoryName: 'Minuman',
      productType: 'menu',
      unitOfMeasure: 'pcs',
      sellingPrice: sellingPrice,
      isActive: isActive,
      description: description,
    );
    if (index == -1) {
      _products.add(updated);
    } else {
      _products[index] = updated;
    }
    return updated;
  }

  @override
  Future<void> deleteProduct({required int productId}) async {
    final index = _products.indexWhere((product) => product.id == productId);
    if (index == -1) return;
    final product = _products.removeAt(index);
    _deletedProducts.add(
      MenuProduct(
        id: product.id,
        storeId: product.storeId,
        productName: product.productName,
        sku: product.sku,
        categoryId: product.categoryId,
        categoryName: product.categoryName,
        productType: product.productType,
        unitOfMeasure: product.unitOfMeasure,
        sellingPrice: product.sellingPrice,
        isActive: product.isActive,
        description: product.description,
        deletedAt: '2026-08-25T10:00:00.000000Z',
      ),
    );
  }

  @override
  Future<MenuProductResult> getDeletedProducts({
    required int storeId,
    int page = 1,
    int perPage = 15,
  }) async {
    final list = _deletedProducts
        .where((product) => product.storeId == storeId)
        .where((product) => product.productType == 'menu')
        .toList(growable: false);
    return MenuProductResult(
      items: list,
      currentPage: page,
      lastPage: 1,
      perPage: perPage,
      total: list.length,
    );
  }

  @override
  Future<void> restoreProduct({required int productId}) async {
    restoredProductId = productId;
    final index = _deletedProducts.indexWhere(
      (product) => product.id == productId,
    );
    if (index == -1) return;
    final product = _deletedProducts.removeAt(index);
    _products.insert(
      0,
      MenuProduct(
        id: product.id,
        storeId: product.storeId,
        productName: product.productName,
        sku: product.sku,
        categoryId: product.categoryId,
        categoryName: product.categoryName,
        productType: product.productType,
        unitOfMeasure: product.unitOfMeasure,
        sellingPrice: product.sellingPrice,
        isActive: product.isActive,
        description: product.description,
      ),
    );
  }
}

const _fakeProducts = [
  Product(
    id: 1,
    initials: 'JY',
    name: 'Jeruk Yakult',
    price: 'Rp11.000',
    priceAmount: 11000,
  ),
  Product(
    id: 2,
    initials: 'KO',
    name: 'Kopi Original',
    price: 'Rp10.000',
    priceAmount: 10000,
  ),
];

Map<String, dynamic> _cartApiResponse({String? notes}) {
  return {
    'status': 'sukses',
    'message': 'updated',
    'data': {
      'id': 12,
      'user_id': 5,
      'store_id': 3,
      'name': 'Meja 01',
      'status': 'active',
      'items': [
        {
          'id': 34,
          'product_id': 9,
          'quantity': 2,
          'unit_price': 18000,
          'subtotal': 36000,
          'notes': notes,
          'product': {
            'id': 9,
            'store_id': 3,
            'product_name': 'French Fries',
            'selling_price': '18000.00',
          },
        },
      ],
    },
  };
}

Map<String, dynamic> _customCartApiResponse() {
  return {
    'status': 'sukses',
    'message': 'updated',
    'data': {
      'id': 12,
      'user_id': 5,
      'store_id': 3,
      'name': 'Meja 01',
      'status': 'active',
      'items': [
        {
          'type': 'custom',
          'id': 101,
          'product_id': null,
          'product_name': 'Menu custom',
          'custom_name': 'Menu custom',
          'quantity': 1,
          'unit_price': 25000,
          'notes': 'Pesanan manual kasir',
          'modifiers': [],
          'subtotal': 25000,
          'product': null,
        },
      ],
      'subtotal': 25000,
      'total_items': 1,
    },
  };
}

Map<String, dynamic> _orderApiResponse() {
  return {
    'status': 'sukses',
    'message': 'created',
    'data': {
      'id': 102,
      'order_number': 'ORD-TEST',
      'subtotal': 22000,
      'discount': 0,
      'total_amount': 22000,
      'payment_method': 'cash',
      'payment_status': 'paid',
      'order_status': 'preparing',
      'amount_paid': 22000,
      'change_amount': 0,
      'cashier_session_id': 7,
      'order_type': 'take_away',
      'created_at': '2026-07-29T10:00:00.000000Z',
      'details': const [],
    },
  };
}

const _fakeOrders = [
  PosOrder(
    id: 101,
    orderNumber: 'ORD-101',
    subtotal: 22000,
    discount: 0,
    totalAmount: 22000,
    paymentMethod: 'cash',
    paymentStatus: 'paid',
    orderStatus: 'preparing',
    amountPaid: 22000,
    changeAmount: 0,
    cashierSessionId: 7,
    createdAt: '2026-07-29T10:00:00.000000Z',
    details: [
      PosOrderItem(
        productId: 1,
        productName: 'Jeruk Yakult',
        quantity: 2,
        unitPrice: 11000,
        subtotal: 22000,
        notes: 'less ice',
      ),
    ],
  ),
];

Map<String, dynamic> _productApiResponse({String name = 'Americano'}) {
  return {
    'status': 'sukses',
    'message': 'ok',
    'data': {
      'id': 50,
      'store_id': 3,
      'product_name': name,
      'sku': 'CM-AMERICANO',
      'category_id': 2,
      'product_type': 'menu',
      'description': null,
      'unit_of_measure': 'pcs',
      'minimum_stock': '0.0000',
      'current_stock': '1000000.0000',
      'cost_price': '0.00',
      'selling_price': '16000.00',
      'is_active': true,
    },
  };
}

class _FakeTokenStorage implements TokenStorage {
  _FakeTokenStorage(this._token);

  String? _token;

  @override
  Future<String?> readToken() async => _token;

  @override
  Future<void> saveToken(String token) async => _token = token;

  @override
  Future<void> clearToken() async => _token = null;
}

class _FakeHttpAdapter implements HttpClientAdapter {
  _FakeHttpAdapter(this.routes);

  final Map<String, (int, Map<String, dynamic>)> routes;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final (statusCode, body) =
        routes[options.path] ?? (404, {'message': 'Not found'});
    return ResponseBody.fromString(
      jsonEncode(body),
      statusCode,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
