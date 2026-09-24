# Riverpod Reference

## Preferred provider styles

Use code generation by default:

```dart
@riverpod
ApiClient apiClient(Ref ref) => ApiClient();

@riverpod
UserRepository userRepository(Ref ref) {
  return UserRepositoryImpl(ref.watch(apiClientProvider));
}
```

Use class-based providers for mutable or asynchronous state:

```dart
@riverpod
class UsersController extends _$UsersController {
  @override
  Future<List<User>> build() {
    return ref.watch(userRepositoryProvider).getUsers();
  }

  Future<void> refresh() async {
    ref.invalidateSelf();
    await future;
  }
}
```

## UI consumption

```dart
final users = ref.watch(usersControllerProvider);

return users.when(
  data: (items) => UsersList(items: items),
  loading: () => const Center(child: CircularProgressIndicator()),
  error: (error, stackTrace) => ErrorView(
    message: readableMessage(error),
    onRetry: () => ref.invalidate(usersControllerProvider),
  ),
);
```

## Rules

- Providers must have one clear ownership scope.
- Avoid one giant application provider.
- Do not put `BuildContext` in providers.
- Do not store widgets, controllers, or navigation objects in domain entities.
- Dispose `TextEditingController`, animation controllers, and focus nodes in widgets.
- Use provider overrides in tests.
- Avoid `StateProvider` for complex state or business actions.
- Avoid rebuilding large widget trees; watch the smallest meaningful state.
- Do not use `keepAlive` unless state retention is required.
