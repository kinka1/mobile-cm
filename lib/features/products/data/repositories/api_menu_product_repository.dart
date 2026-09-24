import 'package:calon_mantoe/core/network/api_client.dart';
import 'package:calon_mantoe/core/network/api_exception.dart';
import 'package:calon_mantoe/core/network/api_response.dart';
import 'package:calon_mantoe/features/products/data/models/menu_product_model.dart';
import 'package:calon_mantoe/features/products/domain/entities/menu_product.dart';
import 'package:calon_mantoe/features/products/domain/repositories/menu_product_repository.dart';

class ApiMenuProductRepository implements MenuProductRepository {
  const ApiMenuProductRepository(this._apiClient);

  final ApiClient _apiClient;

  @override
  Future<MenuProductResult> getProducts({
    required int storeId,
    int? categoryId,
    bool? isActive,
    String? search,
    int page = 1,
    int perPage = 15,
  }) async {
    final responseJson = await _apiClient.getJson(
      '/products',
      queryParameters: {
        'store_id': storeId,
        'product_type': 'menu',
        'category_id': ?categoryId,
        'is_active': ?isActive,
        if (search != null && search.isNotEmpty) 'search': search,
        'page': page,
        'per_page': perPage,
      },
    );
    final response = ApiResponse.fromJson(
      responseJson,
      (data) => PaginatedResponse.fromJson(data, MenuProductModel.fromJson),
    );
    if (response.status != 'sukses') throw ApiException(response.message);
    final data = response.data;
    if (data == null) return const MenuProductResult.empty();
    return MenuProductResult(
      items: data.data.map((model) => model.toEntity()).toList(growable: false),
      currentPage: data.currentPage,
      lastPage: data.lastPage,
      perPage: data.perPage,
      total: data.total,
    );
  }

  @override
  Future<MenuProduct> getProduct({required int productId}) async {
    final responseJson = await _apiClient.getJson('/products/$productId');
    final product = _productFromResponse(
      responseJson,
      'Produk tidak ditemukan.',
    );
    if (product.productType != 'menu') {
      throw const ApiException('Produk ini bukan menu POS.');
    }
    return product;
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
    final responseJson = await _apiClient.postJson(
      '/products',
      body: {
        'store_id': storeId,
        'product_name': productName,
        'sku': sku,
        'category_id': categoryId,
        'product_type': 'menu',
        'description': _emptyToNull(description),
        'unit_of_measure': 'pcs',
        'minimum_stock': 0,
        'current_stock': 1000000,
        'cost_price': 0,
        'selling_price': sellingPrice,
        'is_active': true,
      },
    );
    return _productFromResponse(responseJson, 'Gagal membuat produk.');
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
    final responseJson = await _apiClient.putJson(
      '/products/$productId',
      body: {
        'store_id': storeId,
        'product_name': productName,
        'category_id': categoryId,
        'product_type': 'menu',
        'description': _emptyToNull(description),
        'unit_of_measure': 'pcs',
        'minimum_stock': 0,
        'current_stock': 1000000,
        'cost_price': 0,
        'selling_price': sellingPrice,
        'is_active': isActive,
      },
    );
    return _productFromResponse(responseJson, 'Gagal mengubah produk.');
  }

  @override
  Future<void> deleteProduct({required int productId}) async {
    final responseJson = await _apiClient.deleteJson('/products/$productId');
    final response = ApiResponse.fromJson<void>(responseJson, (_) {});
    if (response.status != 'sukses') throw ApiException(response.message);
  }

  @override
  Future<MenuProductResult> getDeletedProducts({
    required int storeId,
    int page = 1,
    int perPage = 15,
  }) async {
    final responseJson = await _apiClient.getJson(
      '/products/deleted',
      queryParameters: {'page': page, 'per_page': perPage},
    );
    final response = ApiResponse.fromJson(
      responseJson,
      (data) => PaginatedResponse.fromJson(data, MenuProductModel.fromJson),
    );
    if (response.status != 'sukses') throw ApiException(response.message);
    final data = response.data;
    if (data == null) return const MenuProductResult.empty();
    // Endpoint ini tidak menerima filter store_id maupun product_type, jadi
    // halaman yang diterima disaring di sini agar kasir hanya melihat menu
    // milik store yang sedang aktif.
    final items = data.data
        .map((model) => model.toEntity())
        .where((product) => product.storeId == storeId)
        .where((product) => product.productType == 'menu')
        .toList(growable: false);
    return MenuProductResult(
      items: items,
      currentPage: data.currentPage,
      lastPage: data.lastPage,
      perPage: data.perPage,
      total: data.total,
    );
  }

  @override
  Future<void> restoreProduct({required int productId}) async {
    final responseJson = await _apiClient.postJson(
      '/products/$productId/restore',
    );
    final response = ApiResponse.fromJson<void>(responseJson, (_) {});
    if (response.status != 'sukses') throw ApiException(response.message);
  }

  MenuProduct _productFromResponse(
    Map<String, dynamic> responseJson,
    String fallbackMessage,
  ) {
    final response = ApiResponse.fromJson(
      responseJson,
      (data) => data is Map<String, dynamic>
          ? MenuProductModel.fromJson(data)
          : throw ApiException(fallbackMessage),
    );
    if (response.status != 'sukses') throw ApiException(response.message);
    final product = response.data?.toEntity();
    if (product == null) throw ApiException(fallbackMessage);
    return product;
  }

  String? _emptyToNull(String? value) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed;
  }
}
