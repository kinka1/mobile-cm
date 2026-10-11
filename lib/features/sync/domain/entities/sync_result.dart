enum SyncResultStatus {
  ok,
  rejected,
  retry;

  static SyncResultStatus parse(String value) {
    for (final status in SyncResultStatus.values) {
      if (status.name == value) return status;
    }
    return SyncResultStatus.retry;
  }
}

/// Server verdict for one synced entry.
class SyncResult {
  const SyncResult({
    required this.localId,
    required this.status,
    this.serverId,
    this.orderNumber,
    this.code,
    this.message,
    this.duplicate = false,
  });

  final String localId;
  final SyncResultStatus status;
  final int? serverId;
  final String? orderNumber;
  final String? code;
  final String? message;
  final bool duplicate;
}
