import 'package:calon_mantoe/core/database/database_providers.dart';
import 'package:calon_mantoe/core/database/local_database.dart';
import 'package:calon_mantoe/core/debug/app_logger.dart';
import 'package:calon_mantoe/core/network/api_exception.dart';
import 'package:calon_mantoe/features/auth/application/auth_providers.dart';
import 'package:calon_mantoe/features/cashier/application/cart_providers.dart';
import 'package:calon_mantoe/features/cashier/application/cashier_session_providers.dart';
import 'package:calon_mantoe/features/cashier/application/offline_bootstrapper.dart';
import 'package:calon_mantoe/features/cashier/data/local/server_history_writer.dart';
import 'package:calon_mantoe/features/cashier/data/repositories/api_cashier_session_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Copies the store's recent closed cashier sessions, with their orders and
/// cash movements, from the server into the tablet, so Riwayat and Rekap Kas
/// show them after a reinstall or on a tablet that did not make them.
class ServerHistoryImporter {
  ServerHistoryImporter({
    required this.db,
    required this.remote,
    required this.now,
  });

  final LocalDatabase db;
  final ApiCashierSessionRepository remote;
  final DateTime Function() now;

  static const _writer = ServerHistoryWriter();

  /// How many days back, before today in WIB, sessions are imported. It
  /// stays inside the 7 days the tablet keeps synced sessions, so a session
  /// is not purged right after it comes in.
  static const _daysBack = 6;

  /// Imports the closed sessions opened from six days ago (WIB) that the
  /// tablet does not hold yet, and returns how many it imported. A closed
  /// session does not change, so one the tablet holds is not read again.
  Future<int> importRecent({required int storeId}) async {
    final sessions = await remote.getClosedSessions(
      storeId: storeId,
      fromDate: _fromDate(),
    );
    var imported = 0;
    for (final session in sessions) {
      final database = await db.database;
      final held = await _writer.findSession(
        database,
        serverId: session.id,
        clientId: session.clientId,
      );
      if (held != null) continue;
      final orders = await remote.getSessionOrders(sessionId: session.id);
      final movements = await remote.getSessionCashMovements(
        sessionId: session.id,
      );
      final stored = await db.transaction((txn) async {
        // Another import may have stored it while this one read the server.
        final again = await _writer.findSession(
          txn,
          serverId: session.id,
          clientId: session.clientId,
        );
        if (again != null) return false;
        final sessionId = await _writer.insertClosedSession(txn, session);
        await _writer.insertOrders(txn, sessionId: sessionId, orders: orders);
        await _writer.insertCashMovements(
          txn,
          sessionId: sessionId,
          movements: movements,
        );
        return true;
      });
      if (stored) imported++;
    }
    return imported;
  }

  String _fromDate() {
    final wib = now().toUtc().add(const Duration(hours: 7));
    final from = DateTime.utc(wib.year, wib.month, wib.day - _daysBack);
    final month = from.month.toString().padLeft(2, '0');
    final day = from.day.toString().padLeft(2, '0');
    return '${from.year}-$month-$day';
  }
}

/// What importing the server's history gave the screen that asked for it.
class ServerHistoryImportResult {
  const ServerHistoryImportResult({this.imported = 0, this.notice});

  /// How many sessions came in.
  final int imported;

  /// What to tell the cashier when the server refused; null otherwise.
  /// Being offline is not worth a notice: the tablet's own data shows.
  final String? notice;
}

final serverHistoryImporterProvider = Provider<ServerHistoryImporter>((ref) {
  return ServerHistoryImporter(
    db: ref.watch(localDatabaseProvider),
    remote: ref.watch(apiCashierSessionRepositoryProvider),
    now: ref.watch(clockProvider),
  );
});

/// Imports the store's recent closed sessions each time Riwayat or Rekap Kas
/// opens. When sessions came in, both lists read the tablet again.
final serverHistoryImportProvider =
    FutureProvider.autoDispose<ServerHistoryImportResult>((ref) async {
      final storeId = ref.watch(
        authControllerProvider.select(
          (auth) => auth.value?.user?.currentStoreId ?? 1,
        ),
      );
      try {
        final imported = await ref
            .read(serverHistoryImporterProvider)
            .importRecent(storeId: storeId);
        if (imported > 0 && ref.mounted) {
          ref.invalidate(posOrdersProvider);
          ref.invalidate(cashierSessionsProvider);
        }
        return ServerHistoryImportResult(imported: imported);
      } on ApiException catch (error) {
        final status = error.statusCode;
        if (status == null) {
          return const ServerHistoryImportResult();
        }
        AppLogger.error('HISTORY', 'Impor riwayat server gagal', error);
        return ServerHistoryImportResult(
          notice: 'Riwayat dari server belum termuat (kode $status).',
        );
      } catch (error, stackTrace) {
        AppLogger.error(
          'HISTORY',
          'Impor riwayat server gagal',
          '$error\n$stackTrace',
        );
        return const ServerHistoryImportResult(
          notice: 'Riwayat dari server belum termuat.',
        );
      }
    });
