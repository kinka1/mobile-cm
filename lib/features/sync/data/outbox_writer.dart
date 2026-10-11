import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../domain/entities/outbox_entry.dart';

/// Adds entries to the outbox inside the caller's write transaction.
class OutboxWriter {
  static Future<void> enqueue(
    Transaction txn, {
    required SyncEntryType type,
    required String entityLocalId,
    required String sessionLocalId,
    required int storeId,
    required Map<String, dynamic> payload,
    required DateTime now,
  }) async {
    await txn.insert('outbox', {
      'type': type.wire,
      'entity_local_id': entityLocalId,
      'session_local_id': sessionLocalId,
      'store_id': storeId,
      'payload_json': jsonEncode(payload),
      'state': OutboxState.pending.wire,
      'attempts': 0,
      'created_at': now.toUtc().toIso8601String(),
    });
  }
}
