import 'package:calon_mantoe/core/network/api_client.dart';
import 'package:calon_mantoe/core/network/api_exception.dart';
import 'package:calon_mantoe/core/network/api_response.dart';
import 'package:calon_mantoe/features/cashier/data/models/cash_movement_model.dart';
import 'package:calon_mantoe/features/cashier/data/models/cashier_session_model.dart';
import 'package:calon_mantoe/features/cashier/data/models/pos_order_model.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cashier_session.dart';

/// Reads cashier sessions the server already has: the open one when a store
/// is prepared for offline use, and recent ones with their orders and cash
/// movements to copy into the tablet. Every session write goes through the
/// outbox.
class ApiCashierSessionRepository {
  const ApiCashierSessionRepository(this._apiClient);

  final ApiClient _apiClient;

  /// Largest page the app asks for; the server may answer with less.
  static const _perPage = 100;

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

  /// The store's closed sessions opened on or after [fromDate]
  /// (`yyyy-MM-dd`), from every page.
  Future<List<CashierSessionModel>> getClosedSessions({
    required int storeId,
    required String fromDate,
  }) {
    return _readAllPages('/pos/cashier-sessions', {
      'store_id': storeId,
      'status': 'closed',
      'from_date': fromDate,
    }, CashierSessionModel.fromJson);
  }

  /// Every order of the server session [sessionId], with its items and
  /// payment.
  Future<List<PosOrderModel>> getSessionOrders({required int sessionId}) {
    return _readAllPages(
      '/pos/cashier-sessions/$sessionId/orders',
      const {},
      PosOrderModel.fromJson,
    );
  }

  /// Every cash movement of the server session [sessionId].
  Future<List<CashMovementModel>> getSessionCashMovements({
    required int sessionId,
  }) {
    return _readAllPages(
      '/pos/cashier-sessions/$sessionId/cash-movements',
      const {},
      CashMovementModel.fromJson,
    );
  }

  Future<List<T>> _readAllPages<T>(
    String path,
    Map<String, Object?> query,
    T Function(Map<String, dynamic> json) parseItem,
  ) async {
    final items = <T>[];
    var page = 1;
    while (true) {
      final responseJson = await _apiClient.getJson(
        path,
        queryParameters: {...query, 'per_page': _perPage, 'page': page},
      );
      final ApiResponse<PaginatedResponse<T>> response;
      try {
        response = ApiResponse.fromJson<PaginatedResponse<T>>(
          responseJson,
          (data) => PaginatedResponse.fromJson(data, parseItem),
        );
      } on FormatException {
        throw const ApiException(
          'Format data riwayat dari server tidak valid.',
        );
      }
      final result = response.data;
      if (result == null) break;
      items.addAll(result.data);
      if (result.data.isEmpty || page >= result.lastPage) break;
      page++;
    }
    return items;
  }
}
