import 'outbox_entry.dart';

class SyncCounts {
  const SyncCounts({
    required this.pending,
    required this.failed,
    required this.pendingByType,
    this.stuck = 0,
    this.otherStores = 0,
  });

  /// Entries waiting to be sent, without the stuck ones.
  final int pending;
  final int failed;

  /// Pending entries the server keeps asking to resend (see
  /// [OutboxEntry.isStuck]).
  final int stuck;

  /// Entries other stores still have to send, e.g. queued before the
  /// account's store changed. Rejected ones are not counted.
  final int otherStores;

  /// [pending] per entry type.
  final Map<SyncEntryType, int> pendingByType;
}

enum NetworkState { unknown, online, slow, offline }

/// What the cashier sees about syncing the active store's data.
class SyncStatus {
  const SyncStatus({
    this.network = NetworkState.unknown,
    this.pending = 0,
    this.failed = 0,
    this.stuck = 0,
    this.otherStores = 0,
    this.pendingByType = const {},
    this.syncing = false,
    this.lastSyncedAt,
    this.lastLatency,
    this.lastError,
    this.refused = false,
    this.dataVersion = 0,
  });

  final NetworkState network;

  /// Entries still waiting to be sent, without the stuck ones.
  final int pending;

  /// Entries the server rejected; they need the cashier's attention.
  final int failed;

  /// Entries the server keeps asking to resend; they need the cashier's
  /// attention too, but are still sent.
  final int stuck;

  /// Entries other stores still have to send; each round sends them too.
  final int otherStores;

  final Map<SyncEntryType, int> pendingByType;
  final bool syncing;

  /// When data last reached the server.
  final DateTime? lastSyncedAt;

  final Duration? lastLatency;

  /// Why the last round failed; null after a round without a failure.
  final String? lastError;

  /// The server refused the last round's whole request for this account (a
  /// 4xx other than 401, 408 and 429), so waiting will not send the data.
  final bool refused;

  /// Grows whenever sync changed local data (results applied, or an entry
  /// retried or ignored). Providers that show local data watch it.
  final int dataVersion;

  /// Entries listed under "perlu perhatian".
  int get attention => failed + stuck;

  /// Entries waiting to be sent, from every store.
  int get waiting => pending + otherStores;

  String get label => switch (network) {
    NetworkState.online =>
      waiting == 0 ? 'Online · tersinkron' : 'Online · $waiting menunggu',
    NetworkState.slow => 'Lambat · $waiting menunggu',
    NetworkState.offline => 'Offline · $waiting menunggu',
    NetworkState.unknown => waiting == 0 ? 'Tersinkron' : '$waiting menunggu',
  };

  SyncStatus copyWith({
    NetworkState? network,
    int? pending,
    int? failed,
    int? stuck,
    int? otherStores,
    Map<SyncEntryType, int>? pendingByType,
    bool? syncing,
    DateTime? lastSyncedAt,
    Duration? lastLatency,
    String? lastError,
    bool clearLastError = false,
    bool? refused,
    int? dataVersion,
  }) {
    return SyncStatus(
      network: network ?? this.network,
      pending: pending ?? this.pending,
      failed: failed ?? this.failed,
      stuck: stuck ?? this.stuck,
      otherStores: otherStores ?? this.otherStores,
      pendingByType: pendingByType ?? this.pendingByType,
      syncing: syncing ?? this.syncing,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      lastLatency: lastLatency ?? this.lastLatency,
      lastError: clearLastError ? null : lastError ?? this.lastError,
      refused: refused ?? this.refused,
      dataVersion: dataVersion ?? this.dataVersion,
    );
  }
}
