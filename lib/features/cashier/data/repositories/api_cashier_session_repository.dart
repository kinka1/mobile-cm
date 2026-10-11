import 'package:calon_mantoe/core/network/api_client.dart';
import 'package:calon_mantoe/core/network/api_response.dart';
import 'package:calon_mantoe/features/cashier/data/models/cashier_session_model.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cashier_session.dart';

/// Reads the cashier session the server has open, once, when a store is
/// prepared for offline use. Every session write goes through the outbox.
class ApiCashierSessionRepository {
  const ApiCashierSessionRepository(this._apiClient);

  final ApiClient _apiClient;

  Future<CashierSession?> getCurrentSession({required int storeId}) async {
    final responseJson = await _apiClient.getJson(
      '/pos/cashier-sessions/current',
      queryParameters: {'store_id': storeId},
    );
    final response = ApiResponse.fromJson<CashierSessionModel?>(
      responseJson,
      (data) => data == null
          ? null
          : CashierSessionModel.fromJson(data as Map<String, dynamic>),
    );

    return response.data?.toEntity();
  }
}
