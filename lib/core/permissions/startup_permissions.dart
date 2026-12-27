import 'package:calon_mantoe/core/database/database_providers.dart';
import 'package:calon_mantoe/core/database/local_database.dart';
import 'package:calon_mantoe/core/debug/app_logger.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Asks Android, once, the first time the app opens, for what the cashier
/// will need: the camera (attendance selfie), location (attendance) and
/// Bluetooth (receipt printer). A permission refused here is asked again by
/// the feature that needs it.
class StartupPermissions {
  StartupPermissions({required this.kv, required this.request});

  final KeyValueStore kv;

  /// Shows the system permission dialogs and completes once they are
  /// answered.
  final Future<void> Function() request;

  static const _askedKey = 'startup_permissions_asked';

  /// Asks unless an earlier launch already did. A request that fails (for
  /// example without an Android activity) is not remembered, so the next
  /// launch asks again. Never throws.
  Future<void> requestOnFirstLaunch() async {
    try {
      if (await kv.read(_askedKey) != null) return;
      await request();
      await kv.write(_askedKey, DateTime.now().toUtc().toIso8601String());
    } catch (error, stackTrace) {
      AppLogger.error(
        'PERMISSION',
        'Gagal meminta izin awal aplikasi',
        '$error\n$stackTrace',
      );
    }
  }
}

const _channel = MethodChannel('calon_mantoe/app_permissions');

/// Requests camera, location and, on Android 12 and newer, Bluetooth in one
/// go (see `MainActivity.requestStartupPermissions`).
Future<void> requestStartupPermissions() async {
  final granted = await _channel.invokeMapMethod<String, bool>(
    'requestStartup',
  );
  AppLogger.info('PERMISSION', 'izin awal: $granted');
}

final startupPermissionsProvider = Provider<StartupPermissions>((ref) {
  return StartupPermissions(
    kv: ref.watch(localDatabaseProvider).kv,
    request: requestStartupPermissions,
  );
});
