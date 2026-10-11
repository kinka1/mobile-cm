import 'package:calon_mantoe/core/debug/app_logger.dart';
import 'package:calon_mantoe/core/network/api_client.dart';
import 'package:calon_mantoe/core/network/api_exception.dart';
import 'package:calon_mantoe/core/network/api_response.dart';
import 'package:calon_mantoe/core/storage/token_storage.dart';
import 'package:calon_mantoe/features/auth/data/auth_user_cache.dart';
import 'package:calon_mantoe/features/auth/data/models/auth_store_model.dart';
import 'package:calon_mantoe/features/auth/data/models/auth_user_model.dart';
import 'package:calon_mantoe/features/auth/data/models/login_result_model.dart';
import 'package:calon_mantoe/features/auth/domain/entities/auth_store.dart';
import 'package:calon_mantoe/features/auth/domain/entities/auth_user.dart';
import 'package:calon_mantoe/features/auth/domain/entities/login_result.dart';
import 'package:calon_mantoe/features/auth/domain/repositories/auth_repository.dart';

class ApiAuthRepository implements AuthRepository {
  const ApiAuthRepository(this._apiClient, this._tokenStorage, this._cache);

  final ApiClient _apiClient;
  final TokenStorage _tokenStorage;
  final AuthUserCache _cache;

  @override
  Future<LoginResult> login({
    required String username,
    required String password,
  }) async {
    final responseJson = await _apiClient.postJson(
      '/auth/login',
      body: {'username': username, 'password': password},
    );
    final response = ApiResponse.fromJson(
      responseJson,
      LoginResultModel.fromJson,
    );
    final result = response.data?.toEntity();
    if (result == null) {
      throw const ApiException('Login gagal.');
    }
    await _tokenStorage.saveToken(result.token);
    await _remember(result.user);
    return result;
  }

  @override
  Future<AuthUser> getMe() async {
    final responseJson = await _apiClient.getJson('/me');
    final response = ApiResponse.fromJson(
      responseJson,
      (data) => AuthUserModel.fromJson(data as Map<String, dynamic>),
    );
    final user = response.data?.toEntity();
    if (user == null) {
      throw const ApiException('User tidak ditemukan.');
    }
    await _remember(user);
    return user;
  }

  @override
  Future<AuthUser?> cachedUser() => _cache.read();

  @override
  Future<List<AuthStore>> getStores() async {
    final responseJson = await _apiClient.getJson('/me/stores');
    final response = ApiResponse.fromJson(
      responseJson,
      (data) => (data as List)
          .whereType<Map<String, dynamic>>()
          .map(AuthStoreModel.fromJson)
          .toList(growable: false),
    );
    return response.data?.map((model) => model.toEntity()).toList() ?? [];
  }

  @override
  Future<AuthUser> updateCurrentStore({required int storeId}) async {
    final responseJson = await _apiClient.postJson(
      '/me/current-store',
      body: {'store_id': storeId},
    );
    final response = ApiResponse.fromJson(
      responseJson,
      (data) => AuthUserModel.fromJson(data as Map<String, dynamic>),
    );
    final user = response.data?.toEntity();
    if (user == null) {
      throw const ApiException('Gagal mengganti store.');
    }
    // The response has no username; keep the one we already know.
    final known = await _cache.read();
    final merged = known == null
        ? user
        : user.copyWith(username: known.username);
    await _remember(merged);
    return merged;
  }

  /// A local cache failure must not fail a call that succeeded online.
  Future<void> _remember(AuthUser user) async {
    try {
      await _cache.save(user);
    } catch (error) {
      AppLogger.error('AUTH', 'could not cache the signed-in user', error);
    }
  }

  @override
  Future<void> logout() async {
    try {
      await _apiClient.postJson('/auth/logout');
    } finally {
      await _tokenStorage.clearToken();
      await _cache.clear();
    }
  }
}
