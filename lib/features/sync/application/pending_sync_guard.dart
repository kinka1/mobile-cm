import 'package:calon_mantoe/features/sync/domain/entities/sync_status.dart';

/// Why logout or a store switch must wait, or null when it may go ahead.
///
/// Data still queued, or rejected and waiting for the cashier in "perlu
/// perhatian", belongs to the current account and store, so leaving them
/// would strand it. When the server refuses this account's data, waiting
/// would never end: the data stays on the tablet for another account, see
/// [refusedSyncNotice].
String? pendingSyncBlocker(SyncStatus status) {
  final unsent = _unsent(status);
  if (unsent <= 0 || status.refused) return null;
  return 'Masih ada $unsent data belum terkirim. Sinkronkan dulu.';
}

/// What to tell a cashier who leaves while the server refuses this
/// account's data, or null when nothing is left behind that way.
String? refusedSyncNotice(SyncStatus status) {
  final unsent = _unsent(status);
  if (unsent <= 0 || !status.refused) return null;
  return 'Server menolak data dari akun ini: ${status.lastError}. '
      '$unsent data tetap tersimpan di tablet dan dikirim setelah kasir lain masuk.';
}

int _unsent(SyncStatus status) => status.pending + status.failed + status.stuck;
