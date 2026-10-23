import 'dart:async';

import 'package:calon_mantoe/core/database/database_providers.dart';
import 'package:calon_mantoe/core/database/local_database.dart';
import 'package:calon_mantoe/core/debug/app_logger.dart';
import 'package:calon_mantoe/core/network/api_exception.dart';
import 'package:calon_mantoe/core/network/network_providers.dart';
import 'package:calon_mantoe/features/auth/application/auth_providers.dart';
import 'package:calon_mantoe/features/cashier/application/cart_providers.dart';
import 'package:calon_mantoe/features/cashier/application/cashier_session_providers.dart';
import 'package:calon_mantoe/features/cashier/application/menu_cache_refresher.dart';
import 'package:calon_mantoe/features/cashier/application/menu_providers.dart';
import 'package:calon_mantoe/features/cashier/data/local/local_cart_repository.dart';
import 'package:calon_mantoe/features/cashier/data/local/local_cashier_session_repository.dart';
import 'package:calon_mantoe/features/cashier/data/repositories/api_cart_repository.dart';
import 'package:calon_mantoe/features/cashier/data/repositories/api_cashier_session_repository.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_cart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What preparing a store for offline use gave.
class BootstrapResult {
  const BootstrapResult.ready({this.cartsFailure}) : failure = null;

  const BootstrapResult.failed(String this.failure) : cartsFailure = null;

  /// Why the store could not be prepared; null once it is ready.
  final String? failure;

  /// Why the server's saved carts were left out when the store was
  /// prepared; null when nothing was left out.
  final String? cartsFailure;

  bool get isReady => failure == null;
}

/// Prepares a store for offline use: one online pass fills the menu cache,
/// imports the cashier session and the table carts the server already has.
class OfflineBootstrapper {
  OfflineBootstrapper({
    required this.db,
    required this.menu,
    required this.remoteSessions,
    required this.remoteCarts,
    required this.now,
  });

  final LocalDatabase db;
  final MenuCacheRefresher menu;
  final ApiCashierSessionRepository remoteSessions;
  final ApiCartRepository remoteCarts;
  final DateTime Function() now;

  String _key(int storeId) => 'bootstrap:$storeId';

  Future<bool> isReady(int storeId) async {
    return await db.kv.read(_key(storeId)) != null;
  }

  /// Returns a ready result once the store is prepared. The first time it
  /// needs the network; when any step fails nothing is written, so a retry
  /// starts clean, and the result says why it failed. A store that is
  /// already prepared is left as it is.
  Future<BootstrapResult> ensureReady({
    required int storeId,
    required int employeeId,
  }) async {
    if (await isReady(storeId)) return const BootstrapResult.ready();
    try {
      await menu.refresh(storeId);
      final session = await remoteSessions.getCurrentSession(storeId: storeId);
      final (carts, cartsFailure) = await _serverCarts(storeId);
      final localSessions = LocalCashierSessionRepository(db, now);
      final localCarts = LocalCartRepository(db, now);
      await db.transaction((txn) async {
        if (session != null && session.isOpen) {
          await localSessions.importOpenSession(txn, session);
        }
        for (final cart in carts) {
          await localCarts.importCart(txn, cart);
        }
        await txn.insert('kv', {
          'key': _key(storeId),
          'value': now().toUtc().toIso8601String(),
        });
      });
      return BootstrapResult.ready(cartsFailure: cartsFailure);
    } catch (error, stackTrace) {
      AppLogger.error(
        'BOOTSTRAP',
        'Persiapan mode offline gagal storeId=$storeId employeeId=$employeeId',
        '$error\n$stackTrace',
      );
      return BootstrapResult.failed(_failureMessage(error));
    }
  }

  /// Answers that may pass on their own: a timeout, a rate limit, or a
  /// gateway or server that is briefly unavailable.
  static const _passingStatuses = {408, 429, 502, 503, 504};

  /// The server's saved carts, and why they were left out. When the server
  /// answers with a lasting error the store is prepared without them, so one
  /// broken cart cannot keep the store unusable. With no answer, or one that
  /// may pass, the setup fails and the next try still imports them.
  Future<(List<PosCart>, String?)> _serverCarts(int storeId) async {
    try {
      return (await remoteCarts.getCarts(storeId: storeId), null);
    } on ApiException catch (error) {
      final status = error.statusCode;
      if (status == null || _passingStatuses.contains(status)) rethrow;
      AppLogger.error('BOOTSTRAP', 'Keranjang server dilewati', error);
      return (
        const <PosCart>[],
        'Keranjang tersimpan di server tidak dapat dimuat (kode $status).',
      );
    }
  }

  /// What the cashier is told when the setup failed.
  String _failureMessage(Object error) {
    if (error is! ApiException) {
      return 'Persiapan mode offline gagal. Coba lagi.';
    }
    final status = error.statusCode;
    if (status == null) return error.message;
    if (status >= 500) {
      return 'Server sedang bermasalah (kode $status). Coba lagi nanti.';
    }
    return '${error.message} (kode $status)';
  }
}

final apiCashierSessionRepositoryProvider =
    Provider<ApiCashierSessionRepository>((ref) {
      return ApiCashierSessionRepository(ref.watch(apiClientProvider));
    });

final apiCartRepositoryProvider = Provider<ApiCartRepository>((ref) {
  return ApiCartRepository(ref.watch(apiClientProvider));
});

final offlineBootstrapperProvider = Provider<OfflineBootstrapper>((ref) {
  return OfflineBootstrapper(
    db: ref.watch(localDatabaseProvider),
    menu: ref.watch(menuCacheRefresherProvider),
    remoteSessions: ref.watch(apiCashierSessionRepositoryProvider),
    remoteCarts: ref.watch(apiCartRepositoryProvider),
    now: ref.watch(clockProvider),
  );
});

/// Whether the current store is ready for offline use. Rebuilds when the
/// cashier switches store; "Coba Lagi" invalidates it.
final offlineReadinessProvider = FutureProvider<BootstrapResult>((ref) async {
  final (storeId, employeeId) = ref.watch(
    authControllerProvider.select(
      (auth) =>
          (auth.value?.user?.currentStoreId ?? 1, auth.value?.user?.employeeId),
    ),
  );
  if (employeeId == null) return const BootstrapResult.ready();
  final bootstrapper = ref.watch(offlineBootstrapperProvider);
  final wasReady = await bootstrapper.isReady(storeId);
  final result = await bootstrapper.ensureReady(
    storeId: storeId,
    employeeId: employeeId,
  );
  if (wasReady) {
    // The cached menu shows at once; the menu views reload when the fresh
    // download is in.
    unawaited(
      ref.read(menuRefreshControllerProvider.notifier).refreshQuietly(),
    );
  }
  if (!wasReady && result.isReady) {
    ref.invalidate(currentCashierSessionProvider);
    ref.invalidate(cashierSessionsProvider);
    try {
      await ref.read(cartControllerProvider.notifier).load(force: true);
    } catch (error) {
      AppLogger.error('BOOTSTRAP', 'Gagal memuat keranjang', error);
    }
  }
  return result;
});
