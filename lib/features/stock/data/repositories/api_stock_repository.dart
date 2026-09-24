import 'package:calon_mantoe/core/network/api_client.dart';
import 'package:calon_mantoe/core/network/api_exception.dart';
import 'package:calon_mantoe/core/network/api_response.dart';
import 'package:calon_mantoe/features/stock/data/models/stock_item_model.dart';
import 'package:calon_mantoe/features/stock/data/models/stock_transaction_model.dart';
import 'package:calon_mantoe/features/stock/domain/entities/stock_item.dart';
import 'package:calon_mantoe/features/stock/domain/entities/stock_transaction.dart';
import 'package:calon_mantoe/features/stock/domain/repositories/stock_repository.dart';

class ApiStockRepository implements StockRepository {
  const ApiStockRepository(this._apiClient);

  final ApiClient _apiClient;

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
    final responseJson = await _apiClient.getJson(
      '/ingredient-stock',
      queryParameters: {
        'store_id': ?storeId,
        'category_id': ?categoryId,
        'product_id': ?productId,
        'is_active': 1,
        if (lowStockOnly == true) 'low_stock_only': 1,
        if (search != null && search.isNotEmpty) 'search': search,
        'page': page,
        'per_page': perPage,
      },
    );
    final response = ApiResponse.fromJson(
      responseJson,
      (data) => PaginatedResponse.fromJson(data, StockItemModel.fromJson),
    );
    if (response.status != 'sukses') {
      throw ApiException(response.message);
    }
    final data = response.data;
    if (data == null) return const StockResult.empty();
    return StockResult(
      items: data.data.map((model) => model.toEntity()).toList(growable: false),
      currentPage: data.currentPage,
      lastPage: data.lastPage,
      perPage: data.perPage,
      total: data.total,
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
    final responseJson = await _apiClient.postJson(
      '/stock-transactions',
      body: {
        'product_id': productId,
        'store_id': ?storeId,
        'transaction_type': transactionType,
        'quantity': quantity,
        'reference_type': referenceType,
        'reference_id': ?referenceId,
        'employee_id': ?employeeId,
        if (notes != null && notes.isNotEmpty) 'notes': notes,
        if (transactionDate != null && transactionDate.isNotEmpty)
          'transaction_date': transactionDate,
      },
    );
    final response = ApiResponse.fromJson(
      responseJson,
      (data) => data is Map<String, dynamic>
          ? StockTransactionModel.fromJson(data)
          : throw const ApiException('Format transaksi stok tidak valid.'),
    );
    if (response.status != 'sukses') {
      throw ApiException(response.message);
    }
    final transaction = response.data?.toEntity();
    if (transaction == null) {
      throw ApiException(response.message);
    }
    return transaction;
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
    final responseJson = await _apiClient.postJson(
      '/products',
      body: {
        'store_id': storeId,
        'product_name': productName,
        'sku': sku,
        'category_id': categoryId,
        'product_type': 'ingredient',
        'description': ?description,
        'unit_of_measure': unitOfMeasure,
        'minimum_stock': minimumStock,
        'current_stock': currentStock,
        'cost_price': costPrice,
        'selling_price': 0,
        'is_active': true,
      },
    );
    final response = ApiResponse.fromJson(
      responseJson,
      (data) => data is Map<String, dynamic>
          ? StockItemModel.fromJson(data)
          : throw const ApiException('Format ingredient tidak valid.'),
    );
    if (response.status != 'sukses') {
      throw ApiException(response.message);
    }
    final item = response.data?.toEntity();
    if (item == null) {
      throw ApiException(response.message);
    }
    return item;
  }
}
