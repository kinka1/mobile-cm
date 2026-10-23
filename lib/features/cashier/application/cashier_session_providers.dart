import 'dart:async';

import 'package:calon_mantoe/core/database/database_providers.dart';
import 'package:calon_mantoe/core/debug/app_logger.dart';
import 'package:calon_mantoe/core/network/api_exception.dart';
import 'package:calon_mantoe/features/auth/application/auth_providers.dart';
import 'package:calon_mantoe/features/cashier/application/sync_refresh.dart';
import 'package:calon_mantoe/features/cashier/data/local/local_cashier_session_repository.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cash_movement.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cashier_session.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cashier_session_print_summary.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cashier_session_summary.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_order.dart';
import 'package:calon_mantoe/features/cashier/domain/repositories/cashier_session_repository.dart';
import 'package:calon_mantoe/features/sync/application/sync_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final cashierSessionRepositoryProvider = Provider<CashierSessionRepository>((
  ref,
) {
  return LocalCashierSessionRepository(
    ref.watch(localDatabaseProvider),
    ref.watch(clockProvider),
  );
});

final currentCashierSessionProvider =
    AsyncNotifierProvider<CurrentCashierSessionController, CashierSession?>(
      CurrentCashierSessionController.new,
    );

final cashierSessionsProvider = FutureProvider<List<CashierSession>>((ref) {
  watchSyncedData(ref);
  final storeId = ref
      .watch(authControllerProvider)
      .when(
        data: (auth) => auth.user?.currentStoreId ?? 1,
        error: (_, _) => 1,
        loading: () => 1,
      );
  return ref
      .watch(cashierSessionRepositoryProvider)
      .getSessions(storeId: storeId, perPage: 100);
});

final cashierSessionByIdProvider = Provider.family<CashierSession?, int>((
  ref,
  sessionId,
) {
  final current = ref.watch(currentCashierSessionProvider).value;
  if (current?.id == sessionId) return current;
  final sessions = ref.watch(cashierSessionsProvider).value ?? const [];
  for (final session in sessions) {
    if (session.id == sessionId) return session;
  }
  return null;
});

final cashierSessionSummaryProvider =
    FutureProvider.family<CashierSessionSummary, int>((ref, sessionId) {
      watchSyncedData(ref);
      return ref
          .watch(cashierSessionRepositoryProvider)
          .getSummary(sessionId: sessionId);
    });

final cashierSessionOrdersProvider = FutureProvider.family<List<PosOrder>, int>(
  (ref, sessionId) {
    watchSyncedData(ref);
    return ref
        .watch(cashierSessionRepositoryProvider)
        .getOrders(sessionId: sessionId);
  },
);

final cashierSessionPrintSummaryProvider =
    FutureProvider.family<CashierSessionPrintSummary, int>((ref, sessionId) {
      watchSyncedData(ref);
      return ref
          .watch(cashierSessionRepositoryProvider)
          .getPrintSummary(sessionId: sessionId);
    });

final cashMovementsProvider = FutureProvider.family<List<CashMovement>, int>((
  ref,
  sessionId,
) {
  watchSyncedData(ref);
  return ref
      .watch(cashierSessionRepositoryProvider)
      .getCashMovements(sessionId: sessionId);
});

/// What closing the cashier left for the sync, measured after the sync
/// attempt and before the close itself was queued.
class CashierCloseOutcome {
  const CashierCloseOutcome({required this.unsent, required this.attention});

  /// Entries still waiting to be sent.
  final int unsent;

  /// Entries listed under "perlu perhatian" (rejected or stuck).
  final int attention;

  /// The message shown after closing.
  String get message {
    if (unsent > 0) {
      return '$unsent data belum terkirim. Data akan dikirim otomatis saat jaringan tersedia.';
    }
    if (attention > 0) {
      return 'Kasir berhasil ditutup. $attention data perlu perhatian di menu Sinkronisasi.';
    }
    return 'Kasir berhasil ditutup.';
  }
}

class CurrentCashierSessionController extends AsyncNotifier<CashierSession?> {
  static const _closeSyncTimeout = Duration(seconds: 10);

  @override
  Future<CashierSession?> build() async {
    watchSyncedData(ref);
    final auth = ref
        .watch(authControllerProvider)
        .when(data: (auth) => auth, error: (_, _) => null, loading: () => null);
    final user = auth?.user;
    final employeeId = user?.employeeId;
    if (user == null || employeeId == null) {
      AppLogger.info(
        'SESSION',
        'skip current session check: no user or employee',
      );
      return null;
    }

    final storeId = user.currentStoreId ?? 1;
    AppLogger.info(
      'SESSION',
      'checking current session storeId=$storeId employeeId=$employeeId',
    );
    final session = await ref
        .watch(cashierSessionRepositoryProvider)
        .getCurrentSession(storeId: storeId, employeeId: employeeId);
    AppLogger.info(
      'SESSION',
      session == null
          ? 'no open cashier session found'
          : 'current session id=${session.id} status=${session.status} openingCash=${session.openingCash}',
    );
    return session;
  }

  Future<void> openSession({
    required double openingCash,
    String? openingNotes,
  }) async {
    final auth = ref
        .read(authControllerProvider)
        .when(data: (auth) => auth, error: (_, _) => null, loading: () => null);
    final user = auth?.user;
    if (user == null) {
      AppLogger.error('SESSION', 'open cashier failed: user is null');
      throw const ApiException('User belum login.');
    }

    final employeeId = user.employeeId;
    if (employeeId == null) {
      AppLogger.error('SESSION', 'open cashier failed: employeeId is null');
      throw const ApiException('Akun ini belum terhubung dengan karyawan.');
    }

    final storeId = user.currentStoreId ?? 1;
    AppLogger.info(
      'SESSION',
      'opening cashier storeId=$storeId employeeId=${user.employeeId} openingCash=$openingCash',
    );
    try {
      final session = await ref
          .read(cashierSessionRepositoryProvider)
          .openSession(
            storeId: storeId,
            employeeId: employeeId,
            openingCash: openingCash,
            openingNotes: openingNotes,
            employeeName: user.name,
            storeName: _loadedStoreName(storeId),
          );
      state = AsyncData(session);
      AppLogger.info(
        'SESSION',
        'open cashier success sessionId=${session.id} status=${session.status}',
      );
      unawaited(ref.read(syncControllerProvider.notifier).nudge());
    } catch (error) {
      AppLogger.error('SESSION', 'open cashier failed', error);
      rethrow;
    }
  }

  /// Tries to send the queue for [_closeSyncTimeout], closes the session
  /// locally, and returns what was still unsent or needed attention before
  /// the close itself was queued.
  Future<CashierCloseOutcome> closeSession({
    required double closingCash,
    String? closingNotes,
  }) async {
    final session = state.when(
      data: (session) => session,
      error: (_, _) => null,
      loading: () => null,
    );
    if (session == null) {
      AppLogger.error('SESSION', 'close cashier failed: session is null');
      throw const ApiException('Tidak ada sesi kasir aktif.');
    }

    AppLogger.info(
      'SESSION',
      'closing cashier sessionId=${session.id} closingCash=$closingCash',
    );
    try {
      final sync = ref.read(syncControllerProvider.notifier);
      await sync.syncNow(timeout: _closeSyncTimeout);
      // When the budget ran out mid-round, the counts in the status are from
      // before the round.
      await sync.refreshCounts();
      final status = ref.read(syncControllerProvider);
      final outcome = CashierCloseOutcome(
        unsent: status.pending,
        attention: status.attention,
      );
      final closedSession = await ref
          .read(cashierSessionRepositoryProvider)
          .closeSession(
            sessionId: session.id,
            closingCash: closingCash,
            closingNotes: closingNotes,
          );
      state = AsyncData(closedSession);
      AppLogger.info(
        'SESSION',
        'close cashier success sessionId=${closedSession.id} status=${closedSession.status}',
      );
      unawaited(sync.nudge());
      return outcome;
    } catch (error) {
      AppLogger.error('SESSION', 'close cashier failed', error);
      rethrow;
    }
  }

  Future<void> addCashMovement({
    required String type,
    required double amount,
    String? category,
    String? description,
  }) async {
    final session = state.value;
    if (session == null) {
      throw const ApiException('Tidak ada sesi kasir aktif.');
    }
    await ref
        .read(cashierSessionRepositoryProvider)
        .addCashMovement(
          sessionId: session.id,
          type: type,
          amount: amount,
          category: category,
          description: description,
        );
    ref.invalidate(cashierSessionSummaryProvider(session.id));
    ref.invalidate(cashMovementsProvider(session.id));
    unawaited(ref.read(syncControllerProvider.notifier).nudge());
  }

  /// The store name only when the store list is already loaded: Buka Kasir
  /// never waits for the network. The name is optional.
  String? _loadedStoreName(int storeId) {
    final stores = ref.read(accessibleStoresProvider).value ?? const [];
    for (final store in stores) {
      if (store.id == storeId) return store.name;
    }
    return null;
  }
}
