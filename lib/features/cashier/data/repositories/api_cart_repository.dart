import 'package:calon_mantoe/core/network/api_client.dart';
import 'package:calon_mantoe/core/network/api_response.dart';
import 'package:calon_mantoe/features/cashier/data/models/pos_cart_model.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_cart.dart';

/// Reads the carts a store holds on the server (used once, by the bootstrap).
class ApiCartRepository {
  const ApiCartRepository(this._apiClient);

  final ApiClient _apiClient;

  Future<List<PosCart>> getCarts({required int storeId}) async {
    final responseJson = await _apiClient.getJson(
      '/pos/carts',
      queryParameters: {'store_id': storeId, 'status': 'active'},
    );
    final response = ApiResponse.fromJson(responseJson, _cartsFromData);
    return response.data ?? const [];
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
}
