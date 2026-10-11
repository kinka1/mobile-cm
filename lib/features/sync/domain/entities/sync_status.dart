import 'outbox_entry.dart';

class SyncCounts {
  const SyncCounts({
    required this.pending,
    required this.failed,
    required this.pendingByType,
  });

  final int pending;
  final int failed;
  final Map<SyncEntryType, int> pendingByType;
}

enum NetworkState { unknown, online, slow, offline }

/// What the cashier sees about syncing the active store's data.
class SyncStatus {
  const SyncStatus({
    this.network = NetworkState.unknown,
    this.pending = 0,
    this.failed = 0,
    this.pendingByType = const {},
    this.syncing = false,
    this.lastSyncedAt,
    this.lastLatency,
    this.lastError,
  });

  final NetworkState network;

  /// Entries still waiting to be sent.
  final int pending;

  /// Entries the server rejected; they need the cashier's attention.
  final int failed;

  final Map<SyncEntryType, int> pendingByType;
  final bool syncing;

  /// When data last reached the server.
  final DateTime? lastSyncedAt;

  final Duration? lastLatency;

  /// Why the last round failed; null after a round without a failure.
  final String? lastError;

  String get label => switch (network) {
    NetworkState.online =>
      pending == 0 ? 'Online · tersinkron' : 'Online · $pending menunggu',
    NetworkState.slow => 'Lambat · $pending menunggu',
    NetworkState.offline => 'Offline · $pending menunggu',
    NetworkState.unknown => pending == 0 ? 'Tersinkron' : '$pending menunggu',
  };

  SyncStatus copyWith({
    NetworkState? network,
    int? pending,
    int? failed,
    Map<SyncEntryType, int>? pendingByType,
    bool? syncing,
    DateTime? lastSyncedAt,
    Duration? lastLatency,
    String? lastError,
    bool clearLastError = false,
  }) {
    return SyncStatus(
      network: network ?? this.network,
      pending: pending ?? this.pending,
      failed: failed ?? this.failed,
      pendingByType: pendingByType ?? this.pendingByType,
      syncing: syncing ?? this.syncing,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      lastLatency: lastLatency ?? this.lastLatency,
      lastError: clearLastError ? null : lastError ?? this.lastError,
    );
  }
}
