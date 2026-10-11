---
name: flutter-cashier-ui-from-examples
description: Use when building or changing Flutter cashier/POS UI from ui example screenshots, including transaksi, riwayat transaksi, rekap kas, detail kas, daftar produk terjual, buka atau tutup kasir, sidebar, modal kas, and tablet POS layouts.
---

# Flutter Cashier UI From Examples

Use this skill for Flutter UI work that references `ui example/` or cashier/POS screens in this project.

## Trigger Phrases

Use this skill when the user says any of these or similar phrases:

- `buat tampilan seperti @ui example`
- `samakan UI dengan ui example`
- `cashier UI`
- `POS`
- `tampilan kasir`
- `transaksi`
- `riwayat transaksi`
- `rekap kas`
- `detail kas`
- `produk terjual`
- `uang masuk`
- `uang keluar`
- `sidebar`
- `modal kas`

## Reference Screens

The canonical screenshots live in `ui example/`:

- `transaksi.jpeg`: POS transaction screen with product list and cart summary.
- `riwayat transaksi.jpeg`: transaction history list with tabs and grouped dates.
- `rekap kas.jpeg`: cash recap list, active cashier card, cash in/out actions, and previous cashier sessions.
- `detail kas1.jpeg`, `detail kas2.jpeg`, `detail kas3.jpeg`: one scrollable `Detail Kas` page, not three separate routes.
- `daftar produk terjual.jpeg`: sold products list opened from detail cash page.
- `buka atau tutup kasir.jpeg`: cash in/out modal style reference.

Always inspect the relevant image before changing UI if the user references a specific screen.

## Project Architecture Rules

Follow the current feature-first structure:

```text
lib/
  app/
    app.dart
    theme/
  features/
    cashier/
      data/
      domain/
        entities/
      presentation/
        pages/
```

Keep UI changes in the cashier feature unless the change is app-wide theme or bootstrap code.

Do not add dependencies for static UI work. Add packages only when the requested behavior cannot be implemented cleanly with Flutter SDK APIs.

## UI Behavior Rules

- Preserve the tablet-first POS layout from the screenshots.
- Keep mobile layouts scrollable and overflow-safe.
- `Detail Kas` is a single scrollable page composed from `detail kas1.jpeg`, `detail kas2.jpeg`, and `detail kas3.jpeg`.
- `Detail Kas` should open from a cashier history row such as `sepayu`, not from the active cashier summary card.
- `Daftar Produk Terjual` opens from the `Lihat Daftar Produk Terjual` button inside `Detail Kas`.
- `Uang Masuk` and `Uang Keluar` use matching modal layouts with amount and note inputs.
- Sidebar/drawer navigation must work on desktop/tablet and mobile.
- Keep selected states consistent for nested cash screens: `Rekap Kas`, `Detail Kas`, and `Produk Terjual` belong to the cash section.

## Implementation Workflow

Before editing:

1. Load `flutter-clean-riverpod-generator` as the general Flutter architecture skill when changing application code.
2. Read the relevant source files under `lib/`.
3. Read the design rules in `AGENTS.md` §9 and, when you can, the Calon Mantoe POS design system it links (its `README.md`, then the component's `README.md`).
4. Read the relevant screenshot from `ui example/` when requested. Screenshots decide layout and flow; colours, fonts and sizes come from `lib/app/theme/` and the design system.

When editing:

- Make the smallest correct change.
- Prefer existing widgets, colors, spacing patterns, and feature structure.
- Take every colour from `AppColors` and sizes, radii and text styles from the design system scale; never hard-code `Color(0x…)`, `Colors.*` (except `white`, `transparent`, `black` for shadows) or `fontFamily`. A missing value goes into `lib/app/theme/` and the design system first.
- Avoid speculative abstractions.
- Keep local dummy data in the cashier feature data layer.
- Put reusable UI primitives near the cashier presentation layer unless shared by multiple features.

After editing, run:

```bash
dart format .
flutter analyze
flutter test
```

Run `flutter build apk --debug` when routing, Android config, or app startup is affected.

## Response Checklist

In the final response, include:

- Files changed.
- UI behavior changed.
- Validation commands and status.
- Any required restart or hot reload note.
