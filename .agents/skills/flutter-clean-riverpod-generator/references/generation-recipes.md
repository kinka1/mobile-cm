# Generation Recipes

## New application

1. Run `flutter create`.
2. Add Riverpod baseline dependencies.
3. Configure analysis.
4. Create `app/app.dart` and `app/bootstrap.dart`.
5. Replace counter sample with one real vertical feature.
6. Add tests.
7. Generate code and run quality gates.

## New remote feature

Generate only needed files:

```text
domain/entities/<entity>.dart
domain/repositories/<feature>_repository.dart
data/data_sources/<feature>_remote_data_source.dart
data/models/<entity>_dto.dart
data/repositories/<feature>_repository_impl.dart
application/providers/<feature>_providers.dart
application/providers/<feature>_controller.dart
presentation/pages/<feature>_page.dart
```

Add a use case only for meaningful business logic.

## New local feature

Start with application + presentation. Add domain abstractions only when business logic or replaceable persistence requires them.

## Naming

- File names: `snake_case.dart`.
- Classes: `UpperCamelCase`.
- Providers: `<intent>Provider`.
- Controllers: `<Feature>Controller`.
- Repository contracts: `<Feature>Repository`.
- Implementations: `<Feature>RepositoryImpl`.
- DTOs: `<Entity>Dto`.
