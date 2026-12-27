import 'dart:convert';
import 'dart:typed_data';

import 'package:calon_mantoe/core/network/api_client.dart';
import 'package:calon_mantoe/features/cashier/data/repositories/api_cashier_session_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';

import 'server_fixtures.dart';

/// Answers each request from [respond] and remembers what was asked.
class _PagedAdapter implements HttpClientAdapter {
  _PagedAdapter(this.respond);

  final Object? Function(RequestOptions options) respond;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return ResponseBody.fromString(
      jsonEncode(respond(options)),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Map<String, Object?> _page(List<Object?> items, {required int page}) => {
  'status': 'sukses',
  'message': 'ok',
  'data': {
    'current_page': page,
    'data': items,
    'per_page': 1,
    'last_page': 2,
    'total': 2,
  },
};

int _pageOf(RequestOptions options) =>
    int.parse(options.queryParameters['page'].toString());

void main() {
  setUpAll(
    () => dotenv.loadFromString(envString: 'API_BASE_URL=https://api.test'),
  );

  ({ApiCashierSessionRepository repo, _PagedAdapter adapter}) build(
    Object? Function(RequestOptions) respond,
  ) {
    final adapter = _PagedAdapter(respond);
    final dio = Dio(BaseOptions(baseUrl: 'http://test/api'))
      ..httpClientAdapter = adapter;
    return (
      repo: ApiCashierSessionRepository(ApiClient(dio: dio)),
      adapter: adapter,
    );
  }

  test('closed sessions are read from every page', () async {
    final api = build(
      (options) => _page([
        serverSessionJson(id: _pageOf(options) == 1 ? 7 : 8),
      ], page: _pageOf(options)),
    );

    final sessions = await api.repo.getClosedSessions(
      storeId: 1,
      fromDate: '2026-12-21',
    );

    expect(sessions.map((session) => session.id), [7, 8]);
    expect(sessions.first.closingCash, 585000);
    expect(sessions.first.closedAt, '2026-12-27T10:00:00.000000Z');
    final first = api.adapter.requests.first;
    expect(first.path, '/pos/cashier-sessions');
    expect(first.queryParameters['store_id'], 1);
    expect(first.queryParameters['status'], 'closed');
    expect(first.queryParameters['from_date'], '2026-12-21');
    expect(first.queryParameters['per_page'], 100);
    expect(api.adapter.requests, hasLength(2));
  });

  test('session orders are read from every page with string money', () async {
    final api = build(
      (options) => _page([
        serverOrderJson(id: _pageOf(options) == 1 ? 101 : 102),
      ], page: _pageOf(options)),
    );

    final orders = await api.repo.getSessionOrders(sessionId: 7);

    expect(orders.map((order) => order.id), [101, 102]);
    expect(orders.first.totalAmount, 42000);
    expect(orders.first.clientOrderNumber, 'T1-261227-0012');
    expect(orders.first.details.last.isCustom, isTrue);
    expect(api.adapter.requests.first.path, '/pos/cashier-sessions/7/orders');
  });

  test('session cash movements are read with string amounts', () async {
    final api = build(
      (options) => _page([
        {
          'id': _pageOf(options) == 1 ? 12 : 13,
          'cashier_session_id': 7,
          'type': 'cash_in',
          'amount': '100000.00',
          'category': 'modal_tambahan',
          'description': 'Tambahan',
        },
      ], page: _pageOf(options)),
    );

    final movements = await api.repo.getSessionCashMovements(sessionId: 7);

    expect(movements.map((movement) => movement.id), [12, 13]);
    expect(movements.first.amount, 100000);
    expect(
      api.adapter.requests.first.path,
      '/pos/cashier-sessions/7/cash-movements',
    );
  });
}
