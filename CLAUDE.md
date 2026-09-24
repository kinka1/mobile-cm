# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

`calon_mantoe` is a Flutter cashier/POS client for the internal "Calon Mantu" backend (Laravel REST API). Cash-only payments; no QRIS, no table-order QR, no payment webhooks. All user-facing strings are Indonesian — keep new UI text and error messages in Indonesian.

## Commands

```bash
flutter pub get
flutter run                      # needs a reachable API_BASE_URL (see .env)
dart format .
flutter analyze
flutter test
flutter test --plain-name 'cart checkout sends idempotency key'   # single test
flutter build apk --debug        # run when startup, routing, Android, or deps change
```

`dart format . && flutter analyze && flutter test` is the required gate after any Dart change (from `AGENTS.md`).

There is **no** `build_runner` / `riverpod_generator` / `freezed` in this project. Every provider, model, and `copyWith` is hand-written — do not add `part '*.g.dart'` or annotations, and never run build_runner.

## Configuration

`API_BASE_URL` comes from `.env`, which is loaded in `main.dart` via `flutter_dotenv` and is **listed as a Flutter asset in `pubspec.yaml`** — changing it requires a full restart, not hot reload. `ApiClient.defaultBaseUrl` falls back to a `--dart-define=API_BASE_URL=...` value and finally to `http://127.0.0.1:8000/api`.

The asset directory is spelled `asstes/` (typo is intentional and matches `pubspec.yaml`).

## Architecture

Feature-first Clean Architecture with Riverpod. Dependency direction:

```
presentation -> application -> domain <- data
```

Each feature under `lib/features/<feature>/` has `domain/` (entities + repository interfaces, Dart SDK only), `data/` (models + `Api*Repository` implementations), `application/` (Riverpod providers and Notifier/AsyncNotifier controllers), `presentation/` (pages/widgets). Features: `auth`, `cashier` (the bulk), `products`, `stock`, `attendance`. Never put business logic in widgets; widgets call controllers via `ref`.

### Networking (`lib/core/network/`)

- `ApiClient` wraps Dio with `getJson`/`postJson`/`patchJson`/`putJson`/`deleteJson`/`postMultipart`. It attaches `Authorization: Bearer` from `TokenStorage` (flutter_secure_storage) via an interceptor, logs request/response through `AppLogger` with password/token keys redacted, and converts every `DioException` into an `ApiException` carrying an Indonesian message derived from the backend `errors`/`message` fields or the status code.
- Backend envelope is `{status, message, data}` — parse with `ApiResponse.fromJson`, and lists with `PaginatedResponse.fromJson`.
- Repositories in `data/` are the only place that touches `ApiClient`; they must not leak `DioException` upward. Presentation catches `ApiException` and shows `error.message`.

### Auth and store scoping

`AuthController` (`AsyncNotifier<AuthState>`) validates a stored token against `/me` on startup; `_AuthGate` in `lib/app/app.dart` shows `LoginPage` or `CashierDemoPage` based on it. Most POS data is scoped by `auth.user.currentStoreId` — providers read it via `ref.watch(authControllerProvider).when(...)` with a fallback of `1`. `switchStore` calls `/me/current-store` and rebuilds dependent providers.

### Navigation

There is no router package. `CashierDemoPage` is a single `ConsumerStatefulWidget` holding a `CashierScreen` enum in `setState`, with a `_SideMenu` on width >= 900 and a `_DemoDrawer` below. All cashier screens are `part` files of `cashier_demo_page.dart` under `presentation/pages/cashier_demo/` — new cashier screens must be added as a `part`, a new enum value, and a `switch` arm, and they use library-private (`_`-prefixed) widgets freely.

### Cart / checkout flow (`cashier/application/cart_providers.dart`)

`CartController` keeps the cart locally and syncs on demand:
- `save()` creates a named cart if needed, then `PUT /pos/carts/{id}/items` (`syncItems`) to make the backend match the UI exactly.
- `checkout()` syncs first when `_hasLocalChanges`, then posts to `/pos/carts/{id}/checkout` with a generated idempotency key retried up to 3 times; the key is reused across retries and cleared only on success or a 422.
- Mutations go through `_ensureMutable()` — do not mutate cart state while a checkout is in flight.

See `POS_FLUTTER_API_REFERENCE.md` for the full endpoint contract and `POS_CART_SYNC_ITEMS_API.md` / `POS_CART_BULK_ITEMS_API.md` for the two cart-item write modes (sync = replace, bulk = add).

### Receipt printing

`BluetoothReceiptPrinter` (`cashier/data/repositories/`) drives ESC/POS thermal printers over Bluetooth Classic SPP, with chunked writes and retries. It falls back to two Android `MethodChannel`s implemented in `android/app/src/main/kotlin/com/example/calon_mantoe/MainActivity.kt`: `calon_mantoe/bluetooth_permissions` and `calon_mantoe/native_bluetooth_printer`. Receipt byte construction lives in the `part` file `bluetooth_receipt_printer/receipt_bytes.dart`.

## Tests

Everything lives in `test/widget_test.dart` (~2000 lines): unit tests for model/request mapping plus widget tests that pump `CalonMantoeApp` inside a `ProviderScope` with `overrides` pointing at hand-written `_Fake*Repository` / `_Fake*Controller` classes defined at the bottom of the file. Add new fakes there and extend the existing overrides list rather than introducing a mocking package. Tests never hit the network.

## Skills (from AGENTS.md)

- Before any Flutter application code change, follow `.agents/skills/flutter-clean-riverpod-generator/SKILL.md`.
- Before any cashier/POS UI, layout, navigation, modal, or sidebar change, follow `.agents/skills/flutter-cashier-ui-from-examples/SKILL.md`.
- If the user writes `gunakan skill <name>`, load that skill first.

## UI references

Screenshots in `ui example/` are the source of truth for cashier UI: `transaksi`, `riwayat transaksi`, `rekap kas`, `detail kas1..3`, `daftar produk terjual`, `buka atau tutup kasir`. Read the relevant image before changing a screen it covers. `detail kas1/2/3` are one scrollable `Detail Kas` page, not three routes; `Detail Kas` opens from a cashier-history row (not the active-session card), and `Daftar Produk Terjual` opens from the button inside it. Keep `Rekap Kas`, `Detail Kas`, and `Produk Terjual` sharing the same selected sidebar section.
