import 'package:calon_mantoe/core/database/local_database.dart';
import 'package:calon_mantoe/core/network/api_client.dart';
import 'package:calon_mantoe/core/network/api_exception.dart';
import 'package:calon_mantoe/core/network/network_providers.dart';
import 'package:calon_mantoe/core/storage/storage_providers.dart';
import 'package:calon_mantoe/core/storage/token_storage.dart';
import 'package:calon_mantoe/features/auth/application/auth_providers.dart';
import 'package:calon_mantoe/features/auth/data/auth_user_cache.dart';
import 'package:calon_mantoe/features/auth/data/repositories/api_auth_repository.dart';
import 'package:calon_mantoe/features/auth/domain/entities/auth_store.dart';
import 'package:calon_mantoe/features/auth/domain/entities/auth_user.dart';
import 'package:calon_mantoe/features/auth/domain/entities/login_result.dart';
import 'package:calon_mantoe/features/auth/domain/repositories/auth_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_database.dart';

const _cashier = AuthUser(
  id: 1,
  name: 'Kasir Test',
  username: 'operator',
  employeeId: 3,
  currentStoreId: 2,
);

const _userJson = {
  'id': 1,
  'name': 'Kasir Test',
  'username': 'operator',
  'employee_id': 3,
  'current_store_id': 2,
};

class _MemoryTokenStorage implements TokenStorage {
  _MemoryTokenStorage(this.token);

  String? token;

  @override
  Future<String?> readToken() async => token;

  @override
  Future<void> saveToken(String token) async => this.token = token;

  @override
  Future<void> clearToken() async => token = null;
}

class _FakeAuthRepository implements AuthRepository {
  _FakeAuthRepository({this.meError, this.cached, this.storeError});

  final ApiException? meError;
  final AuthUser? cached;
  final ApiException? storeError;

  @override
  Future<AuthUser> getMe() async {
    final error = meError;
    if (error != null) throw error;
    return _cashier;
  }

  @override
  Future<AuthUser?> cachedUser() async => cached;

  @override
  Future<AuthUser> updateCurrentStore({required int storeId}) async {
    final error = storeError;
    if (error != null) throw error;
    return _cashier.copyWith(currentStoreId: storeId);
  }

  @override
  Future<LoginResult> login({
    required String username,
    required String password,
  }) => throw UnimplementedError();

  @override
  Future<List<AuthStore>> getStores() => throw UnimplementedError();

  @override
  Future<void> logout() => throw UnimplementedError();
}

class _ThrowingStore extends KeyValueStore {
  _ThrowingStore(super.local);

  @override
  Future<void> write(String key, String value) {
    throw StateError('disk full');
  }
}

ProviderContainer _container({
  required _MemoryTokenStorage tokens,
  required AuthRepository repository,
}) {
  final container = ProviderContainer(
    overrides: [
      tokenStorageProvider.overrideWithValue(tokens),
      apiClientProvider.overrideWithValue(ApiClient()),
      authRepositoryProvider.overrideWithValue(repository),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

/// A [Dio] that answers each path with the given `data`, or fails the paths
/// in [failing] as if the server were unreachable.
Dio _dioAnswering(
  Map<String, Object?> answers, {
  Set<String> failing = const {},
}) {
  final dio = Dio(BaseOptions(baseUrl: 'http://test.local'));
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        if (failing.contains(options.path)) {
          handler.reject(
            DioException(
              requestOptions: options,
              type: DioExceptionType.connectionError,
            ),
          );
          return;
        }
        handler.resolve(
          Response(
            requestOptions: options,
            statusCode: 200,
            data: {
              'status': 'success',
              'message': 'ok',
              'data': answers[options.path],
            },
          ),
        );
      },
    ),
  );
  return dio;
}

void main() {
  setUpAll(
    () => dotenv.loadFromString(envString: 'API_BASE_URL=http://test.local'),
  );

  test('app starts offline with the cached user', () async {
    final tokens = _MemoryTokenStorage('stored-token');
    final container = _container(
      tokens: tokens,
      repository: _FakeAuthRepository(
        meError: const ApiException('Tidak dapat terhubung ke server POS.'),
        cached: _cashier,
      ),
    );

    final auth = await container.read(authControllerProvider.future);

    expect(auth.isAuthenticated, isTrue);
    expect(auth.user?.username, 'operator');
    expect(auth.token, 'stored-token');
    expect(tokens.token, 'stored-token');
  });

  test(
    'offline start without a cached user shows login but keeps the token',
    () async {
      final tokens = _MemoryTokenStorage('stored-token');
      final container = _container(
        tokens: tokens,
        repository: _FakeAuthRepository(
          meError: const ApiException('Offline.'),
        ),
      );

      final auth = await container.read(authControllerProvider.future);

      expect(auth.isAuthenticated, isFalse);
      expect(tokens.token, 'stored-token');
    },
  );

  test('401 at startup still clears the token', () async {
    final tokens = _MemoryTokenStorage('stored-token');
    final container = _container(
      tokens: tokens,
      repository: _FakeAuthRepository(
        meError: const ApiException('Sesi habis.', statusCode: 401),
        cached: _cashier,
      ),
    );

    final auth = await container.read(authControllerProvider.future);

    expect(auth.isAuthenticated, isFalse);
    expect(tokens.token, isNull);
  });

  test('a refused /me at startup clears the token', () async {
    for (final status in [403, 404, 422]) {
      final tokens = _MemoryTokenStorage('stored-token');
      final container = _container(
        tokens: tokens,
        repository: _FakeAuthRepository(
          meError: ApiException('Akun nonaktif.', statusCode: status),
          cached: _cashier,
        ),
      );

      final auth = await container.read(authControllerProvider.future);

      expect(auth.isAuthenticated, isFalse, reason: '$status');
      expect(tokens.token, isNull, reason: '$status');
    }
  });

  test('a server error at startup opens with the cached user', () async {
    for (final status in [500, 503, 408, 429]) {
      final tokens = _MemoryTokenStorage('stored-token');
      final container = _container(
        tokens: tokens,
        repository: _FakeAuthRepository(
          meError: ApiException('Server sibuk.', statusCode: status),
          cached: _cashier,
        ),
      );

      final auth = await container.read(authControllerProvider.future);

      expect(auth.isAuthenticated, isTrue, reason: '$status');
      expect(tokens.token, 'stored-token', reason: '$status');
    }
  });

  test(
    'switchStore maps a status-less failure to the offline message',
    () async {
      final container = _container(
        tokens: _MemoryTokenStorage('stored-token'),
        repository: _FakeAuthRepository(
          storeError: const ApiException(
            'Tidak dapat terhubung ke server POS.',
          ),
        ),
      );
      await container.read(authControllerProvider.future);

      await expectLater(
        container.read(authControllerProvider.notifier).switchStore(storeId: 5),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            'Ganti toko butuh koneksi internet.',
          ),
        ),
      );
    },
  );

  test('switchStore keeps a failure that carries a status', () async {
    final container = _container(
      tokens: _MemoryTokenStorage('stored-token'),
      repository: _FakeAuthRepository(
        storeError: const ApiException('Tidak punya akses.', statusCode: 403),
      ),
    );
    await container.read(authControllerProvider.future);

    await expectLater(
      container.read(authControllerProvider.notifier).switchStore(storeId: 5),
      throwsA(
        isA<ApiException>().having(
          (e) => e.message,
          'message',
          'Tidak punya akses.',
        ),
      ),
    );
  });

  test('cached user is saved after login and cleared after logout', () async {
    final database = await openTestDatabase();
    final tokens = _MemoryTokenStorage(null);
    final repository = ApiAuthRepository(
      ApiClient(
        dio: _dioAnswering(
          {
            '/auth/login': {'token': 'new-token', 'user': _userJson},
          },
          failing: {'/auth/logout'},
        ),
      ),
      tokens,
      AuthUserCache(database.kv),
    );

    await repository.login(username: 'operator', password: 'rahasia');

    final saved = await repository.cachedUser();
    expect(saved?.username, 'operator');
    expect(saved?.employeeId, 3);
    expect(saved?.currentStoreId, 2);

    await expectLater(repository.logout(), throwsA(isA<ApiException>()));

    expect(await repository.cachedUser(), isNull);
    expect(tokens.token, isNull);
  });

  test('a failed server logout still signs out locally', () async {
    final database = await openTestDatabase();
    final tokens = _MemoryTokenStorage('stored-token');
    final repository = ApiAuthRepository(
      ApiClient(
        dio: _dioAnswering({'/me': _userJson}, failing: {'/auth/logout'}),
      ),
      tokens,
      AuthUserCache(database.kv),
    );
    final container = _container(tokens: tokens, repository: repository);
    expect(
      (await container.read(authControllerProvider.future)).isAuthenticated,
      isTrue,
    );

    await expectLater(
      container.read(authControllerProvider.notifier).logout(),
      throwsA(isA<ApiException>()),
    );

    final auth = container.read(authControllerProvider);
    expect(auth.hasError, isFalse);
    expect(auth.value?.isAuthenticated, isFalse);
    expect(tokens.token, isNull);
    expect(await repository.cachedUser(), isNull);
  });

  test('cache follows getMe and updateCurrentStore', () async {
    final database = await openTestDatabase();
    final cache = AuthUserCache(database.kv);
    final repository = ApiAuthRepository(
      ApiClient(
        dio: _dioAnswering({
          '/me': _userJson,
          // The real API omits the username here.
          '/me/current-store': {
            'id': 1,
            'name': 'Kasir Test',
            'employee_id': 3,
            'current_store_id': 7,
          },
        }),
      ),
      _MemoryTokenStorage('t'),
      cache,
    );

    await repository.getMe();
    expect((await cache.read())?.currentStoreId, 2);

    await repository.updateCurrentStore(storeId: 7);
    expect((await cache.read())?.currentStoreId, 7);
    expect((await cache.read())?.username, 'operator');
  });

  test('a failing cache write does not fail login or getMe', () async {
    final database = await openTestDatabase();
    final tokens = _MemoryTokenStorage(null);
    final repository = ApiAuthRepository(
      ApiClient(
        dio: _dioAnswering({
          '/auth/login': {'token': 'new-token', 'user': _userJson},
          '/me': _userJson,
        }),
      ),
      tokens,
      AuthUserCache(_ThrowingStore(database)),
    );

    final result = await repository.login(username: 'operator', password: 'x');
    final me = await repository.getMe();

    expect(result.user.username, 'operator');
    expect(me.username, 'operator');
    expect(tokens.token, 'new-token');
  });

  test('a corrupt cache entry reads as no user', () async {
    final database = await openTestDatabase();
    await database.kv.write('auth_user', '{not json');

    expect(await AuthUserCache(database.kv).read(), isNull);
  });
}
