import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:calon_mantoe/app/app.dart';
import 'package:calon_mantoe/core/database/database_providers.dart';
import 'package:calon_mantoe/core/network/api_client.dart';
import 'package:calon_mantoe/core/network/api_exception.dart';
import 'package:calon_mantoe/core/permissions/startup_permissions.dart';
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
import 'package:calon_mantoe/features/cashier/application/offline_bootstrapper.dart';
import 'package:calon_mantoe/features/cashier/application/server_history_importer.dart';
import 'package:calon_mantoe/features/cashier/application/printer_providers.dart';
import 'package:calon_mantoe/features/cashier/data/models/pos_menu_product_model.dart';
import 'package:calon_mantoe/features/cashier/data/repositories/api_menu_repository.dart';
import 'package:calon_mantoe/features/cashier/data/models/pos_cart_model.dart';
import 'package:calon_mantoe/features/cashier/data/models/pos_order_model.dart';
import 'package:calon_mantoe/features/cashier/data/repositories/api_cart_repository.dart';
import 'package:calon_mantoe/features/cashier/data/repositories/bluetooth_receipt_printer.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cart_item.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cash_movement.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cashier_session.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cashier_session_print_summary.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cashier_session_summary.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/order_totals.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/place_order_request.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_cart.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_modifier.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_order.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/printer_connection.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/product.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/product_category.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/receipt_logo_format.dart';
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
import 'package:calon_mantoe/features/sync/application/sync_providers.dart';
import 'package:calon_mantoe/features/sync/domain/entities/outbox_entry.dart';
import 'package:calon_mantoe/features/sync/domain/entities/sync_state.dart';
import 'package:calon_mantoe/features/sync/domain/entities/sync_status.dart';
import 'package:calon_mantoe/features/sync/presentation/sync_status_indicator.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'offline/test_database.dart';

void main() {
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

  testWidgets('a failed setup shows the setup card with its reason', (
    tester,
  ) async {
    await tester.pumpWidget(
      _testApp(
        bootstrapper: _FakeBootstrapper([
          const BootstrapResult.failed(
            'Server sedang bermasalah (kode 500). Coba lagi nanti.',
          ),
        ]),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Siapkan mode offline'), findsOneWidget);
    expect(
      find.text(
        'Butuh koneksi internet sekali untuk menyiapkan menu dan sesi kasir di tablet ini.',
      ),
      findsOneWidget,
    );
    expect(
      find.text('Server sedang bermasalah (kode 500). Coba lagi nanti.'),
      findsOneWidget,
    );
    expect(find.text('Coba Lagi'), findsOneWidget);
    expect(find.text('Ganti Store'), findsOneWidget);
    expect(find.text('Keluar'), findsOneWidget);
    expect(find.text('Cari Produk'), findsNothing);
  });

  testWidgets('Keluar on the setup card signs out', (tester) async {
    final authRepository = _FakeAuthRepository();
    await tester.pumpWidget(
      _testApp(
        hasOpenSession: false,
        authRepository: authRepository,
        bootstrapper: _FakeBootstrapper([
          const BootstrapResult.failed('Tidak dapat terhubung ke server POS.'),
        ]),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Keluar'));
    await tester.pumpAndSettle();

    expect(authRepository.logoutCalls, 1);
    expect(find.text('Masuk'), findsOneWidget);
  });

  testWidgets('Ganti Store on the setup card opens the store list', (
    tester,
  ) async {
    await tester.pumpWidget(
      _testApp(
        bootstrapper: _FakeBootstrapper([
          const BootstrapResult.failed('Tidak dapat terhubung ke server POS.'),
        ]),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Ganti Store'));
    await tester.pumpAndSettle();

    expect(find.text('Pilih Store'), findsOneWidget);
  });

  testWidgets('server carts left out of the setup are reported', (
    tester,
  ) async {
    await tester.pumpWidget(
      _testApp(
        bootstrapper: _FakeBootstrapper([
          const BootstrapResult.ready(
            cartsFailure:
                'Keranjang tersimpan di server tidak dapat dimuat (kode 500).',
          ),
        ]),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Cari Produk'), findsOneWidget);
    expect(
      find.text('Keranjang tersimpan di server tidak dapat dimuat (kode 500).'),
      findsOneWidget,
    );
  });

  testWidgets('open session orders left out of the setup are reported', (
    tester,
  ) async {
    const notice =
        'Transaksi sesi kasir yang sedang buka tidak dapat dimuat (kode 500). '
        'Ringkasan kas belum memuat transaksi sebelumnya.';
    await tester.pumpWidget(
      _testApp(
        bootstrapper: _FakeBootstrapper([
          const BootstrapResult.ready(sessionDataFailure: notice),
        ]),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Cari Produk'), findsOneWidget);
    expect(find.text(notice), findsOneWidget);
  });

  testWidgets('Coba Lagi runs the setup again and opens the cashier', (
    tester,
  ) async {
    final bootstrapper = _FakeBootstrapper([
      const BootstrapResult.failed('Tidak dapat terhubung ke server POS.'),
      const BootstrapResult.ready(),
    ]);
    await tester.pumpWidget(_testApp(bootstrapper: bootstrapper));
    await tester.pumpAndSettle();
    expect(bootstrapper.calls, 1);

    await tester.tap(find.text('Coba Lagi'));
    await tester.pumpAndSettle();

    expect(bootstrapper.calls, 2);
    expect(find.text('Siapkan mode offline'), findsNothing);
    expect(find.text('Cari Produk'), findsOneWidget);
  });

  testWidgets('renders transaction screen when session is null', (
    tester,
  ) async {
    await tester.pumpWidget(_testApp(hasOpenSession: false));
    await tester.pumpAndSettle();

    expect(find.text('Cari Produk'), findsOneWidget);
    // The sync strip shifts the stacked phone layout; scroll to the cart.
    await tester.dragFrom(const Offset(40, 100), const Offset(0, -600));
    await tester.pumpAndSettle();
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

  testWidgets('logout is refused while data is pending', (tester) async {
    final authRepository = _FakeAuthRepository();
    await tester.pumpWidget(
      _testApp(
        hasOpenSession: false,
        authRepository: authRepository,
        syncController: _FakeSyncController(
          status: const SyncStatus(network: NetworkState.online, pending: 2),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final scaffold = tester.firstState<ScaffoldState>(find.byType(Scaffold));
    scaffold.openDrawer();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keluar'));
    await tester.pumpAndSettle();

    expect(
      find.text('Masih ada 2 data belum terkirim. Sinkronkan dulu.'),
      findsOneWidget,
    );
    expect(authRepository.logoutCalls, 0);
  });

  testWidgets('logout goes ahead when the server refuses this account', (
    tester,
  ) async {
    final authRepository = _FakeAuthRepository();
    await tester.pumpWidget(
      _testApp(
        hasOpenSession: false,
        authRepository: authRepository,
        syncController: _FakeSyncController(
          status: const SyncStatus(
            network: NetworkState.online,
            pending: 2,
            refused: true,
            lastError: 'user belum terhubung ke employee',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final scaffold = tester.firstState<ScaffoldState>(find.byType(Scaffold));
    scaffold.openDrawer();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keluar'));
    await tester.pumpAndSettle();

    expect(authRepository.logoutCalls, 1);
    expect(find.text('Masuk'), findsOneWidget);
    expect(
      find.text(
        'Server menolak data dari akun ini: user belum terhubung ke employee. '
        '2 data tetap tersimpan di tablet dan dikirim setelah kasir lain masuk.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('a failed logout request still opens the login page', (
    tester,
  ) async {
    final authRepository = _FakeAuthRepository(
      logoutError: const ApiException('Tidak dapat terhubung ke server POS.'),
    );
    await tester.pumpWidget(
      _testApp(hasOpenSession: false, authRepository: authRepository),
    );
    await tester.pumpAndSettle();

    final scaffold = tester.firstState<ScaffoldState>(find.byType(Scaffold));
    scaffold.openDrawer();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keluar'));
    await tester.pumpAndSettle();

    expect(authRepository.logoutCalls, 1);
    expect(find.text('Masuk'), findsOneWidget);
    expect(find.text('Tidak dapat terhubung ke server POS.'), findsNothing);
  });

  testWidgets('logout is refused while rejected data needs attention', (
    tester,
  ) async {
    final authRepository = _FakeAuthRepository();
    await tester.pumpWidget(
      _testApp(
        hasOpenSession: false,
        authRepository: authRepository,
        syncController: _FakeSyncController(
          status: const SyncStatus(
            network: NetworkState.online,
            failed: 1,
            stuck: 1,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final scaffold = tester.firstState<ScaffoldState>(find.byType(Scaffold));
    scaffold.openDrawer();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keluar'));
    await tester.pumpAndSettle();

    expect(
      find.text('Masih ada 2 data belum terkirim. Sinkronkan dulu.'),
      findsOneWidget,
    );
    expect(authRepository.logoutCalls, 0);
  });

  testWidgets('store switch is refused while rejected data needs attention', (
    tester,
  ) async {
    final authRepository = _FakeAuthRepository();
    await tester.pumpWidget(
      _testApp(
        authRepository: authRepository,
        syncController: _FakeSyncController(
          status: const SyncStatus(network: NetworkState.online, failed: 3),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final scaffold = tester.firstState<ScaffoldState>(find.byType(Scaffold));
    scaffold.openDrawer();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ganti Store'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Calon Mantu Cabang'));
    await tester.pumpAndSettle();

    expect(
      find.text('Masih ada 3 data belum terkirim. Sinkronkan dulu.'),
      findsOneWidget,
    );
    expect(authRepository.switchedStoreIds, isEmpty);
  });

  testWidgets('store switch is refused while data is pending', (tester) async {
    final authRepository = _FakeAuthRepository();
    await tester.pumpWidget(
      _testApp(
        authRepository: authRepository,
        syncController: _FakeSyncController(
          status: const SyncStatus(network: NetworkState.online, pending: 2),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final scaffold = tester.firstState<ScaffoldState>(find.byType(Scaffold));
    scaffold.openDrawer();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ganti Store'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Calon Mantu Cabang'));
    await tester.pumpAndSettle();

    expect(
      find.text('Masih ada 2 data belum terkirim. Sinkronkan dulu.'),
      findsOneWidget,
    );
    expect(authRepository.switchedStoreIds, isEmpty);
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
    // The sync strip shifts the stacked phone layout; scroll to the cart.
    await tester.dragFrom(const Offset(40, 100), const Offset(0, -600));
    await tester.pumpAndSettle();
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

  testWidgets('opening the app asks for the startup permissions', (
    tester,
  ) async {
    final permissions = _FakeStartupPermissions();
    await tester.pumpWidget(
      _testApp(authenticated: false, startupPermissions: permissions),
    );
    await tester.pumpAndSettle();

    expect(permissions.calls, 1);
  });

  testWidgets('a signed-in cashier is asked once per app start', (
    tester,
  ) async {
    final permissions = _FakeStartupPermissions();
    await tester.pumpWidget(_testApp(startupPermissions: permissions));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 30));
    await tester.pumpAndSettle();

    expect(permissions.calls, 1);
  });

  group('menu version check', () {
    testWidgets('the cashier asks every 15 seconds whether the menu changed', (
      tester,
    ) async {
      final refresher = _FakeMenuCacheRefresher();
      await tester.pumpWidget(_testApp(menuCacheRefresher: refresher));
      await tester.pumpAndSettle();
      final before = refresher.checks;

      await tester.pump(const Duration(seconds: 15));
      await tester.pump();
      expect(refresher.checks, before + 1);

      await tester.pump(const Duration(seconds: 15));
      await tester.pump();
      expect(refresher.checks, before + 2);
    });

    testWidgets('a changed menu reloads the product list', (tester) async {
      final refresher = _FakeMenuCacheRefresher();
      final menu = _FakeMenuRepository();
      await tester.pumpWidget(
        _testApp(menuCacheRefresher: refresher, menuRepository: menu),
      );
      await tester.pumpAndSettle();
      final reads = menu.getMenuCallCount;

      await tester.pump(const Duration(seconds: 15));
      await tester.pumpAndSettle();
      expect(menu.getMenuCallCount, reads);

      refresher.change = MenuChange.refreshed;
      await tester.pump(const Duration(seconds: 15));
      await tester.pumpAndSettle();
      expect(menu.getMenuCallCount, greaterThan(reads));
    });

    testWidgets(
      'menu checks stop in the background and run at once on return',
      (tester) async {
        final refresher = _FakeMenuCacheRefresher();
        await tester.pumpWidget(_testApp(menuCacheRefresher: refresher));
        await tester.pumpAndSettle();
        final before = refresher.checks;

        // The states a device goes through, in order.
        void moveTo(List<AppLifecycleState> states) {
          for (final state in states) {
            tester.binding.handleAppLifecycleStateChanged(state);
          }
        }

        moveTo(const [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
        ]);
        await tester.pump(const Duration(seconds: 45));
        await tester.pump();
        expect(refresher.checks, before);

        moveTo(const [
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]);
        await tester.pump();
        await tester.pump();
        expect(refresher.checks, before + 1);

        await tester.pump(const Duration(seconds: 15));
        await tester.pump();
        expect(refresher.checks, before + 2);
      },
    );

    testWidgets('nobody signed in means no menu checks', (tester) async {
      final refresher = _FakeMenuCacheRefresher();
      await tester.pumpWidget(
        _testApp(authenticated: false, menuCacheRefresher: refresher),
      );
      await tester.pumpAndSettle();

      await tester.pump(const Duration(seconds: 45));
      await tester.pump();

      expect(refresher.checks, 0);
    });
  });

  group('server history', () {
    Future<void> openScreen(WidgetTester tester, IconData icon) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(icon).first);
      await tester.pumpAndSettle();
    }

    testWidgets('opening Riwayat brings in the server history', (tester) async {
      final orders = <PosOrder>[];
      final importer = _FakeServerHistoryImporter(
        onImport: () {
          orders.add(_fakeOrders.first);
          return 1;
        },
      );
      await tester.pumpWidget(
        _testApp(
          orderRepository: _FakeOrderRepository(orders: orders),
          serverHistoryImporter: importer,
        ),
      );

      await openScreen(tester, Icons.receipt_long_outlined);

      expect(importer.calls, 1);
      expect(find.textContaining('ORD-101'), findsWidgets);
    });

    testWidgets('a server refusal is noted on Riwayat', (tester) async {
      await tester.pumpWidget(
        _testApp(
          serverHistoryImporter: _FakeServerHistoryImporter(
            error: const ApiException('Server error', statusCode: 500),
          ),
        ),
      );

      await openScreen(tester, Icons.receipt_long_outlined);

      expect(
        find.text('Riwayat dari server belum termuat (kode 500).'),
        findsOneWidget,
      );
    });

    testWidgets('being offline adds no notice on Riwayat', (tester) async {
      await tester.pumpWidget(
        _testApp(
          serverHistoryImporter: _FakeServerHistoryImporter(
            error: const ApiException('Tidak ada koneksi internet.'),
          ),
        ),
      );

      await openScreen(tester, Icons.receipt_long_outlined);

      expect(find.textContaining('belum termuat'), findsNothing);
      expect(find.textContaining('ORD-101'), findsWidgets);
    });

    testWidgets('a server refusal is noted on Rekap Kas', (tester) async {
      final importer = _FakeServerHistoryImporter(
        error: const ApiException('Server error', statusCode: 503),
      );
      await tester.pumpWidget(_testApp(serverHistoryImporter: importer));

      await openScreen(tester, Icons.account_balance_wallet_outlined);

      expect(importer.calls, 1);
      expect(
        find.text('Riwayat dari server belum termuat (kode 503).'),
        findsOneWidget,
      );
    });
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

  testWidgets('Riwayat finds an order by its temporary number', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    PosOrder order(int id, String number, String temporary, String customer) {
      return PosOrder(
        id: id,
        orderNumber: number,
        clientOrderNumber: temporary,
        customerName: customer,
        subtotal: 22000,
        discount: 0,
        totalAmount: 22000,
        paymentMethod: 'cash',
        paymentStatus: 'paid',
        orderStatus: 'preparing',
        cashierSessionId: 7,
        createdAt: '2026-10-11T03:00:00.000Z',
        details: const [],
      );
    }

    await tester.pumpWidget(
      _testApp(
        orderRepository: _FakeOrderRepository(
          orders: [
            // Synced: the server number replaced the temporary one.
            order(1, 'ORD-20261011-0001', 'T1-261011-0001', 'Andi'),
            order(2, 'ORD-20261011-0002', 'T1-261011-0002', 'Budi'),
            // Not synced yet: both numbers are the temporary one.
            order(3, 'T1-261011-0003', 'T1-261011-0003', 'Citra'),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.receipt_long_outlined).first);
    await tester.pumpAndSettle();

    expect(find.text('Struk: T1-261011-0001'), findsOneWidget);
    expect(find.text('Struk: T1-261011-0002'), findsOneWidget);
    expect(find.text('Struk: T1-261011-0003'), findsNothing);

    final search = find.widgetWithText(
      TextField,
      'Cari nomor transaksi atau pelanggan',
    );
    await tester.enterText(search, 't1-261011-0001');
    await tester.pumpAndSettle();
    expect(find.text('ORD-20261011-0001'), findsOneWidget);
    expect(find.text('ORD-20261011-0002'), findsNothing);
    expect(find.text('T1-261011-0003'), findsNothing);

    await tester.enterText(search, 'BUDI');
    await tester.pumpAndSettle();
    expect(find.text('ORD-20261011-0002'), findsOneWidget);
    expect(find.text('ORD-20261011-0001'), findsNothing);

    await tester.enterText(search, 'ord-20261011-0001');
    await tester.pumpAndSettle();
    expect(find.text('ORD-20261011-0001'), findsOneWidget);
    expect(find.text('ORD-20261011-0002'), findsNothing);

    await tester.enterText(search, 'tidak ada');
    await tester.pumpAndSettle();
    expect(find.text('Transaksi tidak ditemukan.'), findsOneWidget);

    await tester.enterText(search, '0001');
    await tester.pumpAndSettle();
    await tester.tap(find.text('ORD-20261011-0001'));
    await tester.pumpAndSettle();

    expect(find.text('Detail Transaksi'), findsOneWidget);
    expect(find.text('Struk'), findsOneWidget);
    expect(find.text('T1-261011-0001'), findsOneWidget);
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

    final orderRepository = _FakeOrderRepository();
    await tester.pumpWidget(_testApp(orderRepository: orderRepository));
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
    final placed = orderRepository.lastPlaced!;
    expect(placed.paymentMethod, 'cash');
    expect(placed.amountPaid, 22000);
    expect(placed.discount, 0);
    expect(placed.orderType, 'takeaway');
    expect(placed.items, hasLength(1));
    expect(placed.items.single.quantity, 2);
    expect(placed.items.single.product.name, 'Jeruk Yakult');
    expect(find.text('Struk'), findsOneWidget);
    expect(find.text('T1-261011-0001'), findsOneWidget);
  });

  testWidgets('item notes appear in cart and receipt', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final orderRepository = _FakeOrderRepository();
    await tester.pumpWidget(_testApp(orderRepository: orderRepository));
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
    expect(orderRepository.lastPlaced!.items.single.notes, 'less ice');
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

    final orderRepository = _FakeOrderRepository();
    await tester.pumpWidget(_testApp(orderRepository: orderRepository));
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
    final placed = orderRepository.lastPlaced!;
    expect(placed.paymentMethod, 'transfer');
    expect(placed.amountPaid, isNull);
    expect(placed.items.single.product.name, 'Jeruk Yakult');
  });

  testWidgets('payment screen shows the totals the order stores', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final orderRepository = _FakeOrderRepository();

    await tester.pumpWidget(_testApp(orderRepository: orderRepository));
    await tester.pumpAndSettle();
    await _openManualTab(tester);
    for (final key in ['1', '2', '5', '0']) {
      await tester.tap(find.text(key).first);
      await tester.pumpAndSettle();
    }
    expect(find.text('Rp1.250'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.add_shopping_cart_outlined));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Deskripsi'),
      'Kopi',
    );
    await tester.tap(
      find.descendant(of: find.byType(Dialog), matching: find.text('Simpan')),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Bayar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Persen'));
    await tester.pumpAndSettle();
    // 15% of 1250 is 187.5.
    await tester.enterText(
      find.widgetWithText(TextField, 'Persentase diskon'),
      '15',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Nominal uang diterima'),
      '2000',
    );
    await tester.pumpAndSettle();

    expect(find.text('Diskon dihitung: Rp188'), findsOneWidget);
    expect(find.text('-Rp188'), findsOneWidget);
    expect(find.text('Rp1.062'), findsOneWidget);
    expect(find.text('Rp938'), findsOneWidget);

    await tester.ensureVisible(find.text('Simpan Pembayaran Tunai'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Simpan Pembayaran Tunai'));
    await tester.pumpAndSettle();

    final placed = orderRepository.lastPlaced!;
    final stored = OrderTotals.compute(
      items: placed.items,
      discount: placed.discount,
      paymentMethod: placed.paymentMethod,
      amountPaid: placed.amountPaid,
    );
    expect(placed.discount, 188);
    expect(stored.discount, 188);
    expect(stored.total, 1062);
    expect(stored.changeAmount, 938);
  });

  /// Puts a manual Rp10.000 item in the cart and opens the payment screen.
  Future<void> openPaymentForTenThousand(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_testApp());
    await tester.pumpAndSettle();
    await _openManualTab(tester);
    for (final key in ['1', '0', '0', '0', '0']) {
      await tester.tap(find.text(key).first);
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byIcon(Icons.add_shopping_cart_outlined));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Deskripsi'),
      'Kopi',
    );
    await tester.tap(
      find.descendant(of: find.byType(Dialog), matching: find.text('Simpan')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bayar'));
    await tester.pumpAndSettle();
  }

  VoidCallback? payButtonAction(WidgetTester tester) {
    return tester
        .widget<FilledButton>(
          find.ancestor(
            of: find.text('Simpan Pembayaran Tunai'),
            matching: find.byType(FilledButton),
          ),
        )
        .onPressed;
  }

  testWidgets('a decimal percent discount keeps its decimals', (tester) async {
    await openPaymentForTenThousand(tester);
    await tester.tap(find.text('Persen'));
    await tester.pumpAndSettle();

    // 7.5% of Rp10.000, typed with a comma or a dot.
    for (final input in ['7,5', '7.5']) {
      await tester.enterText(
        find.widgetWithText(TextField, 'Persentase diskon'),
        input,
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Diskon dihitung: Rp750'),
        findsOneWidget,
        reason: input,
      );
      expect(find.text('Rp9.250'), findsWidgets, reason: input);
    }
  });

  testWidgets('a mistyped percent blocks payment instead of becoming zero', (
    tester,
  ) async {
    await openPaymentForTenThousand(tester);
    await tester.enterText(
      find.widgetWithText(TextField, 'Nominal uang diterima'),
      '20000',
    );
    await tester.tap(find.text('Persen'));
    await tester.pumpAndSettle();

    for (final input in ['7,,5', '7,5,0', '5.,', ',']) {
      await tester.enterText(
        find.widgetWithText(TextField, 'Persentase diskon'),
        input,
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Format persen tidak valid. Contoh: 7,5'),
        findsOneWidget,
        reason: input,
      );
      expect(payButtonAction(tester), isNull, reason: input);
    }

    // A trailing or leading decimal mark is still a number.
    for (final (input, discount) in [('7,', 'Rp700'), (',5', 'Rp50')]) {
      await tester.enterText(
        find.widgetWithText(TextField, 'Persentase diskon'),
        input,
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Diskon dihitung: $discount'),
        findsOneWidget,
        reason: input,
      );
      expect(payButtonAction(tester), isNotNull, reason: input);
    }
  });

  testWidgets('discount fields take only digits and decimal marks', (
    tester,
  ) async {
    await openPaymentForTenThousand(tester);

    await tester.enterText(
      find.widgetWithText(TextField, 'Nominal diskon'),
      '-1.5a00',
    );
    await tester.pumpAndSettle();
    expect(find.text('Diskon dihitung: Rp1.500'), findsOneWidget);

    await tester.tap(find.text('Persen'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Persentase diskon'),
      '-5%',
    );
    await tester.pumpAndSettle();
    expect(find.text('Diskon dihitung: Rp500'), findsOneWidget);
  });

  testWidgets('dine-in checkout sends table label and customer name', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final orderRepository = _FakeOrderRepository();

    await tester.pumpWidget(_testApp(orderRepository: orderRepository));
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

    final placed = orderRepository.lastPlaced!;
    expect(placed.orderType, 'dine_in_cashier');
    expect(placed.tableLabel, 'Meja 01');
    expect(placed.customerName, 'Pelanggan Meja 3');
    expect(placed.paymentMethod, 'qris');
    expect(placed.amountPaid, isNull);
    expect(placed.sessionId, 7);
    expect(placed.storeId, 1);
    expect(find.text('Meja'), findsOneWidget);
    expect(find.text('Meja 01'), findsOneWidget);
    expect(find.text('Pemesan'), findsOneWidget);
    expect(find.text('Pelanggan Meja 3'), findsOneWidget);
  });

  testWidgets('payment fields stop at the backend text limits', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final orderRepository = _FakeOrderRepository();

    await tester.pumpWidget(_testApp(orderRepository: orderRepository));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Jeruk Yakult').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bayar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dine-In Kasir'));
    await tester.pumpAndSettle();

    final table = find.widgetWithText(TextField, 'Label meja, contoh: Meja 01');
    final customer = find.widgetWithText(TextField, 'Nama customer (opsional)');
    await tester.enterText(table, 'M' * 150);
    await tester.enterText(customer, 'C' * 300);
    await tester.pumpAndSettle();

    expect(tester.widget<TextField>(table).controller!.text, 'M' * 100);
    expect(tester.widget<TextField>(customer).controller!.text, 'C' * 255);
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

  ProviderContainer cartContainer() {
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(
          () => _FakeAuthController(authenticated: true),
        ),
        cartRepositoryProvider.overrideWith((ref) => _FakeCartRepository()),
        syncControllerProvider.overrideWith(_FakeSyncController.new),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  test('reloading the carts keeps the order being built', () async {
    final container = cartContainer();
    await container.read(authControllerProvider.future);
    final controller = container.read(cartControllerProvider.notifier);
    await controller.load();
    await controller.addProduct(_fakeProducts.first);

    // Opening Keranjang or pulling to refresh reloads the carts.
    await controller.load(force: true);

    final cart = container.read(cartControllerProvider);
    expect(cart.items, hasLength(1));
    expect(cart.selectedCartId, isNull);
  });

  test('reloading keeps the selected cart and its unsaved changes', () async {
    final container = cartContainer();
    await container.read(authControllerProvider.future);
    final controller = container.read(cartControllerProvider.notifier);
    await controller.createCart('Meja 4');
    final selected = container.read(cartControllerProvider).selectedCartId;
    await controller.addProduct(_fakeProducts.first);

    await controller.load(force: true);

    final cart = container.read(cartControllerProvider);
    expect(cart.selectedCartId, selected);
    expect(cart.items, hasLength(1));
    expect(cart.carts.map((c) => c.name), ['Meja 4']);
  });

  test('paying a saved cart clears the selection and active items', () async {
    final orderRepository = _FakeOrderRepository();
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(
          () => _FakeAuthController(authenticated: true),
        ),
        cashierSessionRepositoryProvider.overrideWith(
          (ref) => _FakeCashierSessionRepository(hasOpenSession: true),
        ),
        cartRepositoryProvider.overrideWith((ref) => _FakeCartRepository()),
        orderRepositoryProvider.overrideWith((ref) => orderRepository),
        syncControllerProvider.overrideWith(_FakeSyncController.new),
      ],
    );
    addTearDown(container.dispose);
    await container.read(authControllerProvider.future);
    await container.read(currentCashierSessionProvider.future);
    final controller = container.read(cartControllerProvider.notifier);
    await controller.createCart('Meja 5');
    await controller.createCart('Meja 4');
    final paidCartId = container.read(cartControllerProvider).selectedCartId;
    await controller.addProduct(_fakeProducts.first);

    await controller.checkout(paymentMethod: 'qris', amountPaid: 0);

    expect(orderRepository.lastPlaced!.savedCartId, paidCartId);
    final cart = container.read(cartControllerProvider);
    expect(cart.carts.map((c) => c.name), ['Meja 5']);
    expect(cart.selectedCartId, isNull);
    expect(cart.items, isEmpty);
    expect(cart.isCheckingOut, isFalse);
  });

  test('checkout and cashier session writes nudge the sync', () async {
    final syncController = _FakeSyncController();
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(
          () => _FakeAuthController(authenticated: true),
        ),
        authRepositoryProvider.overrideWith((ref) => _FakeAuthRepository()),
        cashierSessionRepositoryProvider.overrideWith(
          (ref) => _FakeCashierSessionRepository(hasOpenSession: false),
        ),
        cartRepositoryProvider.overrideWith((ref) => _FakeCartRepository()),
        orderRepositoryProvider.overrideWith((ref) => _FakeOrderRepository()),
        syncControllerProvider.overrideWith(() => syncController),
      ],
    );
    addTearDown(container.dispose);
    await container.read(authControllerProvider.future);
    await container.read(currentCashierSessionProvider.future);
    final session = container.read(currentCashierSessionProvider.notifier);
    final cart = container.read(cartControllerProvider.notifier);

    await session.openSession(openingCash: 500000);
    expect(syncController.nudgeCount, 1);

    await session.addCashMovement(type: 'cash_in', amount: 50000);
    expect(syncController.nudgeCount, 2);

    await cart.addProduct(_fakeProducts.first);
    await cart.checkout(paymentMethod: 'qris', amountPaid: 0);
    expect(syncController.nudgeCount, 3);

    await session.closeSession(closingCash: 550000);
    expect(syncController.nudgeCount, 4);
  });

  testWidgets('top bar shows the sync status label', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _testApp(
        syncController: _FakeSyncController(
          status: const SyncStatus(network: NetworkState.offline, pending: 12),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.receipt_long_outlined).first);
    await tester.pumpAndSettle();

    expect(find.text('Offline · 12 menunggu'), findsOneWidget);
    expect(find.byIcon(Icons.cloud_off_outlined), findsOneWidget);
  });

  testWidgets('transaction screen shows the sync status label', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _testApp(
        syncController: _FakeSyncController(
          status: const SyncStatus(network: NetworkState.offline, pending: 12),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // The Hapus row may be too narrow for the words: the icon stays, and
    // the full label is in the tooltip.
    expect(find.byIcon(Icons.cloud_off_outlined), findsOneWidget);
    expect(find.byTooltip('Offline · 12 menunggu'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'tablet transaction screen puts the sync status in the Hapus row',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(_testApp());
      await tester.pumpAndSettle();

      final status = tester.getRect(find.byType(SyncStatusIndicator));
      final hapus = tester.getRect(
        find.widgetWithText(OutlinedButton, 'Hapus'),
      );
      final firstIcon = tester.getRect(find.byIcon(Icons.percent));
      expect((status.center.dy - hapus.center.dy).abs(), lessThan(2));
      expect(status.right, lessThanOrEqualTo(firstIcon.left));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('the narrowest tablet keeps the Hapus row in one line', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _testApp(
        syncController: _FakeSyncController(
          status: const SyncStatus(
            network: NetworkState.offline,
            pending: 12,
            failed: 3,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final status = tester.getRect(find.byType(SyncStatusIndicator));
    final hapus = tester.getRect(find.widgetWithText(OutlinedButton, 'Hapus'));
    expect((status.center.dy - hapus.center.dy).abs(), lessThan(2));
    expect(
      find.byTooltip('Offline · 12 menunggu. 3 perlu perhatian'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('phone transaction screen keeps the sync status above products', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_testApp());
    await tester.pumpAndSettle();

    final status = tester.getRect(find.byType(SyncStatusIndicator));
    final search = tester.getRect(find.text('Cari Produk'));
    expect(status.bottom, lessThanOrEqualTo(search.top));
  });

  testWidgets('phone transaction screen shows the sync status icon', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _testApp(
        syncController: _FakeSyncController(
          status: const SyncStatus(network: NetworkState.offline, pending: 12),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.cloud_off_outlined), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('opening the cashier builds the sync controller', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final sync = _FakeSyncController();
    await tester.pumpWidget(_testApp(syncController: sync));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.inventory_2_outlined).first);
    await tester.pumpAndSettle();

    expect(sync.buildCount, 1);
  });

  for (final width in [1024.0, 1280.0]) {
    for (final expanded in [false, true]) {
      testWidgets('transaction sync status stays in the Hapus row at $width px '
          '(sidebar ${expanded ? 'expanded' : 'collapsed'}) with attention', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          _testApp(
            syncController: _FakeSyncController(
              status: const SyncStatus(
                network: NetworkState.offline,
                pending: 12,
                failed: 2,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        if (expanded) {
          final errors = await _captureErrors(() async {
            await tester.tap(find.byTooltip('Buka sidebar'));
            await tester.pumpAndSettle();
          });
          // The cart header already overflows by a pixel or so at 1024 px with
          // the sidebar open (before the sync work too). Nothing else may.
          for (final error in errors) {
            final text = error.toString();
            expect(text, contains('overflowed by'));
            expect(text, contains('cart_screen.dart:213:'));
            expect(text, isNot(contains('sync_')));
          }
        }

        final indicator = find.byType(SyncStatusIndicator);
        expect(indicator, findsOneWidget);
        final icons = find.descendant(
          of: indicator,
          matching: find.byType(Icon),
        );
        // With no room left (1024 px, sidebar open) the indicator draws
        // nothing rather than covering the buttons.
        if (icons.evaluate().isNotEmpty) {
          final status = tester.getRect(icons.first);
          final hapus = tester.getRect(
            find.widgetWithText(OutlinedButton, 'Hapus'),
          );
          expect((status.center.dy - hapus.center.dy).abs(), lessThan(2));
          expect(
            find.byTooltip('Offline · 12 menunggu. 2 perlu perhatian'),
            findsOneWidget,
          );
        }
        expect(
          find.descendant(of: indicator, matching: find.byType(FittedBox)),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('a 1280 px tablet shows the sync counts in the Hapus row', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _testApp(
        syncController: _FakeSyncController(
          status: const SyncStatus(
            network: NetworkState.offline,
            pending: 12,
            failed: 2,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final indicator = find.byType(SyncStatusIndicator);
    expect(
      find.descendant(of: indicator, matching: find.text('12')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: indicator, matching: find.text('2')),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.cloud_off_outlined), findsOneWidget);
    expect(find.byIcon(Icons.error_outline), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('sync indicator modes', () {
    test('syncIndicatorMode prefers words over the attention text', () {
      SyncIndicatorMode mode(double slot) =>
          syncIndicatorMode(slotWidth: slot, fullWidth: 300, mediumWidth: 200);

      expect(mode(300), SyncIndicatorMode.full);
      expect(mode(500), SyncIndicatorMode.full);
      expect(mode(299.9), SyncIndicatorMode.medium);
      expect(mode(200), SyncIndicatorMode.medium);
      expect(mode(199.9), SyncIndicatorMode.iconsOnly);
      expect(mode(0), SyncIndicatorMode.iconsOnly);
    });

    test('syncIndicatorMode keeps the counts before dropping to icons', () {
      SyncIndicatorMode mode(double slot) => syncIndicatorMode(
        slotWidth: slot,
        fullWidth: 300,
        mediumWidth: 200,
        compactWidth: 120,
      );

      expect(mode(199.9), SyncIndicatorMode.compact);
      expect(mode(120), SyncIndicatorMode.compact);
      expect(mode(119.9), SyncIndicatorMode.iconsOnly);
    });

    test('without attention full and medium are the same width', () {
      expect(
        syncIndicatorMode(slotWidth: 250, fullWidth: 250, mediumWidth: 250),
        SyncIndicatorMode.full,
      );
      expect(
        syncIndicatorMode(slotWidth: 249, fullWidth: 250, mediumWidth: 250),
        SyncIndicatorMode.iconsOnly,
      );
    });

    // Ahem: label 21 glyphs of 14 px; full width about 616, medium about 392,
    // both icons 70.
    Future<void> pumpSlot(WidgetTester tester, double slot) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            syncControllerProvider.overrideWith(
              () => _FakeSyncController(
                status: const SyncStatus(
                  network: NetworkState.offline,
                  pending: 12,
                  failed: 2,
                ),
              ),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: slot,
                  child: const Align(
                    alignment: Alignment.centerRight,
                    child: SyncStatusIndicator(),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    const tooltip = 'Offline · 12 menunggu. 2 perlu perhatian';

    testWidgets('full slot shows both texts', (tester) async {
      await pumpSlot(tester, 700);
      expect(find.text('Offline · 12 menunggu'), findsOneWidget);
      expect(find.text('2 perlu perhatian'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('medium slot keeps the words and shows only the count', (
      tester,
    ) async {
      await pumpSlot(tester, 420);
      expect(find.text('Offline · 12 menunggu'), findsOneWidget);
      expect(find.text('2 perlu perhatian'), findsNothing);
      expect(find.text('2'), findsOneWidget);
      expect(find.byTooltip(tooltip), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a slot too narrow for words shows the icons with counts', (
      tester,
    ) async {
      await pumpSlot(tester, 200);
      expect(find.text('Offline · 12 menunggu'), findsNothing);
      expect(find.text('12'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      expect(find.byIcon(Icons.cloud_off_outlined), findsOneWidget);
      expect(find.byIcon(Icons.error_outline), findsOneWidget);
      expect(find.byTooltip(tooltip), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('narrow slot shows both icons without words', (tester) async {
      await pumpSlot(tester, 100);
      expect(find.text('Offline · 12 menunggu'), findsNothing);
      expect(find.text('12'), findsNothing);
      expect(find.byIcon(Icons.cloud_off_outlined), findsOneWidget);
      expect(find.byIcon(Icons.error_outline), findsOneWidget);
      expect(find.byTooltip(tooltip), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a slot without room for an icon shows nothing', (
      tester,
    ) async {
      await pumpSlot(tester, 30);
      expect(find.byIcon(Icons.cloud_off_outlined), findsNothing);
      expect(find.byIcon(Icons.error_outline), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tiny slot keeps only the attention icon', (tester) async {
      await pumpSlot(tester, 50);
      expect(find.byIcon(Icons.cloud_off_outlined), findsNothing);
      expect(find.byIcon(Icons.error_outline), findsOneWidget);
      expect(find.byTooltip(tooltip), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  for (final width in [600.0, 800.0]) {
    testWidgets('stock, absen and struk bars do not overflow at $width px', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _testApp(
          syncController: _FakeSyncController(
            status: const SyncStatus(
              network: NetworkState.offline,
              pending: 12,
              failed: 2,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      Future<void> openFromDrawer(String label) async {
        final scaffold = tester.state<ScaffoldState>(
          find.byType(Scaffold).first,
        );
        scaffold.openDrawer();
        await tester.pumpAndSettle();
        await tester.tap(find.text(label).last);
        await tester.pumpAndSettle();
      }

      await openFromDrawer('Stock');
      expect(find.text('Stock'), findsWidgets);
      expect(tester.takeException(), isNull);

      await openFromDrawer('Absen');
      expect(tester.takeException(), isNull);

      // Struk: pay an order so the receipt screen opens.
      await openFromDrawer('Transaksi');
      await tester.tap(find.text('Jeruk Yakult').first);
      await tester.pumpAndSettle();
      await tester.dragFrom(const Offset(40, 130), const Offset(0, -700));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bayar'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, '11000');
      await tester.ensureVisible(find.text('Simpan Pembayaran Tunai'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Simpan Pembayaran Tunai'));
      await tester.pumpAndSettle();
      expect(find.text('Struk Pembayaran'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }

  /// Pays one Jeruk Yakult in cash from the tablet Transaksi screen, which
  /// opens the Struk screen.
  Future<void> payToReceipt(WidgetTester tester) async {
    await tester.tap(find.text('Jeruk Yakult').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bayar'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '11000');
    await tester.ensureVisible(find.text('Simpan Pembayaran Tunai'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Simpan Pembayaran Tunai'));
    await tester.pumpAndSettle();
    expect(find.text('Struk Pembayaran'), findsWidgets);
  }

  const printerPills = {
    'connected': 'Terhubung Bluetooth',
    'disconnected': 'Belum Terhubung',
    'checking': 'Memeriksa Printer',
  };
  for (final width in [320.0, 360.0, 393.0, 412.0]) {
    for (final MapEntry(key: printerState, value: pill)
        in printerPills.entries) {
      testWidgets('struk bar does not overflow at $width px with attention '
          '(printer $printerState)', (tester) async {
        // Pay on a tablet (the cart is out of reach on a phone), then shrink.
        tester.view.physicalSize = const Size(1200, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        _useRobotoLikeTextWidths(tester);

        final printer = _FakePrinterController(
          connected: printerState == 'connected',
        );
        await tester.pumpWidget(
          _testApp(
            printerController: printer,
            syncController: _FakeSyncController(
              status: const SyncStatus(
                network: NetworkState.offline,
                pending: 12,
                failed: 2,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await payToReceipt(tester);
        final checking = printerState == 'checking';
        if (checking) {
          printer.startChecking();
          await tester.pump();
        }

        final errors = await _captureErrors(() async {
          tester.view.physicalSize = Size(width, 900);
          if (checking) {
            // The spinner in the pill never settles.
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 300));
          } else {
            await tester.pumpAndSettle();
          }
          expect(find.text(pill), findsOneWidget);
          expect(find.byIcon(Icons.error_outline), findsWidgets);
        });
        expect(_errorsInBars(errors, receipt: true), isEmpty);
      });
    }
  }

  for (final status in const [
    SyncStatus(network: NetworkState.offline, pending: 12, failed: 2),
    SyncStatus(network: NetworkState.online, pending: 123, failed: 12),
  ]) {
    testWidgets('struk bar keeps the sync words at 1024 px with the sidebar '
        'open (${status.label})', (tester) async {
      // The open sidebar (220 px) leaves 704 px for the bar's flexible items.
      // With Roboto-like widths the words and the attention count need about
      // 240 to 250 px: more than a third of that, less than half.
      tester.view.physicalSize = const Size(1024, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      _useRobotoLikeTextWidths(tester);

      await tester.pumpWidget(
        _testApp(syncController: _FakeSyncController(status: status)),
      );
      await tester.pumpAndSettle();
      await payToReceipt(tester);
      final errors = await _captureErrors(() async {
        await tester.tap(find.byTooltip('Buka sidebar'));
        await tester.pumpAndSettle();
      });

      expect(find.byTooltip('Tutup sidebar'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(SyncStatusIndicator),
          matching: find.text(status.label),
        ),
        findsOneWidget,
      );
      expect(find.text('Terhubung Bluetooth'), findsOneWidget);
      expect(_errorsInBars(errors, receipt: true), isEmpty);
    });
  }

  for (final width in [320.0, 360.0, 412.0]) {
    testWidgets(
      'detail kas and produk bars do not overflow at $width px with attention',
      (tester) async {
        // The history row of Detail Kas cannot be tapped on a phone (its
        // padding is 188 px each side), so open the screens on a tablet and
        // shrink the surface afterwards; the screens keep their state.
        tester.view.physicalSize = const Size(1200, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        _useRobotoLikeTextWidths(tester);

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
              employeeName: 'Sari Kasir',
            ),
          ],
        );
        await tester.pumpWidget(
          _testApp(
            cashierSessionRepository: repository,
            syncController: _FakeSyncController(
              status: const SyncStatus(
                network: NetworkState.offline,
                pending: 12,
                failed: 2,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        Future<void> resize(double w) async {
          tester.view.physicalSize = Size(w, 900);
          await tester.pumpAndSettle();
        }

        final errors = await _captureErrors(() async {
          await tester.tap(
            find.byIcon(Icons.account_balance_wallet_outlined).first,
          );
          await tester.pumpAndSettle();
          await tester.tap(find.text('Sari Kasir'));
          await tester.pumpAndSettle();
          await resize(width);
          expect(find.text('Detail Kas'), findsOneWidget);
          expect(find.text('Refresh'), findsOneWidget);
          expect(find.text('Cetak'), findsOneWidget);
          // The attention icon always stays; the status icon too unless the slot
          // is tiny.
          expect(find.byIcon(Icons.error_outline), findsOneWidget);

          await resize(1200);
          await tester.tap(find.byIcon(Icons.point_of_sale_outlined).first);
          await tester.pumpAndSettle();
          await tester.tap(find.byTooltip('Produk').first);
          await tester.pumpAndSettle();
          await resize(width);
          expect(find.byTooltip('Produk terhapus'), findsOneWidget);
          // The attention icon always stays; the status icon too unless the slot
          // is tiny.
          expect(find.byIcon(Icons.error_outline), findsOneWidget);
        });
        // The product list rows overflow with the wide test font on a phone
        // (not the bars); only errors raised by a top bar fail the test.
        expect(_errorsInBars(errors), isEmpty);
      },
    );
  }

  testWidgets('produk bar does not overflow at 900 px with the sidebar open', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _testApp(
        syncController: _FakeSyncController(
          status: const SyncStatus(
            network: NetworkState.offline,
            pending: 12,
            failed: 2,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Buka sidebar'));
    await tester.pumpAndSettle();
    await tester.dragFrom(const Offset(300, 130), const Offset(0, -700));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Produk').first);
    await tester.pumpAndSettle();

    expect(find.byTooltip('Produk terhapus'), findsOneWidget);
    expect(find.byIcon(Icons.cloud_off_outlined), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  Future<void> pumpRiwayat(WidgetTester tester, double width) async {
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      _testApp(
        syncController: _FakeSyncController(
          status: const SyncStatus(
            network: NetworkState.offline,
            pending: 12,
            failed: 2,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.receipt_long_outlined).first);
    await tester.pumpAndSettle();
  }

  testWidgets('top bar paints the full label at normal size when it fits', (
    tester,
  ) async {
    await pumpRiwayat(tester, 1600);

    final label = find.text('Offline · 12 menunggu');
    final attention = find.text('2 perlu perhatian');
    expect(label, findsOneWidget);
    expect(attention, findsOneWidget);
    // Painted rects (global transforms): Ahem glyphs are 14 px squares and
    // the line is at least as tall as the font.
    final labelRect = tester.getRect(label);
    expect(labelRect.height, greaterThanOrEqualTo(14));
    expect(labelRect.width, closeTo('Offline · 12 menunggu'.length * 14.0, 8));
    expect(
      tester.getRect(attention).width,
      closeTo('2 perlu perhatian'.length * 14.0, 8),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('top bar keeps the status words and shortens the attention', (
    tester,
  ) async {
    await pumpRiwayat(tester, 1100);

    final label = find.text('Offline · 12 menunggu');
    expect(label, findsOneWidget);
    expect(find.text('2 perlu perhatian'), findsNothing);
    expect(find.text('2'), findsOneWidget);
    final labelRect = tester.getRect(label);
    expect(labelRect.height, greaterThanOrEqualTo(14));
    expect(labelRect.width, closeTo('Offline · 12 menunggu'.length * 14.0, 8));
    expect(
      find.byTooltip('Offline · 12 menunggu. 2 perlu perhatian'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('sync indicator shows attention count and opens the panel', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(2000, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _testApp(
        syncController: _FakeSyncController(
          status: const SyncStatus(
            network: NetworkState.online,
            failed: 2,
            stuck: 1,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.receipt_long_outlined).first);
    await tester.pumpAndSettle();

    expect(find.text('3 perlu perhatian'), findsOneWidget);
    await tester.tap(find.text('Online · tersinkron'));
    await tester.pumpAndSettle();

    expect(find.text('Sinkronisasi'), findsOneWidget);
    expect(find.text('Belum pernah tersinkron'), findsOneWidget);
  });

  testWidgets('sync panel shows the last sync in WIB and pending per type', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _testApp(
        syncController: _FakeSyncController(
          status: SyncStatus(
            network: NetworkState.online,
            pending: 6,
            lastSyncedAt: DateTime.utc(2026, 10, 11, 7, 5),
            lastError: 'Server sibuk.',
            pendingByType: const {
              SyncEntryType.order: 3,
              SyncEntryType.cashMovement: 1,
              SyncEntryType.sessionOpen: 1,
              SyncEntryType.sessionClose: 1,
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _openSyncPanel(tester, 'Online · 6 menunggu');

    expect(
      find.text('Terakhir tersinkron: Minggu, 11 Okt 2026 14:05 WIB'),
      findsOneWidget,
    );
    expect(find.text('Kendala terakhir: Server sibuk.'), findsOneWidget);
    expect(find.text('Order'), findsOneWidget);
    expect(find.text('Uang masuk/keluar'), findsOneWidget);
    expect(find.text('Sesi kasir'), findsOneWidget);
    expect(
      find.descendant(of: find.byType(Dialog), matching: find.text('3')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byType(Dialog), matching: find.text('2')),
      findsOneWidget,
    );
  });

  testWidgets('the indicator shows data of other stores as waiting', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _testApp(
        syncController: _FakeSyncController(
          status: const SyncStatus(
            network: NetworkState.online,
            otherStores: 4,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.receipt_long_outlined).first);
    await tester.pumpAndSettle();

    expect(find.text('Online · 4 menunggu'), findsOneWidget);
    expect(find.byIcon(Icons.cloud_upload_outlined), findsOneWidget);
    expect(find.byIcon(Icons.cloud_done_outlined), findsNothing);
  });

  testWidgets('sync panel counts what other stores still have to send', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _testApp(
        syncController: _FakeSyncController(
          status: const SyncStatus(
            network: NetworkState.online,
            otherStores: 4,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _openSyncPanel(tester, 'Online · 4 menunggu');

    expect(find.text('Data toko lain'), findsOneWidget);
    expect(
      find.descendant(of: find.byType(Dialog), matching: find.text('4')),
      findsOneWidget,
    );
  });

  testWidgets('sync panel retries and ignores attention items', (tester) async {
    tester.view.physicalSize = const Size(2000, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final sync = _FakeSyncController(
      status: const SyncStatus(network: NetworkState.online, failed: 1),
      attentionEntries: [_attentionEntry(5)],
    );
    await tester.pumpWidget(_testApp(syncController: sync));
    await tester.pumpAndSettle();
    await _openSyncPanel(tester, 'Online · tersinkron');

    expect(find.text('Perlu perhatian'), findsOneWidget);
    expect(find.text('Order T1-261011-0001'), findsOneWidget);
    expect(find.text('Stok tidak cukup.'), findsOneWidget);

    await tester.tap(find.text('Coba Lagi'));
    await tester.pumpAndSettle();
    expect(sync.retriedIds, [5]);
    expect(sync.attentionCalls, 2);

    await tester.tap(find.text('Abaikan'));
    await tester.pumpAndSettle();
    expect(
      find.text('Data ini tidak akan dikirim ke server. Lanjutkan?'),
      findsOneWidget,
    );
    expect(sync.ignoredIds, isEmpty);
    await tester.tap(find.text('Lanjutkan'));
    await tester.pumpAndSettle();
    expect(sync.ignoredIds, [5]);
    expect(sync.attentionCalls, 3);
  });

  testWidgets('ignoring a rejected session open warns about related data', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(2000, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final sync = _FakeSyncController(
      status: const SyncStatus(network: NetworkState.online, failed: 1),
      attentionEntries: [_attentionEntry(8, type: SyncEntryType.sessionOpen)],
    );
    await tester.pumpWidget(_testApp(syncController: sync));
    await tester.pumpAndSettle();
    await _openSyncPanel(tester, 'Online · tersinkron');
    await tester.tap(find.text('Abaikan'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Sesi ini beserta data terkait tidak akan dikirim ke server. Lanjutkan?',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Batal').last);
    await tester.pumpAndSettle();
    expect(sync.ignoredIds, isEmpty);
  });

  testWidgets('Cek & Sinkronkan shows the latency', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final sync = _FakeSyncController();
    await tester.pumpWidget(_testApp(syncController: sync));
    await tester.pumpAndSettle();
    await _openSyncPanel(tester, 'Online · tersinkron');

    await tester.tap(find.text('Cek & Sinkronkan'));
    await tester.pumpAndSettle();

    expect(sync.syncNowTimeouts, hasLength(1));
    expect(find.text('Server terjangkau · 420 ms'), findsOneWidget);
  });

  testWidgets('Cek & Sinkronkan reports an unreachable server', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _testApp(
        syncController: _FakeSyncController(
          pingOutcome: const PingOutcome(reachable: false),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _openSyncPanel(tester, 'Online · tersinkron');
    await tester.tap(find.text('Cek & Sinkronkan'));
    await tester.pumpAndSettle();

    expect(find.text('Server tidak terjangkau'), findsOneWidget);
  });

  testWidgets('settings has a sync card that opens the panel', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_testApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.settings_outlined).first);
    // Setting shows a printer spinner that never settles in tests.
    await tester.pump(const Duration(milliseconds: 500));

    await tester.ensureVisible(find.text('Sinkronisasi'));
    await tester.pump();
    await tester.tap(find.text('Sinkronisasi'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Cek & Sinkronkan'), findsOneWidget);
  });

  group('printer logo format', () {
    const newPrinter = PrinterDevice(name: 'RPP02N', address: 'AA:BB');

    testWidgets(
      'connecting an unchecked printer offers the logo test and saves the chosen format',
      (tester) async {
        final printer = _FakePrinterController(connected: false);
        await _openPrinterSettings(
          tester,
          printer: printer,
          paired: const [newPrinter],
        );

        await tester.tap(find.text('Hubungkan'));
        await tester.pumpAndSettle();
        expect(find.text('Printer Baru Terhubung'), findsOneWidget);

        await tester.tap(find.text('Cetak Tes'));
        await tester.pumpAndSettle();
        expect(printer.logoTestCount, 1);
        expect(find.text('Pilih Format Logo'), findsOneWidget);

        await tester.tap(find.text('3 · Gambar 8 titik'));
        await tester.pump();
        await tester.tap(find.text('Simpan'));
        await tester.pumpAndSettle();

        expect(printer.logoFormats, {'AA:BB': ReceiptLogoFormat.bitImage8});
        expect(find.text('Pilih Format Logo'), findsNothing);
        expect(find.text('Gambar 8 titik'), findsOneWidget);
      },
    );

    testWidgets('connecting a checked printer does not offer the logo test', (
      tester,
    ) async {
      final printer = _FakePrinterController(
        connected: false,
        logoFormats: {'AA:BB': ReceiptLogoFormat.bitImage24},
      );
      await _openPrinterSettings(
        tester,
        printer: printer,
        paired: const [newPrinter],
      );

      await tester.tap(find.text('Hubungkan'));
      await tester.pumpAndSettle();

      expect(find.text('Printer Baru Terhubung'), findsNothing);
      expect(find.text('Gambar 24 titik'), findsOneWidget);
    });

    testWidgets('Nanti saves nothing and the card shows Belum dicek', (
      tester,
    ) async {
      final printer = _FakePrinterController(connected: false);
      await _openPrinterSettings(
        tester,
        printer: printer,
        paired: const [newPrinter],
      );

      await tester.tap(find.text('Hubungkan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nanti'));
      await tester.pumpAndSettle();

      expect(printer.logoTestCount, 0);
      expect(printer.logoFormats, isEmpty);
      expect(find.text('Belum dicek (pakai Raster)'), findsOneWidget);
    });

    testWidgets('a failed logo test shows the error and no choice dialog', (
      tester,
    ) async {
      final printer = _FakePrinterController(
        logoTestError: const ReceiptPrinterException('Printer tidak menjawab.'),
      );
      await _openPrinterSettings(tester, printer: printer, paired: const []);

      await tester.ensureVisible(find.text('Cek Logo'));
      await tester.tap(find.text('Cek Logo'));
      await tester.pumpAndSettle();

      expect(find.text('Printer tidak menjawab.'), findsOneWidget);
      expect(find.text('Pilih Format Logo'), findsNothing);
      expect(printer.logoFormats, isEmpty);
    });

    testWidgets('Cek Logo prints the test sheet and Tidak ada saves no-logo', (
      tester,
    ) async {
      final printer = _FakePrinterController();
      await _openPrinterSettings(tester, printer: printer, paired: const []);

      await tester.ensureVisible(find.text('Cek Logo'));
      await tester.tap(find.text('Cek Logo'));
      await tester.pumpAndSettle();
      expect(printer.logoTestCount, 1);

      await tester.tap(find.text('Tidak ada yang rapi (cetak tanpa logo)'));
      await tester.pump();
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();

      expect(printer.logoFormats, {
        '00:11:22:33:44:55': ReceiptLogoFormat.none,
      });
      expect(find.text('Tanpa logo'), findsOneWidget);
    });
  });

  testWidgets('pending order shows Belum terkirim in history', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _testApp(
        orderRepository: _FakeOrderRepository(
          orders: [
            _orderWithSyncState('ORD-PENDING', SyncState.pending),
            _orderWithSyncState('ORD-FAILED', SyncState.failed),
            _orderWithSyncState('ORD-OK', SyncState.synced),
            _orderWithSyncState('ORD-IGNORED', SyncState.ignored),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.receipt_long_outlined).first);
    await tester.pumpAndSettle();

    expect(find.text('Belum terkirim'), findsOneWidget);
    expect(find.text('Perlu perhatian'), findsOneWidget);
  });

  testWidgets('cash movements mark unsent and rejected rows', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final repository = _FakeCashierSessionRepository(
      hasOpenSession: true,
      cashMovements: const [
        CashMovement(
          id: 1,
          cashierSessionId: 7,
          type: 'cash_in',
          amount: 1000,
          syncState: SyncState.pending,
        ),
        CashMovement(
          id: 2,
          cashierSessionId: 7,
          type: 'cash_out',
          amount: 2000,
          syncState: SyncState.failed,
        ),
        CashMovement(
          id: 3,
          cashierSessionId: 7,
          type: 'cash_out',
          amount: 3000,
        ),
      ],
    );
    await tester.pumpWidget(_testApp(cashierSessionRepository: repository));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.account_balance_wallet_outlined).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lihat detail uang masuk dan keluar'));
    await tester.pumpAndSettle();

    expect(find.text('Belum terkirim'), findsOneWidget);
    expect(find.text('Perlu perhatian'), findsOneWidget);
  });

  testWidgets('cash history marks sessions that are not sent yet', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final repository = _FakeCashierSessionRepository(
      hasOpenSession: false,
      pastSessions: const [
        CashierSession(
          id: 9,
          storeId: 1,
          employeeId: 3,
          openingCash: 1000,
          status: 'closed',
          openedAt: '2026-07-28T09:00:00.000000Z',
          employeeName: 'Sari Kasir',
          syncState: SyncState.pending,
        ),
      ],
    );
    await tester.pumpWidget(_testApp(cashierSessionRepository: repository));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.account_balance_wallet_outlined).first);
    await tester.pumpAndSettle();

    expect(find.text('Belum terkirim'), findsOneWidget);
  });

  testWidgets('closing cashier with pending data warns', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final sync = _FakeSyncController(
      status: const SyncStatus(network: NetworkState.online, pending: 3),
    );
    await tester.pumpWidget(_testApp(syncController: sync));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.account_balance_wallet_outlined).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tutup Kasir'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Jumlah Uang Aktual'),
      '550000',
    );
    await tester.tap(
      find.descendant(of: find.byType(Dialog), matching: find.text('Simpan')),
    );
    await tester.pumpAndSettle();

    expect(
      find.text(
        '3 data belum terkirim. Data akan dikirim otomatis saat jaringan tersedia.',
      ),
      findsOneWidget,
    );
    expect(find.text('Kasir berhasil ditutup.'), findsNothing);
  });

  testWidgets('closing cashier with nothing pending confirms plainly', (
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
    await tester.tap(find.text('Tutup Kasir'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Jumlah Uang Aktual'),
      '550000',
    );
    await tester.tap(
      find.descendant(of: find.byType(Dialog), matching: find.text('Simpan')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Kasir berhasil ditutup.'), findsOneWidget);
  });

  testWidgets('closing cashier with only rejected data points to the panel', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final sync = _FakeSyncController(
      status: const SyncStatus(
        network: NetworkState.online,
        failed: 1,
        stuck: 1,
      ),
    );
    await tester.pumpWidget(_testApp(syncController: sync));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.account_balance_wallet_outlined).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tutup Kasir'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Jumlah Uang Aktual'),
      '550000',
    );
    await tester.tap(
      find.descendant(of: find.byType(Dialog), matching: find.text('Simpan')),
    );
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Kasir berhasil ditutup. 2 data perlu perhatian di menu Sinkronisasi.',
      ),
      findsOneWidget,
    );
  });

  test('closing the cashier syncs for 10 seconds before closing', () async {
    final syncController = _FakeSyncController(
      status: const SyncStatus(network: NetworkState.online, pending: 2),
    );
    final repository = _FakeCashierSessionRepository(hasOpenSession: true);
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(
          () => _FakeAuthController(authenticated: true),
        ),
        authRepositoryProvider.overrideWith((ref) => _FakeAuthRepository()),
        cashierSessionRepositoryProvider.overrideWith((ref) => repository),
        syncControllerProvider.overrideWith(() => syncController),
      ],
    );
    addTearDown(container.dispose);
    await container.read(authControllerProvider.future);
    await container.read(currentCashierSessionProvider.future);

    final outcome = await container
        .read(currentCashierSessionProvider.notifier)
        .closeSession(closingCash: 550000);

    expect(syncController.syncNowTimeouts, [const Duration(seconds: 10)]);
    expect(outcome.unsent, 2);
    expect(
      outcome.message,
      '2 data belum terkirim. Data akan dikirim otomatis saat jaringan tersedia.',
    );
  });

  test('opening the cashier never waits for the store list', () async {
    final repository = _FakeCashierSessionRepository(hasOpenSession: false);
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(
          () => _FakeAuthController(authenticated: true),
        ),
        accessibleStoresProvider.overrideWith(
          (ref) => Completer<List<AuthStore>>().future,
        ),
        cashierSessionRepositoryProvider.overrideWith((ref) => repository),
        syncControllerProvider.overrideWith(_FakeSyncController.new),
      ],
    );
    addTearDown(container.dispose);
    await container.read(authControllerProvider.future);
    await container.read(currentCashierSessionProvider.future);

    var opened = false;
    unawaited(
      container
          .read(currentCashierSessionProvider.notifier)
          .openSession(openingCash: 500000)
          .then((_) => opened = true),
    );
    await pumpEventQueue();

    expect(opened, isTrue);
    expect(repository.lastOpenStoreName, isNull);
  });

  test('opening the cashier names the store when the list is loaded', () async {
    final repository = _FakeCashierSessionRepository(hasOpenSession: false);
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(
          () => _FakeAuthController(authenticated: true),
        ),
        authRepositoryProvider.overrideWith((ref) => _FakeAuthRepository()),
        cashierSessionRepositoryProvider.overrideWith((ref) => repository),
        syncControllerProvider.overrideWith(_FakeSyncController.new),
      ],
    );
    addTearDown(container.dispose);
    await container.read(authControllerProvider.future);
    await container.read(accessibleStoresProvider.future);

    await container
        .read(currentCashierSessionProvider.notifier)
        .openSession(openingCash: 500000);

    expect(repository.lastOpenStoreName, 'Calon Mantu Main Store');
  });

  test('saved cart order follows the most recent update', () async {
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(
          () => _FakeAuthController(authenticated: true),
        ),
        cartRepositoryProvider.overrideWith((ref) => _FakeCartRepository()),
      ],
    );
    addTearDown(container.dispose);
    await container.read(authControllerProvider.future);
    final controller = container.read(cartControllerProvider.notifier);
    List<String> names() => container
        .read(cartControllerProvider)
        .carts
        .map((c) => c.name)
        .toList();
    await controller.createCart('A');
    await controller.createCart('B');
    await controller.createCart('C');
    expect(names(), ['C', 'B', 'A']);

    final aId = container
        .read(cartControllerProvider)
        .carts
        .firstWhere((c) => c.name == 'A')
        .id;
    await controller.selectCart(aId);
    expect(names(), ['C', 'B', 'A']);

    await controller.addProduct(_fakeProducts.first);
    await controller.save(clearAfterSave: false);
    expect(names(), ['A', 'C', 'B']);

    await controller.selectCart(
      container
          .read(cartControllerProvider)
          .carts
          .firstWhere((c) => c.name == 'B')
          .id,
    );
    expect(names(), ['A', 'C', 'B']);
    await controller.renameCart('B2');
    expect(names(), ['B2', 'A', 'C']);

    await controller.addProduct(_fakeProducts.first);
    await controller.save(clearAfterSave: false);
    await controller.selectCart(aId);
    await controller.clear();
    expect(names(), ['A', 'B2', 'C']);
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
        localDatabaseProvider.overrideWithValue(await openTestDatabase()),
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

  test(
    'ApiCartRepository.getCarts reads the active carts with items',
    () async {
      dotenv.loadFromString(envString: 'API_BASE_URL=https://api.test');
      final dio = Dio(BaseOptions(baseUrl: 'https://api.test'))
        ..httpClientAdapter = _FakeHttpAdapter({
          '/pos/carts': (
            200,
            {
              'status': 'sukses',
              'message': 'ok',
              'data': [
                {
                  'id': 90,
                  'store_id': 1,
                  'name': 'Meja 1',
                  'status': 'active',
                  'items': [
                    {
                      'id': 5,
                      'type': 'menu',
                      'product_id': 7,
                      'product_name': 'Nasi Goreng',
                      'quantity': 2,
                      'unit_price': 20000,
                      'notes': 'tanpa pedas',
                      'modifiers': [
                        {'id': 1, 'name': 'Telur', 'price_delta': 3000},
                      ],
                    },
                  ],
                },
                {'id': 91, 'store_id': 1, 'name': 'Meja 2', 'status': 'active'},
              ],
            },
          ),
        });
      final repository = ApiCartRepository(
        ApiClient(tokenStorage: _FakeTokenStorage('token'), dio: dio),
      );

      final carts = await repository.getCarts(storeId: 1);

      expect(carts.map((cart) => cart.name), ['Meja 1', 'Meja 2']);
      expect(carts.first.items, hasLength(1));
      expect(carts.first.items.single.product.name, 'Nasi Goreng');
      expect(carts.first.items.single.quantity, 2);
      expect(carts.first.items.single.modifiers.single.name, 'Telur');
      expect(carts.last.items, isEmpty);
    },
  );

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
  OrderRepository? orderRepository,
  CashierSessionRepository? cashierSessionRepository,
  MenuRepository? menuRepository,
  MenuProductRepository? menuProductRepository,
  StockRepository? stockRepository,
  PrinterController? printerController,
  _FakeSyncController? syncController,
  _FakeAuthRepository? authRepository,
  _FakeBootstrapper? bootstrapper,
  List<PrinterDevice>? pairedPrinters,
  _FakeServerHistoryImporter? serverHistoryImporter,
  _FakeMenuCacheRefresher? menuCacheRefresher,
  _FakeStartupPermissions? startupPermissions,
}) {
  return ProviderScope(
    overrides: [
      startupPermissionsProvider.overrideWithValue(
        startupPermissions ?? _FakeStartupPermissions(),
      ),
      serverHistoryImporterProvider.overrideWithValue(
        serverHistoryImporter ?? _FakeServerHistoryImporter(),
      ),
      if (pairedPrinters != null) ...[
        pairedBluetoothPrintersProvider.overrideWith(
          (ref) async => pairedPrinters,
        ),
        printerHardwareStatusProvider.overrideWith(
          (ref) async => const PrinterHardwareStatus(
            bluetoothEnabled: true,
            permissionGranted: true,
            connected: true,
          ),
        ),
      ],
      offlineBootstrapperProvider.overrideWithValue(
        bootstrapper ?? _FakeBootstrapper(),
      ),
      authControllerProvider.overrideWith(
        () => _FakeAuthController(authenticated: authenticated),
      ),
      authRepositoryProvider.overrideWith(
        (ref) => authRepository ?? _FakeAuthRepository(),
      ),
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
        (ref) => menuCacheRefresher ?? _FakeMenuCacheRefresher(),
      ),
      menuProductRepositoryProvider.overrideWith(
        (ref) => menuProductRepository ?? _FakeMenuProductRepository(),
      ),
      cartRepositoryProvider.overrideWith(
        (ref) => cartRepository ?? _FakeCartRepository(),
      ),
      orderRepositoryProvider.overrideWith(
        (ref) => orderRepository ?? _FakeOrderRepository(),
      ),
      printerControllerProvider.overrideWith(
        () => printerController ?? _FakePrinterController(),
      ),
      syncControllerProvider.overrideWith(
        () => syncController ?? _FakeSyncController(),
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
  String? lastOpenStoreName;
  String? lastCashMovementType;
  double? lastCashMovementAmount;
  String? lastCashMovementCategory;
  String? lastCashMovementDescription;

  @override
  Future<CashierSession?> getCurrentSession({
    required int storeId,
    required int employeeId,
  }) async {
    if (!hasOpenSession) return null;
    return CashierSession(
      id: 7,
      storeId: storeId,
      employeeId: employeeId,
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
    final session = await getCurrentSession(storeId: 1, employeeId: 3);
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
  Future<List<PosOrder>> getOrders({required int sessionId}) async {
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
  Future<List<CashMovement>> getCashMovements({required int sessionId}) async {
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
    lastOpenStoreName = storeName;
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
  _FakeAuthRepository({this.logoutError});

  final Object? logoutError;
  int logoutCalls = 0;
  final switchedStoreIds = <int>[];

  @override
  Future<AuthUser?> cachedUser() async => null;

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
    switchedStoreIds.add(storeId);
    return AuthUser(
      id: 1,
      name: 'Kasir Test',
      username: 'operator',
      employeeId: 3,
      currentStoreId: storeId,
    );
  }

  @override
  Future<void> logout() async {
    logoutCalls++;
    final error = logoutError;
    if (error != null) throw error;
  }
}

/// Opens Setting on a tall tablet view with [printer] and the [paired]
/// Bluetooth printers.
Future<void> _openPrinterSettings(
  WidgetTester tester, {
  required _FakePrinterController printer,
  required List<PrinterDevice> paired,
}) async {
  tester.view.physicalSize = const Size(1200, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    _testApp(printerController: printer, pairedPrinters: paired),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byIcon(Icons.settings_outlined).first);
  await tester.pumpAndSettle();
}

class _FakePrinterController extends PrinterController {
  _FakePrinterController({
    this.connected = true,
    Map<String, ReceiptLogoFormat>? logoFormats,
    this.logoTestError,
  }) : logoFormats = logoFormats ?? {};

  final bool connected;

  /// Saved logo format per printer address.
  final Map<String, ReceiptLogoFormat> logoFormats;

  /// Thrown by [printLogoTest] when set.
  final Object? logoTestError;
  int logoTestCount = 0;
  PrinterDevice? _connectedDevice;
  String? lastReceiptOrderNumber;
  int? lastCashSummarySessionId;
  String? lastCashSummaryOperatorName;
  int? lastCashSummaryMovementCount;

  @override
  Future<PrinterConnection> build() async {
    final device = _connectedDevice;
    return PrinterConnection(
      type: PrinterConnectionType.bluetooth,
      connected: connected || device != null,
      name: device?.name ?? 'Printer Test',
      address: device?.address ?? '00:11:22:33:44:55',
    );
  }

  @override
  Future<void> connect(PrinterDevice device) async {
    _connectedDevice = device;
    ref.invalidateSelf();
    await future;
  }

  @override
  Future<ReceiptLogoFormat?> savedLogoFormat() async {
    final connection = await future;
    return connection.connected ? logoFormats[connection.address] : null;
  }

  @override
  Future<bool> needsLogoCheck() async {
    final connection = await future;
    return connection.connected && logoFormats[connection.address] == null;
  }

  @override
  Future<void> saveLogoFormat(ReceiptLogoFormat format) async {
    final connection = await future;
    logoFormats[connection.address!] = format;
    ref.invalidateSelf();
  }

  @override
  Future<void> printLogoTest() async {
    final error = logoTestError;
    if (error != null) throw error;
    logoTestCount++;
  }

  /// Puts the printer in the state the Struk bar shows as "Memeriksa Printer".
  void startChecking() => state = const AsyncLoading();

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

  @override
  Future<List<PosCart>> getCarts({required int storeId}) async {
    getCartsCallCount++;
    final error = getCartsError;
    if (error != null) throw error;
    return _carts
        .where((cart) => cart.storeId == storeId)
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
  Future<void> clearCartItems({required int cartId}) async {
    final cart = await getCart(cartId: cartId);
    _replaceCart(cart.copyWith(items: const []));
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
  _FakeOrderRepository({this.orders = _fakeOrders});

  final List<PosOrder> orders;
  PlaceOrderRequest? lastPlaced;

  @override
  Future<PosOrder> placeOrder(PlaceOrderRequest request) async {
    lastPlaced = request;
    // The same maths as LocalOrderRepository.
    final totals = OrderTotals.compute(
      items: request.items,
      discount: request.discount,
      paymentMethod: request.paymentMethod,
      amountPaid: request.amountPaid,
    );
    return PosOrder(
      id: 102,
      orderNumber: 'ORD-TEST',
      clientOrderNumber: 'T1-261011-0001',
      subtotal: totals.subtotal.toDouble(),
      discount: totals.discount.toDouble(),
      totalAmount: totals.total.toDouble(),
      paymentMethod: request.paymentMethod,
      paymentStatus: 'paid',
      orderStatus: 'preparing',
      amountPaid: totals.amountPaid?.toDouble(),
      changeAmount: totals.changeAmount?.toDouble(),
      cashierSessionId: request.sessionId,
      orderType: request.orderType,
      tableLabel: request.tableLabel,
      customerName: request.customerName,
      createdAt: '2026-07-29T10:00:00.000000Z',
      details: request.items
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

  @override
  Future<List<PosOrder>> getOrders({required int storeId}) async {
    return orders;
  }

  @override
  Future<PosOrder> getOrderDetail({required int orderId}) async {
    return orders.firstWhere((order) => order.id == orderId);
  }
}

/// Fixed sync status; records what the UI and the writers ask of the sync.
class _FakeSyncController extends SyncController {
  _FakeSyncController({
    this.status = const SyncStatus(network: NetworkState.online),
    this.pingOutcome = const PingOutcome(
      reachable: true,
      latency: Duration(milliseconds: 420),
    ),
    this.attentionEntries = const [],
  });

  final SyncStatus status;
  final PingOutcome pingOutcome;
  final List<OutboxEntry> attentionEntries;
  int nudgeCount = 0;
  final syncNowTimeouts = <Duration>[];
  final retriedIds = <int>[];
  final ignoredIds = <int>[];
  int attentionCalls = 0;

  /// Counts how often the notifier was built.
  int buildCount = 0;

  @override
  SyncStatus build() {
    buildCount++;
    return status;
  }

  @override
  Future<void> nudge() async {
    nudgeCount++;
  }

  @override
  Future<PingOutcome> syncNow({
    Duration timeout = const Duration(seconds: 10),
  }) async {
    syncNowTimeouts.add(timeout);
    return pingOutcome;
  }

  @override
  Future<void> retry(int entryId) async {
    retriedIds.add(entryId);
  }

  @override
  Future<void> ignore(int entryId) async {
    ignoredIds.add(entryId);
  }

  @override
  Future<List<OutboxEntry>> attention() async {
    attentionCalls++;
    return attentionEntries;
  }
}

/// Counts the first-launch permission requests instead of asking Android.
class _FakeStartupPermissions implements StartupPermissions {
  int calls = 0;

  @override
  Future<void> requestOnFirstLaunch() async => calls++;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Stands in for the server history import; by default nothing comes in.
class _FakeServerHistoryImporter implements ServerHistoryImporter {
  _FakeServerHistoryImporter({this.error, this.onImport});

  final Object? error;

  /// Runs on each import and returns how many sessions came in.
  final int Function()? onImport;
  int calls = 0;

  @override
  Future<int> importRecent({required int storeId}) async {
    calls++;
    final failure = error;
    if (failure != null) throw failure;
    return onImport?.call() ?? 0;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeBootstrapper implements OfflineBootstrapper {
  _FakeBootstrapper([List<BootstrapResult> results = const []])
    : _results = [...results];

  final List<BootstrapResult> _results;
  int calls = 0;

  @override
  Future<bool> isReady(int storeId) async => true;

  @override
  Future<BootstrapResult> ensureReady({
    required int storeId,
    required int employeeId,
  }) async {
    calls++;
    return _results.isEmpty
        ? const BootstrapResult.ready()
        : _results.removeAt(0);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeMenuCacheRefresher implements MenuCacheRefresher {
  /// What every menu version check answers.
  MenuChange change = MenuChange.unchanged;
  int checks = 0;

  @override
  Future<void> refresh(int storeId) async {}

  @override
  Future<void> ensureFilled(int storeId) async {}

  @override
  Future<MenuChange> refreshIfChanged(int storeId) async {
    checks++;
    return change;
  }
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

/// Runs [body] and returns the Flutter errors it reported, instead of letting
/// the test binding fold them into one.
Future<List<FlutterErrorDetails>> _captureErrors(
  Future<void> Function() body,
) async {
  final errors = <FlutterErrorDetails>[];
  final original = FlutterError.onError;
  FlutterError.onError = errors.add;
  try {
    await body();
  } finally {
    FlutterError.onError = original;
  }
  return errors;
}

/// The test font Ahem is about twice as wide as Roboto; half the text scale
/// gives Roboto-like widths, so phone layouts are judged fairly.
void _useRobotoLikeTextWidths(WidgetTester tester) {
  tester.platformDispatcher.textScaleFactorTestValue = .5;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

/// The errors that come from a top bar: `_TopBar`, `_ProductTopBar`, the
/// Struk bar (when [receipt] is set) or the indicator itself.
List<String> _errorsInBars(
  List<FlutterErrorDetails> errors, {
  bool receipt = false,
}) {
  final productPage = File(
    'lib/features/products/presentation/pages/product_management_page.dart',
  ).readAsLinesSync();
  final classLine = productPage.indexWhere(
    (l) => l.startsWith('class _ProductTopBar'),
  );
  if (classLine < 0) {
    fail('_ProductTopBar not found in product_management_page');
  }
  final nextClass = productPage.indexWhere(
    (l) => l.startsWith('class '),
    classLine + 1,
  );
  if (nextClass < 0) fail('class after _ProductTopBar not found');
  final barStart = classLine + 1;
  final barEnd = nextClass + 1;
  return [
    for (final error in errors)
      if (error.toString().contains('base_widgets.dart') ||
          error.toString().contains('cash_detail_screen.dart') ||
          error.toString().contains('sync_status_indicator.dart') ||
          (receipt && error.toString().contains('receipt_screen.dart')) ||
          RegExp(
            r'product_management_page\.dart:(\d+):',
          ).allMatches(error.toString()).any((m) {
            final line = int.parse(m.group(1)!);
            return line >= barStart && line <= barEnd;
          }))
        error.exceptionAsString(),
  ];
}

/// Goes to Riwayat, whose top bar carries the sync indicator, and taps it.
Future<void> _openSyncPanel(WidgetTester tester, String label) async {
  await tester.tap(find.byIcon(Icons.receipt_long_outlined).first);
  await tester.pumpAndSettle();
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

OutboxEntry _attentionEntry(
  int id, {
  SyncEntryType type = SyncEntryType.order,
}) {
  return OutboxEntry(
    id: id,
    type: type,
    entityLocalId: 'entity-$id',
    sessionLocalId: 'session-1',
    storeId: 1,
    payload: type == SyncEntryType.order
        ? const {'client_order_number': 'T1-261011-0001'}
        : const {},
    state: OutboxState.failed,
    attempts: 1,
    createdAt: DateTime.utc(2026, 10, 11, 7),
    lastErrorCode: 'rejected',
    lastError: 'Stok tidak cukup.',
  );
}

PosOrder _orderWithSyncState(String number, SyncState syncState) {
  return PosOrder(
    id: number.hashCode,
    orderNumber: number,
    subtotal: 22000,
    discount: 0,
    totalAmount: 22000,
    paymentMethod: 'cash',
    paymentStatus: 'paid',
    orderStatus: 'preparing',
    cashierSessionId: 7,
    createdAt: '2026-07-29T10:00:00.000000Z',
    details: const [],
    syncState: syncState,
  );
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
