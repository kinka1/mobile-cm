import 'package:calon_mantoe/core/network/api_client.dart';
import 'package:calon_mantoe/core/network/api_response.dart';
import 'package:calon_mantoe/features/cashier/data/models/create_cash_order_request.dart';
import 'package:calon_mantoe/features/cashier/data/models/pos_order_model.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_order.dart';
import 'package:calon_mantoe/features/cashier/domain/repositories/order_repository.dart';
import 'package:intl/intl.dart';

class ApiOrderRepository implements OrderRepository {
  const ApiOrderRepository(this._apiClient);

  final ApiClient _apiClient;

  @override
  Future<PosOrder> createCashOrder(CreateCashOrderRequest request) async {
    final responseJson = await _apiClient.postJson(
      '/pos/cashier-orders',
      body: request.toJson(),
    );

    final response = ApiResponse.fromJson(
      responseJson,
      (data) => PosOrderModel.fromJson(data as Map<String, dynamic>),
    );

    return response.data!.toEntity();
  }

  @override
  Future<List<PosOrder>> getOrders({
    required int storeId,
    String? date,
    int perPage = 100,
  }) async {
    final orderDate = date ?? DateFormat('yyyy-MM-dd').format(DateTime.now());
    final responseJson = await _apiClient.getJson(
      '/pos/orders',
      queryParameters: {'store_id': storeId, 'date': orderDate},
    );

    final response = ApiResponse.fromJson(
      responseJson,
      (data) => _ordersFromData(data),
    );

    return response.data ?? [];
  }

  @override
  Future<PosOrder> getOrderDetail({required int orderId}) async {
    final responseJson = await _apiClient.getJson('/pos/orders/$orderId');
    final response = ApiResponse.fromJson(
      responseJson,
      (data) => PosOrderModel.fromJson(data as Map<String, dynamic>),
    );

    return response.data!.toEntity();
  }

  List<PosOrder> _ordersFromData(Object? data) {
    if (data is! List) return const [];
    return data
        .whereType<Map<String, dynamic>>()
        .map((json) => PosOrderModel.fromJson(json).toEntity())
        .toList(growable: false);
  }
}
