import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../domain/entities/outbox_entry.dart';
import '../domain/entities/sync_result.dart';
import '../domain/repositories/sync_repository.dart';

class ApiSyncRepository implements SyncRepository {
  ApiSyncRepository(this._client, {this.now = DateTime.now});

  static const _syncTimeout = Duration(seconds: 30);
  static const _invalidResponse = 'Respons sinkron tidak valid.';

  final ApiClient _client;
  final DateTime Function() now;

  @override
  Future<List<SyncResult>> push({
    required int storeId,
    required List<OutboxEntry> entries,
  }) async {
    final json = await _client.postJsonWithTimeout(
      '/pos/sync',
      body: {
        'store_id': storeId,
        'entries': [
          for (final entry in entries)
            {
              'local_id': entry.entityLocalId,
              'type': entry.type.wire,
              'payload': entry.payload,
            },
        ],
      },
      receiveTimeout: _syncTimeout,
    );
    return _parseResults(json);
  }

  @override
  Future<Duration> ping() async {
    final start = now();
    await _client.getJson('/me');
    return now().difference(start);
  }

  List<SyncResult> _parseResults(Map<String, dynamic> json) {
    final data = json['data'];
    final results = data is Map ? data['results'] : null;
    if (results is! List) throw const ApiException(_invalidResponse);
    return [
      for (final item in results)
        if (item is Map)
          _parseResult(Map<String, dynamic>.from(item))
        else
          throw const ApiException(_invalidResponse),
    ];
  }

  SyncResult _parseResult(Map<String, dynamic> json) {
    final localId = json['local_id'];
    final status = json['status'];
    try {
      return SyncResult(
        localId: localId is String ? localId : '',
        status: SyncResultStatus.parse(status is String ? status : ''),
        serverId: (json['server_id'] as num?)?.toInt(),
        orderNumber: json['order_number'] as String?,
        code: json['code'] as String?,
        message: json['message'] as String?,
        duplicate: json['duplicate'] == true,
      );
    } on TypeError {
      throw const ApiException(_invalidResponse);
    }
  }
}
