import 'package:calon_mantoe/core/network/api_client.dart';
import 'package:calon_mantoe/core/network/api_exception.dart';
import 'package:calon_mantoe/core/network/api_response.dart';
import 'package:calon_mantoe/features/cashier/data/models/pos_menu_product_model.dart';
import 'package:calon_mantoe/features/cashier/data/models/product_category_model.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/product.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/product_category.dart';
import 'package:calon_mantoe/features/cashier/domain/repositories/menu_repository.dart';

class ApiMenuRepository implements MenuRepository {
  const ApiMenuRepository(this._apiClient);

  final ApiClient _apiClient;

  @override
  Future<List<Product>> getMenu({
    required int storeId,
    int? categoryId,
    String? search,
    int perPage = 100,
  }) async {
    final responseJson = await _apiClient.getJson(
      '/pos/menu',
      queryParameters: {
        'store_id': storeId,
        'per_page': perPage,
        'category_id': ?categoryId,
        if (search != null && search.isNotEmpty) 'search': search,
      },
    );

    final response = ApiResponse.fromJson(
      responseJson,
      (data) => PaginatedResponse.fromJson(data, PosMenuProductModel.fromJson),
    );

    return response.data?.data.map((model) => model.toEntity()).toList() ?? [];
  }

  /// One raw `/pos/menu` page for the local cache, plus the last page number.
  Future<({List<Map<String, dynamic>> items, int lastPage})> fetchMenuPageJson({
    required int storeId,
    required int page,
  }) async {
    final responseJson = await _apiClient.getJson(
      '/pos/menu',
      queryParameters: {'store_id': storeId, 'per_page': 100, 'page': page},
    );
    final response = ApiResponse.fromJson(
      responseJson,
      (data) => PaginatedResponse.fromJson<Map<String, dynamic>>(
        data,
        (json) => json,
      ),
    );
    final paged = response.data;
    return (items: paged?.data ?? const [], lastPage: paged?.lastPage ?? 1);
  }

  /// The server's version of the store's menu (`GET /pos/menu/version`). It
  /// changes whenever the menu, its categories or its modifiers change.
  /// Null when the server has no such endpoint yet (404) or gives no
  /// version, so the caller refreshes the menu another way.
  Future<String?> getMenuVersion({required int storeId}) async {
    final Map<String, dynamic> responseJson;
    try {
      responseJson = await _apiClient.getJson(
        '/pos/menu/version',
        queryParameters: {'store_id': storeId},
      );
    } on ApiException catch (error) {
      if (error.statusCode == 404) return null;
      rethrow;
    }
    final data = responseJson['data'];
    final version = data is Map<String, dynamic> ? data['version'] : null;
    return version is String && version.isNotEmpty ? version : null;
  }

  @override
  Future<List<ProductCategory>> getCategories({required int storeId}) async {
    final responseJson = await _apiClient.getJson(
      '/categories',
      queryParameters: {'store_id': storeId, 'per_page': 100},
    );

    final response = ApiResponse.fromJson(
      responseJson,
      (data) => _categoryItems(
        data,
      ).map(ProductCategoryModel.fromJson).toList(growable: false),
    );

    return response.data?.map((model) => model.toEntity()).toList() ?? [];
  }

  /// Endpoint `/categories` membalas paginator Laravel (`{data: [...]}`),
  /// sebagian environment lain masih membalas list polos.
  Iterable<Map<String, dynamic>> _categoryItems(Object? data) {
    if (data is List) return data.whereType<Map<String, dynamic>>();
    if (data is Map<String, dynamic>) {
      final items = data['data'];
      if (items is List) return items.whereType<Map<String, dynamic>>();
    }
    throw const ApiException('Format kategori API tidak valid.');
  }
}
