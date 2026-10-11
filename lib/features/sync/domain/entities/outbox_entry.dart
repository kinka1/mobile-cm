enum SyncEntryType {
  sessionOpen('session_open'),
  order('order'),
  cashMovement('cash_movement'),
  sessionClose('session_close');

  const SyncEntryType(this.wire);

  final String wire;

  static SyncEntryType parse(String value) {
    for (final type in SyncEntryType.values) {
      if (type.wire == value) return type;
    }
    throw ArgumentError('Tipe antrian tidak dikenal: $value');
  }
}

enum OutboxState {
  pending('pending'),
  inFlight('in_flight'),
  failed('failed');

  const OutboxState(this.wire);

  final String wire;

  static OutboxState parse(String value) {
    for (final state in OutboxState.values) {
      if (state.wire == value) return state;
    }
    return OutboxState.pending;
  }
}

class OutboxEntry {
  const OutboxEntry({
    required this.id,
    required this.type,
    required this.entityLocalId,
    required this.sessionLocalId,
    required this.storeId,
    required this.payload,
    required this.state,
    required this.attempts,
    required this.createdAt,
    this.lastErrorCode,
    this.lastError,
    this.nextAttemptAt,
  });

  final int id;
  final SyncEntryType type;
  final String entityLocalId;
  final String sessionLocalId;
  final int storeId;
  final Map<String, dynamic> payload;
  final OutboxState state;
  final int attempts;
  final String? lastErrorCode;
  final String? lastError;
  final DateTime? nextAttemptAt;
  final DateTime createdAt;
}
