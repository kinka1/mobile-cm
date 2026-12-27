import 'dart:async';

import 'package:calon_mantoe/core/debug/app_logger.dart';
import 'package:calon_mantoe/features/auth/application/auth_providers.dart';
import 'package:calon_mantoe/features/auth/domain/entities/auth_user.dart';
import 'package:calon_mantoe/features/cashier/application/menu_providers.dart';
import 'package:calon_mantoe/features/cashier/application/offline_bootstrapper.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// While a cashier is signed in and the app is in front, asks the server
/// every [MenuAutoRefreshController.interval] whether the store's menu
/// changed, so menu edits made in the web admin reach the cashier without a
/// manual refresh. The cashier page keeps it running.
final menuAutoRefreshProvider =
    NotifierProvider<MenuAutoRefreshController, void>(
      MenuAutoRefreshController.new,
    );

class MenuAutoRefreshController extends Notifier<void> {
  static const interval = Duration(seconds: 15);

  Timer? _timer;
  Future<void>? _check;

  @override
  void build() {
    final signedIn = ref.watch(
      authControllerProvider.select(
        (auth) => auth.value?.user?.employeeId != null,
      ),
    );
    ref.onDispose(_stop);
    if (signedIn) _start();
  }

  /// The app is in front again: check at once, then keep checking.
  void onResumed() {
    if (_user == null) return;
    _start();
    unawaited(checkNow());
  }

  /// The app went to the background: stop asking until it is back.
  void onPaused() => _stop();

  /// Runs one check, or joins the one in progress. Never throws.
  Future<void> checkNow() {
    return _check ??= _run().whenComplete(() => _check = null);
  }

  Future<void> _run() async {
    try {
      final user = _user;
      if (user == null) return;
      final storeId = user.currentStoreId ?? 1;
      // A store that is not prepared yet gets its menu from the offline setup.
      if (!await ref.read(offlineBootstrapperProvider).isReady(storeId)) {
        return;
      }
      if (!ref.mounted || _user == null) return;
      await ref
          .read(menuRefreshControllerProvider.notifier)
          .refreshIfChangedQuietly();
    } catch (error, stackTrace) {
      AppLogger.error(
        'MENU',
        'Gagal menjalankan cek menu berkala',
        '$error\n$stackTrace',
      );
    }
  }

  /// The signed-in employee; null when nobody is.
  AuthUser? get _user {
    final user = ref.read(authControllerProvider).value?.user;
    return user?.employeeId == null ? null : user;
  }

  void _start() {
    _stop();
    _timer = Timer.periodic(interval, (_) => unawaited(checkNow()));
  }

  void _stop() {
    _timer?.cancel();
    _timer = null;
  }
}
