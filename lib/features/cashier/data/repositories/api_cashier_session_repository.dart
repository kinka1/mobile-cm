import 'package:calon_mantoe/core/debug/app_logger.dart';
import 'package:calon_mantoe/core/network/api_client.dart';
import 'package:calon_mantoe/core/network/api_exception.dart';
import 'package:calon_mantoe/core/network/api_response.dart';
import 'package:calon_mantoe/features/cashier/data/models/cash_movement_model.dart';
import 'package:calon_mantoe/features/cashier/data/models/cashier_session_print_summary_model.dart';
import 'package:calon_mantoe/features/cashier/data/models/cashier_session_model.dart';
import 'package:calon_mantoe/features/cashier/data/models/cashier_session_summary_model.dart';
import 'package:calon_mantoe/features/cashier/data/models/pos_order_model.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cash_movement.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cashier_session.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cashier_session_print_summary.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cashier_session_summary.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_order.dart';
import 'package:calon_mantoe/features/cashier/domain/repositories/cashier_session_repository.dart';

class ApiCashierSessionRepository implements CashierSessionRepository {
  const ApiCashierSessionRepository(this._apiClient);

  final ApiClient _apiClient;

  @override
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

  @override
  Future<List<CashierSession>> getSessions({
    required int storeId,
    String? status,
    int perPage = 100,
  }) async {
    final responseJson = await _apiClient.getJson(
      '/pos/cashier-sessions',
      queryParameters: {
        'store_id': storeId,
        'per_page': perPage,
        'status': ?status,
      },
    );
    final response = ApiResponse.fromJson(
      responseJson,
      (data) => PaginatedResponse.fromJson(data, CashierSessionModel.fromJson),
    );

    return response.data?.data.map((model) => model.toEntity()).toList() ?? [];
  }

  @override
  Future<CashierSessionSummary> getSummary({required int sessionId}) async {
    final responseJson = await _apiClient.getJson(
      '/pos/cashier-sessions/$sessionId/summary',
    );
    final response = ApiResponse.fromJson(
      responseJson,
      (data) =>
          CashierSessionSummaryModel.fromJson(data as Map<String, dynamic>),
    );
    final summary = response.data?.toEntity();
    if (summary == null) {
      throw const ApiException('Ringkasan kasir tidak ditemukan.');
    }
    return summary;
  }

  @override
  Future<CashierSessionPrintSummary> getPrintSummary({
    required int sessionId,
  }) async {
    final responseJson = await _apiClient.getJson(
      '/pos/cashier-sessions/$sessionId/print-summary',
    );
    final response = ApiResponse.fromJson(
      responseJson,
      (data) => CashierSessionPrintSummaryModel.fromJson(
        data is Map<String, dynamic> ? data : const {},
      ),
    );
    final printSummary = response.data?.toEntity();
    if (printSummary == null) {
      throw const ApiException('Ringkasan cetak kasir tidak ditemukan.');
    }
    return printSummary;
  }

  @override
  Future<List<PosOrder>> getOrders({
    required int sessionId,
    int perPage = 100,
  }) async {
    final responseJson = await _apiClient.getJson(
      '/pos/cashier-sessions/$sessionId/orders',
      queryParameters: {'per_page': perPage},
    );
    final response = ApiResponse.fromJson(
      responseJson,
      (data) => PaginatedResponse.fromJson(data, PosOrderModel.fromJson),
    );

    return response.data?.data.map((model) => model.toEntity()).toList() ?? [];
  }

  @override
  Future<void> addCashMovement({
    required int sessionId,
    required String type,
    required double amount,
    String? category,
    String? description,
  }) async {
    final normalizedCategory = _normalizeNullableText(category);
    final normalizedDescription = _normalizeNullableText(description);
    final body = <String, dynamic>{'type': type, 'amount': amount};
    if (normalizedCategory != null) body['category'] = normalizedCategory;
    if (normalizedDescription != null) {
      body['description'] = normalizedDescription;
    }
    final responseJson = await _apiClient.postJson(
      '/pos/cashier-sessions/$sessionId/cash-movements',
      body: body,
    );
    ApiResponse.fromJson<CashMovementModel>(
      responseJson,
      (data) => CashMovementModel.fromJson(data as Map<String, dynamic>),
    );
  }

  @override
  Future<List<CashMovement>> getCashMovements({
    required int sessionId,
    int perPage = 100,
  }) async {
    final responseJson = await _apiClient.getJson(
      '/pos/cashier-sessions/$sessionId/cash-movements',
      queryParameters: {'per_page': perPage},
    );
    final response = ApiResponse.fromJson(
      responseJson,
      (data) => PaginatedResponse.fromJson(data, CashMovementModel.fromJson),
    );

    return response.data?.data.map((model) => model.toEntity()).toList() ?? [];
  }

  @override
  Future<CashierSession> openSession({
    required int storeId,
    required double openingCash,
    String? openingNotes,
  }) async {
    final body = {
      'store_id': storeId,
      'opening_cash': openingCash,
      if (openingNotes != null && openingNotes.isNotEmpty)
        'opening_notes': openingNotes,
    };
    AppLogger.info('OPEN_CASHIER', 'POST /pos/cashier-sessions/open');
    AppLogger.data('OPEN_CASHIER', 'request.body', body);

    final responseJson = await _apiClient.postJson(
      '/pos/cashier-sessions/open',
      body: body,
    );
    AppLogger.data('OPEN_CASHIER', 'raw.success.response', responseJson);

    final response = ApiResponse.fromJson(
      responseJson,
      (data) => CashierSessionModel.fromJson(data as Map<String, dynamic>),
    );
    final session = response.data?.toEntity();
    if (session == null) {
      throw const ApiException('Gagal membuka kasir.');
    }
    return session;
  }

  @override
  Future<CashierSession> closeSession({
    required int sessionId,
    required double closingCash,
    String? closingNotes,
  }) async {
    final body = {
      'closing_cash': closingCash,
      if (closingNotes != null && closingNotes.isNotEmpty)
        'closing_notes': closingNotes,
    };
    AppLogger.info(
      'CLOSE_CASHIER',
      'POST /pos/cashier-sessions/$sessionId/close',
    );
    AppLogger.data('CLOSE_CASHIER', 'request.body', body);

    final responseJson = await _apiClient.postJson(
      '/pos/cashier-sessions/$sessionId/close',
      body: body,
    );
    AppLogger.data('CLOSE_CASHIER', 'raw.success.response', responseJson);

    final response = ApiResponse.fromJson(
      responseJson,
      (data) => CashierSessionModel.fromJson(data as Map<String, dynamic>),
    );
    final session = response.data?.toEntity();
    if (session == null) {
      throw ApiException(response.message);
    }
    return session;
  }

  String? _normalizeNullableText(String? value) {
    final text = value?.trim();
    if (text == null || text.isEmpty) return null;
    return text;
  }
}
