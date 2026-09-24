# Architecture Reference

## Default structure

```text
lib/
├── app/
│   ├── app.dart
│   ├── bootstrap.dart
│   ├── router/
│   └── theme/
├── core/
│   ├── error/
│   └── network/
├── features/
│   └── feature_name/
│       ├── domain/
│       │   ├── entities/
│       │   ├── repositories/
│       │   └── use_cases/
│       ├── data/
│       │   ├── data_sources/
│       │   ├── models/
│       │   └── repositories/
│       ├── application/
│       │   └── providers/
│       └── presentation/
│           ├── pages/
│           └── widgets/
└── main.dart
```

## Layer responsibilities

### Domain

Contains business language and rules:

- Entities and value objects.
- Repository contracts.
- Business use cases when they add value.

The domain layer must not import Flutter, Riverpod, Dio, JSON annotations, database packages, or platform APIs.

### Data

Contains infrastructure details:

- API and local data sources.
- DTO/model serialization.
- Repository implementations.
- Mapping infrastructure data into domain objects.
- Conversion of low-level exceptions into application/domain failures.

### Application

Coordinates feature state and dependencies:

- Riverpod Notifier/AsyncNotifier providers.
- Repository implementation bindings.
- Application orchestration.

Application code may depend on domain abstractions. Avoid UI classes here.

### Presentation

Contains Flutter UI:

- Pages.
- Feature widgets.
- Input handling.
- Rendering `AsyncValue` and domain data.

Widgets must not perform direct HTTP, file, database, or secure-storage work.

### App

Contains the composition root:

- Root `ProviderScope`.
- `MaterialApp` or `MaterialApp.router`.
- Global theme.
- Router.
- Startup/bootstrap behavior.

## Pragmatic exceptions

Clean Architecture is a dependency rule, not a required directory count.

A small local-only feature may use:

```text
feature/
  application/
  presentation/
```

A remote read-only feature commonly needs:

```text
feature/
  domain/
  data/
  application/
  presentation/
```

Never create an empty layer to satisfy a diagram.
