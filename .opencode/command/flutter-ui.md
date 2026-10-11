---
description: Force the Flutter cashier UI skill for changes based on ui example screenshots.
---

Use the skill `flutter-cashier-ui-from-examples` first.
Use the skill `flutter-clean-riverpod-generator` as the supporting Flutter architecture skill before editing application code.

Task from user:

$ARGUMENTS

Rules:

- Inspect the relevant files and screenshots before editing.
- Keep changes feature-first under `lib/features/cashier/` unless app-wide theme or bootstrap changes are required.
- Preserve behavior from `ui example/` screenshots, with colours, fonts and sizes from `lib/app/theme/` and the design system (AGENTS.md §9).
- Run `dart format .`, `flutter analyze`, and `flutter test` after edits.
