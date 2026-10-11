import 'package:calon_mantoe/features/auth/domain/entities/auth_store.dart';
import 'package:calon_mantoe/features/auth/domain/entities/auth_user.dart';
import 'package:calon_mantoe/features/auth/domain/entities/login_result.dart';

abstract class AuthRepository {
  Future<LoginResult> login({
    required String username,
    required String password,
  });

  Future<AuthUser> getMe();

  /// The user saved by the last successful login, `/me` or store switch, or
  /// null when there is none. Lets the app open without a connection.
  Future<AuthUser?> cachedUser();

  Future<List<AuthStore>> getStores();

  Future<AuthUser> updateCurrentStore({required int storeId});

  Future<void> logout();
}
