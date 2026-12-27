# Server History After Reinstall Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** After a reinstall, the open cashier session keeps its orders and cash movements, and Riwayat and Rekap Kas show the store's last 7 days from the server.

**Architecture:** Server data is copied into the local SQLite tables as `synced` rows. Every existing screen and provider then works unchanged. `OfflineBootstrapper` imports the open session's data. A new `ServerHistoryImporter` imports closed sessions each time Riwayat or Rekap Kas opens.

**Tech Stack:** Flutter, Riverpod 3 (hand-written providers), sqflite, Dio via `ApiClient`.

**Spec:** `docs/superpowers/specs/2026-12-27-server-history-after-reinstall-design.md`

## Global Constraints

- Hand-written models and providers only: no codegen.
- User-facing text is Indonesian.
- Presentation never imports `data/`.
- Money is stored as INTEGER rupiah. Times are stored as ISO-8601 UTC.
- Imported rows are `sync_state = 'synced'` and never get an outbox entry.
- Tests never hit the network. Use the Dio adapter pattern from `test/offline/api_sync_repository_test.dart`.

## Review Focus

1. A server order already stored locally, matched by `server_id` or by `client_id` = `local_id`, must not be inserted twice.
2. Money arrives as strings (`"36000.00"`) and must be stored as whole rupiah.
3. Every page of a paginated response is read until `last_page`.
4. A lasting server error on the open session's orders must not block preparing the store.
5. After importing `T3-261227-0012`, the next local order that day is `T3-261227-0013`.

---

### Task 1: Read server sessions, orders and cash movements; write them locally

**Files:**
- Modify: `lib/features/cashier/data/models/pos_order_model.dart`
- Modify: `lib/features/cashier/data/models/cashier_session_model.dart`
- Create: `lib/features/cashier/data/models/cash_movement_model.dart`
- Modify: `lib/features/cashier/domain/entities/temp_order_number.dart`
- Modify: `lib/features/cashier/data/repositories/api_cashier_session_repository.dart`
- Create: `lib/features/cashier/data/local/server_history_writer.dart`
- Test: `test/offline/server_history_writer_test.dart`, `test/offline/api_cashier_session_repository_test.dart`

**Interfaces:**
- Produces:
  - Model additions: `PosOrderModel.storeId`, `.employeeId`, `.clientId`, `.clientOrderNumber`; `PosOrderItemModel.isCustom`; `CashierSessionModel.clientId`, `.closingCash`, `.closedAt`, `.closingNotes`; `CashMovementModel.fromJson`.
  - `({String counterKey, int sequence})? parseTempOrderNumber(String number)`.
  - `ApiCashierSessionRepository.getClosedSessions({required int storeId, required String fromDate})`, returning `Future<List<CashierSessionModel>>`.
  - `ApiCashierSessionRepository.getSessionOrders({required int sessionId})`, returning `Future<List<PosOrderModel>>`.
  - `ApiCashierSessionRepository.getSessionCashMovements({required int sessionId})`, returning `Future<List<CashMovementModel>>`.
  - `ServerHistoryWriter`:
    - `findSession(DatabaseExecutor, {required int serverId, String? clientId})` → `Future<int?>`
    - `insertClosedSession(Transaction, CashierSessionModel)` → `Future<int>`
    - `insertOrders(Transaction, {required int sessionId, required List<PosOrderModel> orders})` → `Future<int>`
    - `insertCashMovements(Transaction, {required int sessionId, required List<CashMovementModel> movements})` → `Future<int>`

- [ ] **Step 1: Write the failing tests**
  - The writer stores a closed session with its orders (items, modifiers, payment) and cash movements as synced. The local summary then matches: cash sales, cash in/out, expected cash.
  - Already-stored orders are skipped, whether matched by `server_id` or by `client_id`.
  - A custom item is stored with type `custom`.
  - The counter is bumped, so the next `placeOrder` gets `0013`.
  - The API reads every page and maps string money.
- [ ] **Step 2: Run** `flutter test test/offline/server_history_writer_test.dart test/offline/api_cashier_session_repository_test.dart`. Expected: FAIL (missing types and methods).
- [ ] **Step 3: Implement** the model fields, parser, API methods (loop `page` until `last_page`) and the writer.
- [ ] **Step 4: Run** the same tests. Expected: PASS.

### Task 2: Bootstrap imports the open session's orders and cash movements

**Files:**
- Modify: `lib/features/cashier/application/offline_bootstrapper.dart`
- Modify: `lib/features/cashier/data/local/local_cashier_session_repository.dart` (`importOpenSession` returns the local id)
- Modify: `lib/features/cashier/presentation/pages/cashier_demo_page.dart` (show the session notice like `cartsFailure`)
- Test: `test/offline/bootstrap_test.dart`

- [ ] **Step 1: Write the failing tests**
  - Bootstrap with an open session stores its orders and movements, and the summary's expected cash includes them.
  - A 500 on the orders still prepares the store and sets `BootstrapResult.sessionDataFailure`.
  - A missing response (`statusCode` null) fails the setup.
- [ ] **Step 2: Run** `flutter test test/offline/bootstrap_test.dart`. Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run.** Expected: PASS.

### Task 3: Import closed sessions when Riwayat or Rekap Kas opens

**Files:**
- Create: `lib/features/cashier/application/server_history_importer.dart` (`ServerHistoryImporter`, `serverHistoryImporterProvider`, `serverHistoryImportProvider`, `ServerHistoryImportResult`)
- Modify: `history_order_detail.dart` (`HistoryScreen`), `cash_summary_screen.dart`
- Test: `test/offline/server_history_importer_test.dart`, `test/widget_test.dart`

**Interfaces:**
- Produces:
  - `ServerHistoryImporter.importRecent({required int storeId})` → `Future<int>` (sessions imported)
  - `serverHistoryImportProvider`: `FutureProvider.autoDispose<ServerHistoryImportResult>`, with `notice` null unless the server refused.

- [ ] **Step 1: Write the failing tests**
  - Imports sessions not held locally and skips held ones.
  - Asks with `from_date` = WIB date six days ago.
  - A second run imports nothing.
  - Widget: Riwayat shows an imported order after the import. A server refusal shows the notice. Offline shows none.
- [ ] **Step 2: Run.** Expected: FAIL.
- [ ] **Step 3: Implement.** On imports > 0, invalidate `posOrdersProvider` and `cashierSessionsProvider`.
- [ ] **Step 4: Run.** Expected: PASS.

### Task 4: Docs and gate

- [ ] Update AGENTS.md §4 (offline storage, bootstrap) and §10 rule as needed.
- [ ] Run `dart format . && flutter analyze && flutter test`. Expected: all pass.
