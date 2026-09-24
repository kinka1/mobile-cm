# Quality Gates

A generated project is complete only when all applicable checks pass.

## Required checks

```bash
dart format --output=none --set-exit-if-changed .
dart run custom_lint
flutter analyze
flutter test
```

Run code generation first when annotations are present:

```bash
dart run build_runner build --delete-conflicting-outputs
```

## Manual review

- Domain does not import Flutter or infrastructure packages.
- Widgets do not call data sources directly.
- No generated file was manually edited.
- No unused package remains in `pubspec.yaml`.
- No empty architectural directory exists.
- Public APIs have clear names.
- Errors are not silently swallowed.
- Tests do not depend on live APIs.
- Secrets and base URLs are not hard-coded.
- The project has clear run instructions.
