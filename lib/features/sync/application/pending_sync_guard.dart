import 'package:calon_mantoe/features/sync/domain/entities/sync_status.dart';

/// Why logout or a store switch must wait, or null when it may go ahead.
///
/// Data still queued, or rejected and waiting for the cashier in "perlu
/// perhatian", belongs to the current account and store, so leaving them
/// would strand it.
String? pendingSyncBlocker(SyncStatus status) {
  final unsent = status.pending + status.failed + status.stuck;
  if (unsent <= 0) return null;
  return 'Masih ada $unsent data belum terkirim. Sinkronkan dulu.';
}
