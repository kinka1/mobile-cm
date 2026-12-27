import 'dart:convert';
import 'dart:typed_data';

import 'package:calon_mantoe/core/network/api_client.dart';
import 'package:calon_mantoe/core/network/api_exception.dart';
import 'package:calon_mantoe/features/cashier/data/repositories/api_menu_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';

/// Answers every request with [status] and [body], and remembers the request.
class _Adapter implements HttpClientAdapter {
  _Adapter(this.status, this.body);

  final int status;
  final Object? body;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

/// Fails every request as if the tablet were offline.
class _OfflineAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    throw DioException.connectionError(
      requestOptions: options,
      reason: 'offline',
    );
  }

  @override
  void close({bool force = false}) {}
}

ApiMenuRepository _repository(HttpClientAdapter adapter) {
  final dio = Dio(BaseOptions(baseUrl: 'http://test/api'))
    ..httpClientAdapter = adapter;
  return ApiMenuRepository(ApiClient(dio: dio));
}

void main() {
  setUpAll(
    () => dotenv.loadFromString(envString: 'API_BASE_URL=https://api.test'),
  );

  test('the menu version is read for the store', () async {
    final adapter = _Adapter(200, {
      'status': 'sukses',
      'message': 'ok',
      'data': {
        'store_id': 3,
        'version': 'abc123',
        'changed_at': '2026-12-27T02:15:00.000000Z',
      },
    });

    final version = await _repository(adapter).getMenuVersion(storeId: 3);

    expect(version, 'abc123');
    expect(adapter.requests.single.path, '/pos/menu/version');
    expect(adapter.requests.single.queryParameters, {'store_id': 3});
  });

  test('a server without the version endpoint gives no version', () async {
    final adapter = _Adapter(404, {
      'status': 'gagal',
      'message': 'Not Found',
      'data': null,
    });

    expect(await _repository(adapter).getMenuVersion(storeId: 3), isNull);
  });

  test('an answer without a version gives no version', () async {
    final adapter = _Adapter(200, {
      'status': 'sukses',
      'message': 'ok',
      'data': {'store_id': 3},
    });

    expect(await _repository(adapter).getMenuVersion(storeId: 3), isNull);
  });

  test('being offline is reported, not taken as no version', () async {
    await expectLater(
      _repository(_OfflineAdapter()).getMenuVersion(storeId: 3),
      throwsA(
        isA<ApiException>().having(
          (error) => error.statusCode,
          'statusCode',
          isNull,
        ),
      ),
    );
  });
}
