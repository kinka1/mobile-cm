# Format Logo Struk per Printer — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Logo struk pembayaran tercetak dengan format gambar yang disimpan untuk printer yang terhubung (raster / 24 titik / 8 titik / tanpa logo), dipilih kasir sekali per printer lewat lembar tes.

**Architecture:** Enum domain `ReceiptLogoFormat` + repository per printer (tabel `kv`). `BluetoothReceiptPrinter` meng-encode logo sesuai format dan mencetak lembar tes. `PrinterController` memilih format untuk printer yang terhubung. Layar Pengaturan menampilkan format, tombol Cek Logo dan dua dialog.

**Tech Stack:** Flutter, Riverpod 3 (tulis tangan), esc_pos_utils_plus 2.0.4, image 4.9.1, sqflite (`kv`).

**Spec:** `docs/superpowers/specs/2026-12-27-printer-logo-format-design.md`

## Global Constraints

- Tidak ada dependensi baru dan tidak ada codegen.
- Semua teks untuk pengguna berbahasa Indonesia, dan warna hanya dari `AppColors`.
- Modal memakai `CashierModalFrame`. Batal (`surface`) di kiri dengan flex 1, aksi utama (`red`) di kanan dengan flex 2, radius tombol 4, judul 22/w900.
- Presentation tidak meng-import `data/`, dan domain hanya memakai Dart SDK.
- Tidak mencetak apa pun tanpa ketukan kasir (aturan 3.9).
- Commit hanya kalau pengguna meminta (AGENTS §5), jadi plan ini tidak punya langkah commit.
- Gate: `dart format . && flutter analyze && flutter test`.

## Review Focus

- **Koneksi tanpa alamat** (thermal plugin setelah aplikasi dibuka ulang): memakai format printer terakhir yang dihubungkan. Diuji di Task 3.
- **Logo yang lebarnya bukan kelipatan 8:** raster tidak boleh kosong. Diuji di Task 1.
- **Format "Tanpa logo":** struk tidak berisi perintah gambar apa pun. Diuji di Task 1.
- **Kasir menekan Nanti atau Batal:** tidak ada yang disimpan, dan status tetap "Belum dicek". Diuji di Task 4.
- **Cetak lembar tes gagal:** pesan error tampil dan dialog pilihan tidak muncul. Diuji di Task 4.

---

### Task 1: Encode logo per format + lembar tes

**Files:**
- Create: `lib/features/cashier/domain/entities/receipt_logo_format.dart`
- Modify: `lib/features/cashier/data/repositories/bluetooth_receipt_printer.dart`, `.../bluetooth_receipt_printer/receipt_bytes.dart`
- Test: `test/printer/receipt_logo_bytes_test.dart`

**Interfaces — Produces:**
- `enum ReceiptLogoFormat { raster, bitImage24, bitImage8, none }`
  - Fields: `storageValue` (`'raster'`, `'bit_image_24'`, `'bit_image_8'`, `'none'`) and `label` (`'Raster'`, `'Gambar 24 titik'`, `'Gambar 8 titik'`, `'Tanpa logo'`).
  - `static const fallback = raster`.
  - `static const testable = [raster, bitImage24, bitImage8]`.
  - `static ReceiptLogoFormat? fromStorage(String? value)`.
- `List<int> receiptLogoBytes(Generator generator, img.Image logo, ReceiptLogoFormat format)` (top-level, in `receipt_bytes.dart`).
- `List<int> logoTestBytes(Generator generator, img.Image logo, {String? printerName})`.
- `BluetoothReceiptPrinter.printReceipt(PosOrder order, {String? operatorName, ReceiptLogoFormat logoFormat = ReceiptLogoFormat.fallback})`.
- `BluetoothReceiptPrinter.printLogoTest({String? printerName})`.

- [ ] **Step 1: Write the failing tests.** Use `Generator(PaperSize.mm58, await CapabilityProfile.load())` and a synthetic logo (black rectangle on white). Cases:
  - `raster logo uses GS v 0 and no ESC *`: contains `[0x1D,0x76,0x30,0, widthBytes,0, h,0]`; no `[0x1B,0x2A]`.
  - `raster logo pads a width that is not a multiple of 8`: a 20-px-wide logo gives `xL == 3`, and the data has non-zero bytes.
  - `24-dot logo uses ESC * 33`: contains `[0x1B,0x2A,33, w,0]`; no `GS v 0`.
  - `8-dot logo uses ESC * 1 with one byte per column`: each strip is `[0x1B,0x2A,1,w,0]` + `w` bytes + `0x0A`; strip count is `ceil(round(h/3)/8)`; no `ESC * 33`.
  - `no-logo format sends no bytes`: result is empty.
  - `logo test slip numbers the three formats in testable order`: text `1. Raster`, then `2. Gambar 24 titik`, then `3. Gambar 8 titik` appear in order, each followed by its own image command; `ESC @` comes before each sample.
- [ ] **Step 2:** Run `flutter test test/printer/receipt_logo_bytes_test.dart`. Expected: FAIL (`ReceiptLogoFormat` and the encoders are not defined).
- [ ] **Step 3: Implement.**
  - Raster: `generator.imageRaster` after padding the width to a multiple of 8 on a white canvas.
  - 24-dot: `generator.image` (current behaviour).
  - 8-dot: hand-encoded. `setStyles(align center)`, `ESC 3 0`, height squashed to `max(8, round(h/3))`, then per strip of 8 rows `ESC * 1 nL nH` + one byte per column (MSB = top row, dark = luminance < 128) + LF, then `ESC 2`.
  - Test slip: reset, title `TES FORMAT LOGO`, `Printer: <name>`, then per format `reset` + `n. label` + logo + feed + hr, then the closing text `Pilih nomor logo yang rapi` / `di menu Pengaturan aplikasi.`.
  - `_buildPaymentReceiptBytes` gets `logoFormat`, and skips loading the logo for `none`.
- [ ] **Step 4:** Run the same test file. Expected: PASS.

### Task 2: Simpan format per printer

**Files:**
- Create: `lib/features/cashier/domain/repositories/printer_logo_format_repository.dart`, `lib/features/cashier/data/local/local_printer_logo_format_repository.dart`
- Test: `test/offline/printer_logo_format_repository_test.dart`

**Interfaces — Produces:** `abstract class PrinterLogoFormatRepository` with:
- `Future<ReceiptLogoFormat?> formatFor(String printerKey)`
- `Future<void> saveFormat(String printerKey, ReceiptLogoFormat format)`
- `Future<String?> lastPrinterKey()`
- `Future<void> saveLastPrinterKey(String printerKey)`

`LocalPrinterLogoFormatRepository(KeyValueStore kv)` stores the formats under the keys `printer_logo_format:<key>` and `printer_logo_last_printer`.

- [ ] **Step 1: Write the failing tests** (using `openTestDatabase()`):
  - `unknown printer has no format` → `null`.
  - `format is saved per printer`: AA → bitImage8 and BB → raster are read back separately.
  - `saving again replaces the format`.
  - `last printer key round-trips`.
- [ ] **Step 2:** Run `flutter test test/offline/printer_logo_format_repository_test.dart`. Expected: FAIL.
- [ ] **Step 3:** Implement on top of `KeyValueStore`.
- [ ] **Step 4:** Run again. Expected: PASS.

### Task 3: PrinterController memakai format printer yang terhubung

**Files:**
- Modify: `lib/features/cashier/application/printer_providers.dart`
- Test: `test/printer/printer_controller_test.dart`

**Interfaces:**
- Consumes: Tasks 1 and 2.
- Produces:
  - `printerLogoFormatRepositoryProvider` (`Provider<PrinterLogoFormatRepository>`, backed by `localDatabaseProvider.kv`).
  - `connectedPrinterLogoFormatProvider` (`FutureProvider<ReceiptLogoFormat?>`).
  - On `PrinterController`:
    - `Future<ReceiptLogoFormat?> savedLogoFormat()`
    - `Future<bool> needsLogoCheck()`
    - `Future<void> saveLogoFormat(ReceiptLogoFormat format)`
    - `Future<void> printLogoTest()`
  - `printReceipt` sends the saved format, or `fallback`.
  - `connect` remembers the device address as the last printer.

- [ ] **Step 1: Write the failing tests** with a `ProviderContainer`, a hand-written `_FakeReceiptPrinter implements BluetoothReceiptPrinter` (records `logoFormat` and `printLogoTest` calls) and an in-memory fake repository:
  - `receipt uses the format saved for the connected printer`.
  - `receipt uses raster for a printer that was never checked`.
  - `connection without an address uses the last connected printer's format`.
  - `needsLogoCheck is true until a format is saved`.
  - `printLogoTest passes the printer name`.
- [ ] **Step 2:** Run `flutter test test/printer/printer_controller_test.dart`. Expected: FAIL.
- [ ] **Step 3:** Implement. The key is `connection.address`, or `lastPrinterKey()` when there is none; with no key, `savedLogoFormat` returns null. `saveLogoFormat` throws `ReceiptPrinterException('Printer belum terhubung.')` when there is no key, and invalidates `connectedPrinterLogoFormatProvider`.
- [ ] **Step 4:** Run again. Expected: PASS.

### Task 4: Layar Pengaturan, dialog, dan dokumentasi

**Files:**
- Create: `lib/features/cashier/presentation/pages/cashier_demo/printer_logo_dialogs.dart` (part)
- Modify: `cashier_demo_page.dart` (part directive + domain import), `settings_screen.dart`, `settings_widgets.dart`, `AGENTS.md` (glossary + Printing)
- Test: `test/widget_test.dart`

**Interfaces — Consumes:** Task 3. `_testApp` gets `printerLogoFormatRepository` (in-memory fake by default) and `pairedPrinters` (overrides the paired-devices and hardware-status providers). `_FakePrinterController` overrides `connect`, `printLogoTest` and an optional `logoTestError`.

- [ ] **Step 1: Write the failing widget tests:**
  - `connecting an unchecked printer offers the logo test and saves the chosen format`: tap Hubungkan → `Printer Baru Terhubung` → `Cetak Tes` → `Pilih Format Logo` → tap `3 · Gambar 8 titik` → `Simpan`. The repo holds bitImage8 for that address, and the card shows `Gambar 8 titik`.
  - `connecting a checked printer does not offer the logo test`.
  - `Nanti saves nothing and the card shows Belum dicek`: shows `Belum dicek (pakai Raster)`.
  - `a failed logo test shows the error and no choice dialog`.
  - `Cek Logo prints the test sheet and Tidak ada saves no-logo`.
- [ ] **Step 2:** Run `flutter test test/widget_test.dart --plain-name "logo"`. Expected: FAIL.
- [ ] **Step 3: Implement.**
  - Copy:
    - Offer dialog: title `Printer Baru Terhubung`, body `Format logo untuk printer {name} belum dicek. Cetak 1 lembar tes untuk memilih format yang logonya rapi?`, buttons `Nanti` / `Cetak Tes`.
    - Choice dialog: title `Pilih Format Logo`, body `Lihat kertas tes. Logo nomor berapa yang tercetak rapi?`, option tiles `1 · Raster`, `2 · Gambar 24 titik`, `3 · Gambar 8 titik`, `Tidak ada yang rapi (cetak tanpa logo)`, selected tile with a `red` border, buttons `Batal` / `Simpan`.
    - Snackbars: `Lembar tes logo dikirim ke printer.` and `Format logo disimpan: {label}.`
    - Card: row `Format Logo` and button `Cek Logo`.
  - AGENTS.md: glossary row "Format logo struk", plus a Printing bullet about the per-printer format and the raster fallback.
- [ ] **Step 4:** Run the gate. Expected: format clean, `No issues found!`, all tests pass.
