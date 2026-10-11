import 'package:calon_mantoe/features/sync/domain/entities/sync_status.dart';

/// Why logout or a store switch must wait, or null when it may go ahead.
///
/// Data still queued belongs to the current account and store, so leaving
/// them would strand it.
String? pendingSyncBlocker(SyncStatus status) {
  if (status.pending <= 0) return null;
  return 'Masih ada ${status.pending} data belum terkirim. Sinkronkan dulu.';
}
