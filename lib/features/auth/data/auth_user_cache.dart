import 'dart:convert';

import 'package:calon_mantoe/core/database/local_database.dart';
import 'package:calon_mantoe/features/auth/data/models/auth_user_model.dart';
import 'package:calon_mantoe/features/auth/domain/entities/auth_user.dart';

/// Remembers the last signed-in user so the app can open without a connection.
class AuthUserCache {
  AuthUserCache(this._kv);

  static const _key = 'auth_user';

  final KeyValueStore _kv;

  Future<void> save(AuthUser user) {
    return _kv.write(_key, jsonEncode(AuthUserModel.fromEntity(user).toJson()));
  }

  /// The saved user, or null when none is saved or the entry is unreadable.
  Future<AuthUser?> read() async {
    final raw = await _kv.read(_key);
    if (raw == null) return null;
    try {
      final json = jsonDecode(raw);
      if (json is! Map<String, dynamic>) return null;
      return AuthUserModel.fromJson(json).toEntity();
    } on FormatException {
      return null;
    }
  }

  Future<void> clear() => _kv.delete(_key);
}
