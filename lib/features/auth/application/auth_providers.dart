import 'package:calon_mantoe/core/database/database_providers.dart';
import 'package:calon_mantoe/core/debug/app_logger.dart';
import 'package:calon_mantoe/core/network/api_exception.dart';
import 'package:calon_mantoe/core/network/network_providers.dart';
import 'package:calon_mantoe/core/storage/storage_providers.dart';
import 'package:calon_mantoe/features/auth/data/auth_user_cache.dart';
import 'package:calon_mantoe/features/auth/data/repositories/api_auth_repository.dart';
import 'package:calon_mantoe/features/auth/domain/entities/auth_state.dart';
import 'package:calon_mantoe/features/auth/domain/entities/auth_store.dart';
import 'package:calon_mantoe/features/auth/domain/entities/auth_user.dart';
import 'package:calon_mantoe/features/auth/domain/repositories/auth_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return ApiAuthRepository(
    ref.watch(apiClientProvider),
    ref.watch(tokenStorageProvider),
    AuthUserCache(ref.watch(localDatabaseProvider).kv),
  );
});

final authControllerProvider = AsyncNotifierProvider<AuthController, AuthState>(
  AuthController.new,
);

final accessibleStoresProvider = FutureProvider<List<AuthStore>>((ref) {
  return ref.watch(authRepositoryProvider).getStores();
});

class AuthController extends AsyncNotifier<AuthState> {
  @override
  Future<AuthState> build() async {
    final tokenStorage = ref.watch(tokenStorageProvider);
    final unauthorized = ref
        .watch(apiClientProvider)
        .unauthorized
        .listen((_) => _expireSession());
    ref.onDispose(unauthorized.cancel);

    final token = await tokenStorage.readToken();
    if (token == null || token.isEmpty) {
      AppLogger.info('AUTH', 'no token found, showing login');
      return const AuthState.unauthenticated();
    }

    try {
      AppLogger.info('AUTH', 'token found, validating with /me');
      final user = await ref.watch(authRepositoryProvider).getMe();
      AppLogger.info(
        'AUTH',
        'authenticated userId=${user.id} username=${user.username} employeeId=${user.employeeId} storeId=${user.currentStoreId}',
      );
      return AuthState.authenticated(user: user, token: token);
    } catch (error) {
      if (_refusedByServer(error)) {
        AppLogger.error('AUTH', 'token rejected, clearing token', error);
        await tokenStorage.clearToken();
        return const AuthState.unauthenticated();
      }
      // The token may still be good; keep it and open with the last user.
      AppLogger.error('AUTH', 'could not validate token, trying cache', error);
      final cached = await ref.read(authRepositoryProvider).cachedUser();
      if (cached == null) return const AuthState.unauthenticated();
      return AuthState.authenticated(user: cached, token: token);
    }
  }

  Future<void> login({
    required String username,
    required String password,
  }) async {
    AppLogger.info('AUTH', 'login requested username=$username');
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final result = await ref
          .read(authRepositoryProvider)
          .login(username: username, password: password);
      AppLogger.info(
        'AUTH',
        'login success userId=${result.user.id} employeeId=${result.user.employeeId} storeId=${result.user.currentStoreId}',
      );
      return AuthState.authenticated(user: result.user, token: result.token);
    });
    state.whenOrNull(
      error: (error, _) => AppLogger.error('AUTH', 'login failed', error),
    );
  }

  /// Always signs out locally, even when the server call fails: the
  /// repository has cleared the token and the cached user by then. A server
  /// failure is rethrown for the caller to log.
  Future<void> logout() async {
    AppLogger.info('AUTH', 'logout requested');
    try {
      await ref.read(authRepositoryProvider).logout();
    } finally {
      state = const AsyncData(AuthState.unauthenticated());
    }
  }

  /// The server answered /me with a 4xx (other than a timeout or rate
  /// limit), so the token is no good. No status, 5xx, 408 and 429 say
  /// nothing about the token.
  bool _refusedByServer(Object error) {
    final status = error is ApiException ? error.statusCode : null;
    return status != null &&
        status >= 400 &&
        status < 500 &&
        status != 408 &&
        status != 429;
  }

  Future<void> _expireSession() async {
    if (state.value?.isAuthenticated != true) return;
    AppLogger.info('AUTH', 'token rejected by API, returning to login');
    await ref.read(tokenStorageProvider).clearToken();
    state = const AsyncData(AuthState.unauthenticated());
  }

  Future<void> switchStore({required int storeId}) async {
    final current = state.when(
      data: (auth) => auth,
      error: (_, _) => null,
      loading: () => null,
    );
    if (current == null || !current.isAuthenticated || current.user == null) {
      throw Exception('User belum login.');
    }

    AppLogger.info('AUTH', 'switch store requested storeId=$storeId');
    final AuthUser updatedUser;
    try {
      updatedUser = await ref
          .read(authRepositoryProvider)
          .updateCurrentStore(storeId: storeId);
    } on ApiException catch (error) {
      if (error.statusCode == null) {
        throw const ApiException('Ganti toko butuh koneksi internet.');
      }
      rethrow;
    }
    final user = updatedUser.copyWith(username: current.user!.username);
    state = AsyncData(
      AuthState.authenticated(user: user, token: current.token!),
    );
    AppLogger.info(
      'AUTH',
      'switch store success userId=${user.id} storeId=${user.currentStoreId}',
    );
  }
}
