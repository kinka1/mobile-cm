import 'dart:convert';
import 'dart:typed_data';

import 'package:calon_mantoe/core/network/api_client.dart';
import 'package:calon_mantoe/core/network/api_exception.dart';
import 'package:calon_mantoe/features/sync/data/api_sync_repository.dart';
import 'package:calon_mantoe/features/sync/domain/entities/outbox_entry.dart';
import 'package:calon_mantoe/features/sync/domain/entities/sync_result.dart';
import 'package:dio/dio.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';

class _CapturingAdapter implements HttpClientAdapter {
  _CapturingAdapter(this.respond);

  final (int, Object?) Function(RequestOptions options) respond;
  RequestOptions? last;
  Object? lastBody;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    last = options;
    if (requestStream != null) {
      final bytes = <int>[];
      await for (final chunk in requestStream) {
        bytes.addAll(chunk);
      }
      lastBody = bytes.isEmpty ? null : jsonDecode(utf8.decode(bytes));
    }
    final (status, body) = respond(options);
    return ResponseBody.fromString(
      body is String ? body : jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

OutboxEntry _entry() => OutboxEntry(
  id: 1,
  type: SyncEntryType.order,
  entityLocalId: 'uuid-1',
  sessionLocalId: 's1',
  storeId: 1,
  payload: const {'total': 22000},
  state: OutboxState.inFlight,
  attempts: 0,
  createdAt: DateTime.utc(2026, 10, 11),
);

({ApiSyncRepository repo, _CapturingAdapter adapter}) _build(
  (int, Object?) Function(RequestOptions) respond, {
  DateTime Function()? now,
}) {
  final adapter = _CapturingAdapter(respond);
  final dio = Dio(BaseOptions(baseUrl: 'http://test/api'))
    ..httpClientAdapter = adapter;
  return (
    repo: ApiSyncRepository(ApiClient(dio: dio), now: now ?? DateTime.now),
    adapter: adapter,
  );
}

(int, Object?) _ok(List<Map<String, Object?>> results) => (
  200,
  {
    'status': 'sukses',
    'message': 'ok',
    'data': {'results': results},
  },
);

void main() {
  setUpAll(
    () => dotenv.loadFromString(envString: 'API_BASE_URL=https://api.test'),
  );

  test('push sends the contract body', () async {
    final t = _build((_) => _ok([]));
    await t.repo.push(storeId: 1, entries: [_entry()]);

    expect(t.adapter.last!.path, '/pos/sync');
    expect(t.adapter.last!.method, 'POST');
    expect(t.adapter.last!.receiveTimeout, const Duration(seconds: 30));
    final body = t.adapter.lastBody as Map<String, dynamic>;
    expect(body['store_id'], 1);
    expect((body['entries'] as List).first, {
      'local_id': 'uuid-1',
      'type': 'order',
      'payload': {'total': 22000},
    });
  });

  test('push parses ok rejected and retry results', () async {
    final t = _build(
      (_) => _ok([
        {
          'local_id': 'a',
          'status': 'ok',
          'server_id': 31,
          'order_number': 'ORD-1',
          'duplicate': true,
        },
        {
          'local_id': 'b',
          'status': 'rejected',
          'code': 'product_not_found',
          'message': 'Produk tidak ditemukan.',
        },
        {'local_id': 'c', 'status': 'retry', 'code': 'session_unknown'},
        {'local_id': 'd', 'status': 'aneh'},
      ]),
    );
    final results = await t.repo.push(storeId: 1, entries: [_entry()]);

    expect(results[0].status, SyncResultStatus.ok);
    expect(results[0].serverId, 31);
    expect(results[0].orderNumber, 'ORD-1');
    expect(results[0].duplicate, isTrue);
    expect(results[1].status, SyncResultStatus.rejected);
    expect(results[1].code, 'product_not_found');
    expect(results[1].message, 'Produk tidak ditemukan.');
    expect(results[1].serverId, isNull);
    expect(results[1].duplicate, isFalse);
    expect(results[2].status, SyncResultStatus.retry);
    expect(results[3].status, SyncResultStatus.retry);
  });

  test('push turns malformed responses into ApiException', () async {
    for (final body in <Object?>[
      {'data': null},
      {
        'data': {'results': 'x'},
      },
      {
        'data': {
          'results': ['x'],
        },
      },
    ]) {
      final t = _build((_) => (200, body));
      await expectLater(
        t.repo.push(storeId: 1, entries: [_entry()]),
        throwsA(
          isA<ApiException>()
              .having(
                (e) => e.message,
                'message',
                'Respons sinkron tidak valid.',
              )
              .having((e) => e.statusCode, 'statusCode', isNull),
        ),
      );
    }
    final t = _build((_) => (200, '[1,2]'));
    await expectLater(
      t.repo.push(storeId: 1, entries: [_entry()]),
      throwsA(
        isA<ApiException>().having(
          (e) => e.message,
          'message',
          'Format response API tidak valid.',
        ),
      ),
    );
  });

  test('push keeps the http status of a failed request', () async {
    final t = _build((_) => (422, {'status': 'gagal', 'message': 'Salah'}));
    await expectLater(
      t.repo.push(storeId: 1, entries: [_entry()]),
      throwsA(
        isA<ApiException>().having((e) => e.statusCode, 'statusCode', 422),
      ),
    );
  });

  test('ping measures GET /me', () async {
    var ticks = 0;
    final base = DateTime.utc(2026, 10, 11);
    final t = _build(
      (_) => (200, {'status': 'sukses', 'data': {}}),
      now: () => base.add(Duration(milliseconds: 250 * ticks++)),
    );
    final latency = await t.repo.ping();

    expect(t.adapter.last!.path, '/me');
    expect(t.adapter.last!.method, 'GET');
    expect(latency, const Duration(milliseconds: 250));
  });
}
