# calon_mantoe — Agent Guide

Single source of truth for AI agents on this repo. opencode reads this file directly; Claude Code reads it through `CLAUDE.md`. When a change makes something here wrong, update this file in the same commit.

## 1. Product context

- **What:** Flutter cashier/POS app ("Calon Mantoe Taste") for the Calon Mantu F&B outlets. It is a client of the internal Laravel backend "Calon Mantu" (REST, Sanctum bearer token).
- **Who:** cashiers/operators. Each user is an employee (`employee_id`) and works in one store at a time (`current_store_id`), switching among the stores they can access.
- **Where:** Android, tablet-first (landscape, sidebar at width ≥ 900), still usable on phones (drawer). Receipts print on a 58 mm Bluetooth Classic ESC/POS thermal printer.
- **Language:** every user-facing string and error message is Indonesian.
- **Offline-first:** the cashier works without a network. Sessions, orders and cash movements are saved in a local SQLite database and queued in an outbox that syncs to `POST /pos/sync` in the background.
- **Out of scope:** payment gateways (Midtrans, BNI QRIS), payment webhooks, QR code generation, table-QR/self ordering, kitchen display.

## 2. Glossary

| UI term | Meaning | Code |
|---|---|---|
| Kasir / Operator | Logged-in user, must have `employee_id` | `AuthUser`, `AuthController` |
| Toko / Outlet | Store the cashier works in; all POS data is scoped to it | `currentStoreId`, `_switchStore` in `store_selector.dart` |
| Sesi kasir, Buka/Tutup Kasir | A cashier shift. Opens with *modal awal* (`opening_cash`), closes with counted `closing_cash` | `CashierSession`, `CurrentCashierSessionController` |
| Uang Masuk / Uang Keluar | Cash added to / taken from the drawer during a session (`cash_in` / `cash_out`, with category and note) | `CashMovement` |
| Rekap Kas | Cash recap: active-session card plus session history | `CashSummaryScreen` |
| Detail Kas | Report for one session: sales by method, sold products, cash movements, reconciliation | `CashDetailScreen` |
| Selisih | Difference: actual cash − cash expected by the system | `cashDifference` |
| Daftar Produk Terjual | Products sold in one session, opened from Detail Kas | `SoldProductsScreen` |
| Cart / Keranjang (Simpan) | Named cart (e.g. a table or customer) stored on the device only; several can be open | `PosCart`, `CartController`, `LocalCartRepository` |
| Item manual | Free-text line with a manual price (tab "Manual") | `CartItem.custom` |
| Modifier | Product add-on with a price delta | `PosModifier` |
| Tipe order | `takeaway` or `dine_in_cashier` (with table label) | `PaymentScreen` |
| Bayar | Local checkout of the active cart: the order is saved on the device and queued for sync | `CartController.checkout` |
| Sinkronisasi / antrian (outbox) | Background upload of locally saved sessions, orders, cash movements and session closes to the backend, oldest first | `SyncController`, `SyncEngine`, `OutboxRepository` |
| Nomor struk sementara | Order number `T…` given on the device until the backend returns the real `order_number` | `LocalOrderRepository.placeOrder` |
| Cek & Sinkronkan | Button in the sync panel: pings the server, refreshes the menu and syncs now, ignoring backoff | `SyncController.syncNow`, `SyncPanel` |
| Perlu perhatian | Entries the backend rejected or keeps asking to resend (stuck); the cashier can retry or ignore them | `SyncPanel`, `OutboxState.failed`, `OutboxEntry.isStuck` |
| Cetak Struk / Cetak Pesanan | Customer receipt / kitchen ticket | `PrinterController` |
| Format logo struk / Cek Logo | How the payment receipt logo is sent to the printer (raster, 24-dot image, 8-dot image, or none), saved per printer from a numbered logo test slip | `ReceiptLogoFormat`, `PrinterController.printLogoTest` |
| Riwayat | Order history | `HistoryScreen` |
| Absen Masuk / Pulang | Attendance clock-in (GPS + selfie) / clock-out (GPS) | `AttendanceController` |
| Produk menu | Menu products (`product_type=menu`): CRUD, soft delete, restore | `products` feature |

## 3. Business rules

These must keep holding after any change. Most are enforced by the backend too; the app must not contradict them.

1. The user must be logged in and have an `employee_id`. All POS data is scoped to `auth.user.currentStoreId` (providers fall back to `1` when it is unknown).
2. Switching store resets the local cart and menu filter and refreshes every store-scoped provider.
3. Checkout needs an open cashier session for the store. One employee can have only one `open` session per store. The active session is always the signed-in employee's own; on a shared tablet another employee's open session is never used. Without a session, **Bayar** sends the cashier to Rekap Kas. Logout is blocked while a session is open.
   - Closing the cashier first tries to sync for 10 s, then warns with "{n} data belum terkirim. Data akan dikirim otomatis saat jaringan tersedia." and closes locally. When nothing is unsent but entries need attention, it says "Kasir berhasil ditutup. {n} data perlu perhatian di menu Sinkronisasi.".
   - Logout and store switch are refused while data is queued or needs attention (pending, rejected or stuck; `pendingSyncBlocker`), with "Masih ada {n} data belum terkirim. Sinkronkan dulu.".
   - Exception: when the server refused the last sync request as a whole for this account (a 4xx other than 401, 408 and 429, e.g. an account without an employee), leaving is allowed. After logout the cashier is told the data stays on the tablet (`refusedSyncNotice`).
   - Data other stores still have to send does not block leaving; every sync round sends it too.
   - Store switch needs the network (it calls the backend), with "Ganti toko butuh koneksi internet.".
   - Ignoring a rejected `session_open` also ignores that session's queued data. The session then takes no new orders or cash movements ("Sesi kasir ini tidak disinkronkan. Tutup kasir lalu buka kasir baru."), and closing it stays local: no `session_close` is queued.
4. **Payment methods:** `cash`, `transfer` and `qris`. Transfer and QRIS are only *recorded*: the cashier confirms the payment outside the app. There is no gateway, no webhook and no QR generation. `amount_paid` is sent only for cash, must be ≥ the total, and change = paid − total.
5. **Checkout flow** (`CartController.checkout`):
   - Validate, then save the order, its items and an outbox entry locally in one transaction (`LocalOrderRepository.placeOrder`).
   - The order takes a temporary number `T{storeId}-{yyMMdd WIB}-{4-digit sequence}`, counted per store per WIB day, and checkout returns at once. Temporary numbers imported from the server move that day's counter past them, so a reinstalled tablet never reuses one.
   - Sync to `POST /pos/sync` happens in the background. The idempotency key is the order's `local_id`.
   - Never mutate the cart while a save or checkout is in flight.
6. A checked-out order is `paid` and `preparing`, and the backend deducts stock. A `completed` order cannot change status.
7. **Money and time:**
   - Rupiah amounts display as whole numbers: `Rp1.500.000`, with negatives as `-Rp150.000`.
   - Order totals are whole rupiah from `OrderTotals`, computed exactly as the backend checks them: rounded unit prices and modifier deltas, the discount rounded before it is clamped, total = subtotal − discount, change = paid − total. The payment screen shows these values, so the screen, the stored order and the server agree.
   - A percent discount may have decimals, typed with a comma or a dot ("7,5" is 7.5 %). It is turned into a whole-rupiah `discount` before the order is saved; the server never receives a percentage.
   - Discount fields accept only digits, dots and commas. A percent that is not one number (e.g. "7,,5") shows "Format persen tidak valid. Contoh: 7,5" and blocks payment, as does a percent above 100.
   - Times display in WIB (UTC+7).
8. **HTTP 401 on a request that carried a token:** clear the token, return to the login page, and show "Sesi login tidak valid. Silakan login ulang.". A failed login keeps the backend's message. The local database and outbox are kept; queued data is sent after the next login.
   - At startup, `/me` answered with any other 4xx (not 408 or 429) also clears the token. No answer, a 5xx, 408 or 429 opens the app offline with the cached user.
9. Receipts print only on explicit user action, never automatically.
10. Saved (table) carts exist only on the device. They are never sent to the backend; only the checked-out order is synced. Reloading the carts (opening Keranjang, pull to refresh) keeps the order being built and its selected cart; only a store switch clears it.

## 4. Architecture

Feature-first Clean Architecture with Riverpod. Dependency direction:

```
presentation -> application -> domain <- data        core <- (everything)
```

Each feature under `lib/features/<feature>/` (`auth`, `cashier`, `products`, `attendance`, `sync`) has these layers:

| Layer | Contents |
|---|---|
| `domain/` | Entities and repository interfaces. Dart SDK only. |
| `data/` | Models and `Api*Repository` implementations. The only place that touches `ApiClient`. |
| `application/` | Riverpod providers and `Notifier`/`AsyncNotifier` controllers. Business rules live here. |
| `presentation/` | Pages and widgets. They render and call controllers via `ref`. |

**Networking (`lib/core/network/`)**
- `ApiClient` wraps Dio and does the following:
  - Attaches `Authorization: Bearer` from `TokenStorage`.
  - Logs requests through `AppLogger` (debug builds only), with password and token fields redacted.
  - Converts every `DioException` into an Indonesian `ApiException`.
  - Emits on `unauthorized` when a token is rejected.
- Backend responses use the envelope `{status, message, data}`. Parse them with `ApiResponse.fromJson`, and lists with `PaginatedResponse.fromJson`.
- Presentation catches `ApiException` and shows `error.message`.

**Offline storage and sync**
- `lib/core/database/`: `LocalDatabase` (sqflite, schema v1, file `calon_mantoe.db`) with the tables for sessions, orders, cash movements, carts, menu cache, `outbox`, `counters` and a `kv` table (`KeyValueStore`) for small values such as the cached user and bootstrap flags.
- Local-first repositories (`cashier/data/local/`: `LocalOrderRepository`, `LocalCashierSessionRepository`, `LocalCartRepository`, `CachedMenuRepository`) read and write SQLite. Each write that must reach the backend also adds an outbox entry in the same transaction. Money is stored as INTEGER rupiah and times as ISO-8601 UTC.
- `lib/features/sync/` owns the outbox:
  - `SyncEngine` sends the oldest entries first in batches of at most 20 to `POST /pos/sync` and applies the per-entry results (`ok`, `rejected`, `retry`).
  - A `retry` result keeps its reason (`last_error_code`/`last_error`; `missing_result` or `unknown_status` when the response lacks one). A pending entry the server has asked to resend 8 times in a row is *stuck*: it is still sent, but counts as "perlu perhatian" with Coba Lagi and Abaikan, like a rejected entry. A request that fails as a whole (offline, 5xx) clears the reason and does not count as an attempt, so being offline never makes an entry stuck. Coba Lagi and Abaikan wait for a running round to finish, since it may be sending that entry.
  - `SyncController` runs rounds single-flight. Triggers: a write (`nudge`), app resume, a store change, a 30 s poll while data is queued, and Cek & Sinkronkan. Each round sends the active store first, then what other stores still have queued (for example from before the account's store changed), unless the network failed. Nothing new starts while nobody is signed in: a round stops before its next batch, and before other stores, once the cashier signs out. Another account starts with a clean status. It exposes the queue counts (other stores as `otherStores`) and the network state (online, slow from 3 s, offline). A round with nothing to send keeps a refusal (`refused`) and its reason. After a failed round it retries after 30 s, 1 m, 2 m, then 5 m. Its `dataVersion` grows whenever sync changed local data; the cashier order, session and cash-movement providers refresh on it (`watchSyncedData`), so views and reprints show final numbers after a sync. They keep their value while they read again, so views do not flash a spinner and Tutup Kasir still finds the session.
  - After any round that did not fail on the network it purges synced sessions that are closed and older than 7 days. `pending` and `failed` entries are never purged.
  - `SyncStatusIndicator` and `SyncPanel` show the state in the UI.
- `OfflineBootstrapper` prepares each store on first use: one online pass fills the menu cache and imports the open cashier session, with its orders and cash movements, and the table carts. Until then the store needs the network.
  - The open session's orders and cash movements follow the cart rule below. A lasting error prepares the store without them and tells the cashier (`sessionDataFailure`); the summary then lacks the earlier sales.
  - When the server answers the cart request with a lasting error (500, or a 4xx other than 408 and 429), the store is prepared without those carts and the cashier is told. With no answer, or a passing error (408, 429, 502, 503, 504), the setup fails, so the next try still imports them.
  - A store that is already prepared opens with its cached menu and downloads the menu again in the background (`MenuRefreshController.refreshQuietly`), which reloads the menu views.
- `MenuAutoRefreshController` brings web admin menu edits (products, categories, modifiers) to the tablet without a manual refresh.
  - While a cashier is signed in and the app is in front, it asks `GET /pos/menu/version` every 15 s and on app resume. It stops in the background.
  - The menu is downloaded only when that version differs from the one kept with the cache (`MenuCacheRefresher.refreshIfChanged`), and only then do the menu views reload.
  - A server without the endpoint (404) or without a version gets the whole menu downloaded at most every 5 minutes instead. Offline checks stay silent.
  - A failed setup shows why on the "Siapkan mode offline" card, with Coba Lagi, Ganti Store and Keluar.
- `ServerHistoryImporter` brings in the store's closed sessions from the WIB date six days ago, with their orders and cash movements, each time Riwayat or Rekap Kas opens (`serverHistoryImportProvider`).
  - Imported rows are `synced` and queue nothing. `ServerHistoryWriter` skips a row the tablet holds, matched by `server_id` or by the server's `client_id` (the tablet's `local_id`).
  - Riwayat, Detail Kas, Produk Terjual and reprints then work on them like local data, also offline.
  - Offline it adds no notice. A server refusal shows "Riwayat dari server belum termuat (kode …)." on both screens.

**Auth**
- `AuthController` validates the stored token against `/me` on startup.
- `_AuthGate` in `lib/app/app.dart` shows `LoginPage` or `CashierDemoPage`.

**Navigation**
- There is no router package. `CashierDemoPage` holds a `CashierScreen` enum in `setState`, and shows `_SideMenu` at width ≥ 900 and `_DemoDrawer` below that.
- Cashier screens are `part` files of `cashier_demo_page.dart` under `presentation/pages/cashier_demo/`. A new screen needs a `part`, an enum value and a `switch` arm.

**Printing**
- `BluetoothReceiptPrinter` (`cashier/data/repositories/`) writes in chunks and retries.
- Connecting tries the app's own socket first, then `print_bluetooth_thermal`. The socket is the `MethodChannel` `calon_mantoe/native_bluetooth_printer` (three modes), with `calon_mantoe/bluetooth_permissions`, both in `android/app/src/main/kotlin/com/example/calon_mantoe/MainActivity.kt`.
  - Socket work (connect, disconnect, write) runs on one background printer thread and answers on the main thread. A printer that does not answer blocks for seconds per mode; on the main thread that froze the app until Android closed it.
  - `bluetooth_classic` is not used to connect, for the same reason: it opens its socket on the main thread. It still lists paired printers.
- Receipt bytes are built in `bluetooth_receipt_printer/receipt_bytes.dart`.
- Test Struk (Pengaturan) prints a sample payment receipt with the same builder, the printer's saved logo format and the signed-in cashier as operator, closed by "STRUK TES PRINTER / BUKAN BUKTI PEMBAYARAN" instead of "Terima kasih".
- The payment receipt logo uses the format saved for the connected printer (`ReceiptLogoFormat`, kept per Bluetooth address in `kv`). Printers do not report which image command they understand, and one they misread prints as random characters. So connecting an unchecked printer offers a numbered logo test slip (also under Pengaturan › Cek Logo), and the cashier picks the format that printed cleanly. Until then receipts use raster (`GS v 0`).

**Permissions**
- On the very first launch, `StartupPermissions` (`lib/core/permissions/`) asks for the camera, location and (Android 12+) Bluetooth in one request, through the `calon_mantoe/app_permissions` MethodChannel in `MainActivity.kt`. This happens before login.
  - The request is remembered in `kv`, so later launches do not ask again. A request that fails is retried at the next launch.
- A permission refused there is asked again by the feature that needs it: the printer (`calon_mantoe/bluetooth_permissions`), the attendance location (`geolocator`) and the selfie camera (`image_picker`).

**API contract**
- `POS_FLUTTER_API_REFERENCE.md` describes the endpoints, including "Sinkronisasi Offline" (`POST /pos/sync`), which the app uses for sessions, orders and cash movements.
- `POS_CART_SYNC_ITEMS_API.md` covers the sync (replace) mode for cart items, and `POS_CART_BULK_ITEMS_API.md` covers the bulk (add) mode.

## 5. Constraints

### MUST

- Write user-facing text and error messages in Indonesian.
- Take every colour from `AppColors` and every size, radius and text style from the design system scale (§9). A value the scale lacks goes into `lib/app/theme/` and the design system first.
- Keep the layer direction from §4:
  - Presentation never imports `data/`, `ApiClient` or Dio.
  - Domain imports only the Dart SDK and other domain files.
  - Data never imports application or presentation.
  - Core never imports features.
- Put business rules and orchestration in application controllers, not widgets. Widgets use `ref.watch` to render and `ref.read` in handlers.
- Hand-write every provider, model, `fromJson` and `copyWith`.
- Convert transport and parsing errors in the data layer, and never swallow failures silently.
- Fix bugs test-first: write a failing test, watch it fail, then fix.
- Add widget tests to `test/widget_test.dart`, using hand-written `_Fake*` classes and the `_testApp(...)` overrides. Non-widget tests (database, sync, repositories) may live under `test/offline/`. Tests never hit the network.
- Make the smallest correct change that matches the surrounding code.
- Work on a branch (`<type>/<topic>`) and commit only when the user asks.

### MUST NOT

- No code generation:
  - no `build_runner`, `riverpod_generator`, `riverpod_annotation`, `freezed`, `json_serializable` or `custom_lint`;
  - no `*.g.dart` or `*.freezed.dart` files, and no `part '*.g.dart'` directives;
  - no `@riverpod`, `@freezed` or `@JsonSerializable` annotations.
- No hard-coded colours or fonts outside `lib/app/theme/`: no `Color(0x…)`, `Color.fromARGB`/`fromRGBO`, no `Colors.*` other than `white`, `transparent` and `black` (shadows only), no `fontFamily`.
- No mocking packages (`mockito`, `mocktail`), no router package (`go_router`, `auto_route`), and no other state management (`provider`, `bloc`, `get`, `mobx`).
- No new dependency without the user's approval. Approved: `sqflite`, `path` and dev `sqflite_common_ffi` (offline mode).
- No payment gateway, payment webhook, QR generation or table-QR ordering (see §3.4).
- No commits directly to `main`/`master`, and no force pushes.
- Do not rename the `asstes/` folder: the typo is intentional and matches `pubspec.yaml`.
- Do not log tokens or passwords; use `AppLogger`, which `ApiClient` already sanitizes.
- Do not change `.env` / `API_BASE_URL` without asking. It is bundled as an asset, so a change needs a full restart.

### Known exceptions (existing debt — don't copy, don't expand)

- Some logic still sits in widgets:
  - store-switch orchestration in `store_selector.dart`;
  - cash reconciliation in `sold_products_screen.dart`.
  Move it to the application layer when you next touch that code; don't add more.
- `.agents/skills/flutter-clean-riverpod-generator` recommends `riverpod_generator`/`build_runner`. Ignore that part of the skill: this file wins.

## 6. Quality gate

After any Dart change:

```bash
dart format . && flutter analyze && flutter test
```

Also run `flutter build apk --debug` when startup, routing, Android code or dependencies change. Never claim work is done without running the gate and reading its output.

## 7. Enforcement

The rules in §5 that a machine can check are enforced. Both tools share one rule module, `.agents/policy/policy.mjs`, whose tests run with `node --test .agents/policy/`.

| What | Claude Code | opencode |
|---|---|---|
| Block codegen, banned packages, generated files, layer violations, hard-coded colours and fonts, commits on `main`, force push | `PreToolUse` hook → `.claude/hooks/guard.mjs` | `.opencode/plugin/guard.ts` (`tool.execute.before`) |
| Ask before `pub add` and `git push` | guard hook (`ask`) + `permissions.ask` | `opencode.json` `permission.bash` |
| Format Dart files after each edit | `PostToolUse` → `.claude/hooks/post-edit.mjs` | — |
| Remind to sync the design system after `lib/app/theme/` changes | `PostToolUse` → `.claude/hooks/post-edit.mjs` | `guard.ts` (`tool.execute.after`) |
| Quality gate before finishing (only when Dart files changed; skipped if that exact change already passed) | `Stop` → `.claude/hooks/gate.mjs` | follow §6 by hand / `/flutter-ui` |

How it behaves:
- The hooks need Node.js ≥ 18 on `PATH`. Without it the hooks error and fail open.
- When a hook blocks you, fix the cause. Do not edit the hooks, settings or policy to get around a block unless the user explicitly asks.
- To change a rule, edit `policy.mjs` **and** its test **and** §5 together.

## 8. Commands and configuration

```bash
flutter pub get
flutter run                      # needs a reachable API_BASE_URL (see .env)
dart format .
flutter analyze
flutter test
flutter test test/offline/       # database, sync and local repository tests
flutter test --plain-name 'menu response maps product modifiers'   # single test
flutter build apk --debug
node --test .agents/policy/      # guard rule tests
```

- `API_BASE_URL` comes from `.env`, loaded in `main.dart` via `flutter_dotenv` and listed as an asset in `pubspec.yaml`.
- `ApiClient.defaultBaseUrl` falls back to `--dart-define=API_BASE_URL=...`, then to `http://127.0.0.1:8000/api`.

## 9. Design system and UI references

When sources disagree, this order wins:

1. `lib/app/theme/` (`AppColors`, `AppTheme`) for values.
2. The **Calon Mantoe POS design system** for how values are used: <https://claude.ai/artifact/6773ZKEuC1iQwwz6twm5Xf>. Agents with the Artifact tool read `project/README.md` there, then the component's `README.md`. It is private; share it from its page so teammates can open it.
3. The screenshots in `ui example/` for layout and flow only. Their font and some colours differ from the code; follow the code.

Design rules (`[enforced]` = blocked by the agent hooks):
- Colours only from `AppColors` `[enforced]`. Token names map to constants: `red`, `green`, `ink`, `muted`, `line`, `surface`, `grey`, `tabs-track` → `tabsTrack`, `keypad-surface` → `keypadSurface`, `keypad-key` → `keypadKey`; shadows use `AppColors.cardShadow`, `AppColors.keyShadow` or `Colors.black.withValues(alpha: …)`.
- Roboto only, set once in `AppTheme` `[enforced]`. Text styles come from the design system scale: `page-title` 21/w800 (`_Styles.title`), `dialog-title` 22/w900, `heading` 16/w800 (`_Styles.heading`), body 14.
- Radius: `4` for modal and cashier-session buttons, `6` for modal frames, search and cards, `8` for summary cards and quantity buttons, `999` for pills.
- Modals use `CashierModalFrame` (`lib/app/widgets/cashier_modal_frame.dart`); Batal (`surface`) left with flex 1, Simpan (`red`) right with flex 2.
- `red` is for the main action and selected state only; `green` only for money in and OK status, always with a word or icon.
- Money `Rp1.500.000`, negatives `-Rp150.000`; dates `Senin, 11 Okt 2026 14:05 WIB`.

When `lib/app/theme/` changes, update the matching token in the design system (`project/tokens.json`) and this section in the same change. The agent hooks remind you, but do not block.

Read the relevant screenshot before changing a screen it covers:

- `transaksi`
- `riwayat transaksi`
- `rekap kas`
- `detail kas1`..`3`
- `daftar produk terjual`
- `buka atau tutup kasir`

Navigation rules for the cash screens:
- `detail kas1/2/3` together form **one** scrollable Detail Kas page.
- Detail Kas opens from a session-history row, not from the active-session card.
- Daftar Produk Terjual opens from the button inside Detail Kas.
- Rekap Kas, Detail Kas and Produk Terjual keep the same sidebar item selected.

## 10. Skills

Project skills live in `.agents/skills/`:

- Before any Flutter code change, follow `flutter-clean-riverpod-generator`, minus its codegen advice (§5).
- Before any cashier/POS UI, layout, navigation, modal or sidebar change, or anything referencing `ui example/`, follow `flutter-cashier-ui-from-examples`, together with the design rules in §9.
- If the user writes `gunakan skill <name>`, load that skill before doing any work.

opencode only:
- Before editing opencode configuration, skills, commands, agents, plugins or files under `.opencode/`, load `customize-opencode`.
- `/flutter-ui <task>` forces both skills and the gate for tasks based on `ui example/`.
