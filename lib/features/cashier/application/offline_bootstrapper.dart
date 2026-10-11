import 'dart:async';

import 'package:calon_mantoe/core/database/database_providers.dart';
import 'package:calon_mantoe/core/database/local_database.dart';
import 'package:calon_mantoe/core/debug/app_logger.dart';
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
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum BootstrapStatus { ready, needsConnection }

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

  /// Returns [BootstrapStatus.ready] once the store is prepared. The first
  /// time it needs the network; when any step fails nothing is written, so a
  /// retry starts clean.
  Future<BootstrapStatus> ensureReady({
    required int storeId,
    required int employeeId,
  }) async {
    if (await isReady(storeId)) {
      unawaited(_refreshMenuQuietly(storeId));
      return BootstrapStatus.ready;
    }
    try {
      await menu.refresh(storeId);
      final session = await remoteSessions.getCurrentSession(storeId: storeId);
      final carts = await remoteCarts.getCarts(storeId: storeId);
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
      return BootstrapStatus.ready;
    } catch (error, stackTrace) {
      AppLogger.error(
        'BOOTSTRAP',
        'Persiapan mode offline gagal storeId=$storeId employeeId=$employeeId',
        '$error\n$stackTrace',
      );
      return BootstrapStatus.needsConnection;
    }
  }

  Future<void> _refreshMenuQuietly(int storeId) async {
    try {
      await menu.refresh(storeId);
    } catch (error) {
      AppLogger.error('BOOTSTRAP', 'Gagal menyegarkan menu', error);
    }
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
final offlineReadinessProvider = FutureProvider<BootstrapStatus>((ref) async {
  final (storeId, employeeId) = ref.watch(
    authControllerProvider.select(
      (auth) =>
          (auth.value?.user?.currentStoreId ?? 1, auth.value?.user?.employeeId),
    ),
  );
  if (employeeId == null) return BootstrapStatus.ready;
  final bootstrapper = ref.watch(offlineBootstrapperProvider);
  final wasReady = await bootstrapper.isReady(storeId);
  final status = await bootstrapper.ensureReady(
    storeId: storeId,
    employeeId: employeeId,
  );
  if (!wasReady && status == BootstrapStatus.ready) {
    ref.invalidate(currentCashierSessionProvider);
    ref.invalidate(cashierSessionsProvider);
    try {
      await ref.read(cartControllerProvider.notifier).load(force: true);
    } catch (error) {
      AppLogger.error('BOOTSTRAP', 'Gagal memuat keranjang', error);
    }
  }
  return status;
});
