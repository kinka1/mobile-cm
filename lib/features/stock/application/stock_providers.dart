import 'dart:math';

import 'package:calon_mantoe/core/network/api_exception.dart';
import 'package:calon_mantoe/core/network/network_providers.dart';
import 'package:calon_mantoe/features/auth/application/auth_providers.dart';
import 'package:calon_mantoe/features/stock/data/repositories/api_stock_repository.dart';
import 'package:calon_mantoe/features/stock/domain/entities/stock_item.dart';
import 'package:calon_mantoe/features/stock/domain/entities/stock_transaction.dart';
import 'package:calon_mantoe/features/stock/domain/repositories/stock_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class StockFilter {
  const StockFilter({
    this.search = '',
    this.lowStockOnly = false,
    this.page = 1,
    this.perPage = 15,
  });

  final String search;
  final bool lowStockOnly;
  final int page;
  final int perPage;

  StockFilter copyWith({
    String? search,
    bool? lowStockOnly,
    int? page,
    int? perPage,
  }) {
    return StockFilter(
      search: search ?? this.search,
      lowStockOnly: lowStockOnly ?? this.lowStockOnly,
      page: page ?? this.page,
      perPage: perPage ?? this.perPage,
    );
  }
}

final stockRepositoryProvider = Provider<StockRepository>((ref) {
  return ApiStockRepository(ref.watch(apiClientProvider));
});

final stockFilterProvider =
    NotifierProvider<StockFilterController, StockFilter>(
      StockFilterController.new,
    );

class StockFilterController extends Notifier<StockFilter> {
  @override
  StockFilter build() => const StockFilter();

  void setSearch(String value) {
    state = state.copyWith(search: value, page: 1);
  }

  void setLowStockOnly(bool value) {
    state = state.copyWith(lowStockOnly: value, page: 1);
  }

  void previousPage() {
    if (state.page <= 1) return;
    state = state.copyWith(page: state.page - 1);
  }

  void nextPage(int lastPage) {
    if (state.page >= lastPage) return;
    state = state.copyWith(page: state.page + 1);
  }

  void setPage(int page) {
    state = state.copyWith(page: page < 1 ? 1 : page);
  }

  void setPerPage(int perPage) {
    state = state.copyWith(perPage: perPage, page: 1);
  }
}

final stockReportProvider = FutureProvider<StockResult>((ref) {
  final filter = ref.watch(stockFilterProvider);
  final auth = ref
      .watch(authControllerProvider)
      .when(data: (auth) => auth, error: (_, _) => null, loading: () => null);
  return ref
      .watch(stockRepositoryProvider)
      .getStockReport(
        storeId: auth?.user?.currentStoreId,
        search: filter.search.trim(),
        lowStockOnly: filter.lowStockOnly,
        page: filter.page,
        perPage: filter.perPage,
      );
});

final stockTransactionControllerProvider =
    AsyncNotifierProvider<StockTransactionController, StockTransaction?>(
      StockTransactionController.new,
    );

class StockTransactionController extends AsyncNotifier<StockTransaction?> {
  @override
  Future<StockTransaction?> build() async => null;

  Future<void> adjustStock({
    required int productId,
    required String transactionType,
    required double quantity,
    String? notes,
  }) async {
    if (quantity <= 0) {
      throw const ApiException('Quantity stok harus lebih dari 0.');
    }
    final auth = ref
        .read(authControllerProvider)
        .when(data: (auth) => auth, error: (_, _) => null, loading: () => null);
    state = const AsyncLoading();
    state = await AsyncValue.guard(() {
      return ref
          .read(stockRepositoryProvider)
          .createStockTransaction(
            productId: productId,
            storeId: auth?.user?.currentStoreId,
            transactionType: transactionType,
            quantity: quantity,
            referenceType: 'adjustment',
            employeeId: auth?.user?.employeeId,
            notes: notes,
          );
    });
    state.whenOrNull(error: (error, _) => throw error);
  }
}

final stockIngredientControllerProvider =
    AsyncNotifierProvider<StockIngredientController, StockItem?>(
      StockIngredientController.new,
    );

class StockIngredientController extends AsyncNotifier<StockItem?> {
  @override
  Future<StockItem?> build() async => null;

  Future<void> createIngredient({
    required String productName,
    required int? categoryId,
    required String unitOfMeasure,
    required double? currentStock,
    double minimumStock = 0,
    double costPrice = 0,
    String? description,
  }) async {
    final name = productName.trim();
    final unit = unitOfMeasure.trim();
    if (name.isEmpty) {
      throw const ApiException('Nama bahan wajib diisi.');
    }
    if (categoryId == null) {
      throw const ApiException('Kategori wajib dipilih.');
    }
    if (unit.isEmpty) {
      throw const ApiException('Satuan wajib diisi.');
    }
    if (currentStock == null || currentStock < 0) {
      throw const ApiException('Stok saat ini tidak valid.');
    }
    if (minimumStock < 0) {
      throw const ApiException('Minimum stok tidak valid.');
    }
    if (costPrice < 0) {
      throw const ApiException('Harga modal tidak valid.');
    }

    final auth = ref
        .read(authControllerProvider)
        .when(data: (auth) => auth, error: (_, _) => null, loading: () => null);
    final storeId = auth?.user?.currentStoreId;
    if (storeId == null) {
      throw const ApiException('Store aktif tidak ditemukan.');
    }

    state = const AsyncLoading();
    state = await AsyncValue.guard(() {
      return ref
          .read(stockRepositoryProvider)
          .createIngredient(
            storeId: storeId,
            productName: name,
            sku: _generateIngredientSku(storeId: storeId, productName: name),
            categoryId: categoryId,
            unitOfMeasure: unit,
            currentStock: currentStock,
            minimumStock: minimumStock,
            costPrice: costPrice,
            description: description?.trim().isEmpty ?? true
                ? null
                : description!.trim(),
          );
    });
    state.whenOrNull(error: (error, _) => throw error);
  }
}

String _generateIngredientSku({
  required int storeId,
  required String productName,
}) {
  final normalizedName = productName
      .toUpperCase()
      .replaceAll(RegExp(r'[^A-Z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  final namePart = normalizedName.isEmpty
      ? 'INGREDIENT'
      : normalizedName.substring(0, min(normalizedName.length, 28));
  final now = DateTime.now();
  final timestamp =
      '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}${now.second.toString().padLeft(2, '0')}${now.millisecond.toString().padLeft(3, '0')}';
  final random = Random()
      .nextInt(0x10000)
      .toRadixString(16)
      .toUpperCase()
      .padLeft(4, '0');
  return 'ING-$storeId-$namePart-$timestamp-$random';
}
