import 'package:calon_mantoe/core/database/database_providers.dart';
import 'package:calon_mantoe/core/debug/app_logger.dart';
import 'package:calon_mantoe/features/cashier/data/local/local_printer_logo_format_repository.dart';
import 'package:calon_mantoe/features/cashier/data/repositories/bluetooth_receipt_printer.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cash_movement.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cashier_session.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cashier_session_summary.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_order.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/printer_connection.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/receipt_logo_format.dart';
import 'package:calon_mantoe/features/cashier/domain/repositories/printer_logo_format_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final bluetoothReceiptPrinterProvider = Provider<BluetoothReceiptPrinter>((
  ref,
) {
  return BluetoothReceiptPrinter();
});

final printerLogoFormatRepositoryProvider =
    Provider<PrinterLogoFormatRepository>((ref) {
      return LocalPrinterLogoFormatRepository(
        ref.watch(localDatabaseProvider).kv,
      );
    });

/// The logo format saved for the connected printer. Null while no printer
/// is connected or the connected one has not been checked; receipts then
/// use [ReceiptLogoFormat.fallback].
final connectedPrinterLogoFormatProvider = FutureProvider<ReceiptLogoFormat?>((
  ref,
) async {
  await ref.watch(printerControllerProvider.future);
  return ref.read(printerControllerProvider.notifier).savedLogoFormat();
});

final printerControllerProvider =
    AsyncNotifierProvider<PrinterController, PrinterConnection>(
      PrinterController.new,
    );

final pairedBluetoothPrintersProvider = FutureProvider<List<PrinterDevice>>((
  ref,
) {
  return ref.watch(bluetoothReceiptPrinterProvider).getPairedDevices();
});

final printerHardwareStatusProvider = FutureProvider<PrinterHardwareStatus>((
  ref,
) {
  return ref.watch(bluetoothReceiptPrinterProvider).getHardwareStatus();
});

class PrinterController extends AsyncNotifier<PrinterConnection> {
  @override
  Future<PrinterConnection> build() {
    return ref.watch(bluetoothReceiptPrinterProvider).getConnection();
  }

  Future<void> connect(PrinterDevice device) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() {
      return ref.read(bluetoothReceiptPrinterProvider).connect(device);
    });
    ref.invalidate(printerHardwareStatusProvider);
    final address = state.value?.address;
    if (state.value?.connected != true || address == null || address.isEmpty) {
      return;
    }
    try {
      // A later connection may report no address (the thermal plugin after
      // a restart); it is then taken to be this printer.
      await ref
          .read(printerLogoFormatRepositoryProvider)
          .saveLastPrinterKey(address);
    } catch (error) {
      // The printer is connected; only the no-address fallback is lost.
      AppLogger.error('PRINTER', 'save last printer failed', error);
    }
  }

  /// The logo format saved for the connected printer, or null when it has
  /// not been checked or no printer is connected.
  Future<ReceiptLogoFormat?> savedLogoFormat() async {
    final key = await _printerKey();
    if (key == null) return null;
    return ref.read(printerLogoFormatRepositoryProvider).formatFor(key);
  }

  /// Whether the connected printer still needs its logo format checked.
  Future<bool> needsLogoCheck() async {
    final key = await _printerKey();
    if (key == null) return false;
    final saved = await ref
        .read(printerLogoFormatRepositoryProvider)
        .formatFor(key);
    return saved == null;
  }

  /// Saves [format] as the logo format of the connected printer.
  Future<void> saveLogoFormat(ReceiptLogoFormat format) async {
    final key = await _printerKey();
    if (key == null) {
      throw const ReceiptPrinterException('Printer belum terhubung.');
    }
    await ref.read(printerLogoFormatRepositoryProvider).saveFormat(key, format);
    // connectedPrinterLogoFormatProvider watches this controller, so a
    // rebuild here makes it read the saved format again.
    ref.invalidateSelf();
  }

  /// Prints the numbered logo test slip on the connected printer.
  Future<void> printLogoTest() async {
    final printer = ref.read(bluetoothReceiptPrinterProvider);
    final connection = await printer.getConnection();
    await printer.printLogoTest(printerName: connection.name);
    ref.invalidateSelf();
    ref.invalidate(printerHardwareStatusProvider);
  }

  /// Identifies the connected printer: its Bluetooth address, or the
  /// printer connected last when the connection reports none.
  Future<String?> _printerKey() async {
    final connection = await ref
        .read(bluetoothReceiptPrinterProvider)
        .getConnection();
    if (!connection.connected) return null;
    final address = connection.address;
    if (address != null && address.isNotEmpty) return address;
    return ref.read(printerLogoFormatRepositoryProvider).lastPrinterKey();
  }

  Future<void> disconnect() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() {
      return ref.read(bluetoothReceiptPrinterProvider).disconnect();
    });
    ref.invalidate(printerHardwareStatusProvider);
  }

  /// Prints a sample payment receipt, with the logo in the format saved for
  /// the connected printer, so the test shows what customers will get.
  Future<void> printTest({String? operatorName}) async {
    final logoFormat = await savedLogoFormat() ?? ReceiptLogoFormat.fallback;
    await ref
        .read(bluetoothReceiptPrinterProvider)
        .printTest(operatorName: operatorName, logoFormat: logoFormat);
    ref.invalidateSelf();
    ref.invalidate(printerHardwareStatusProvider);
  }

  Future<void> printReceipt(PosOrder order, {String? operatorName}) async {
    final logoFormat = await savedLogoFormat() ?? ReceiptLogoFormat.fallback;
    await ref
        .read(bluetoothReceiptPrinterProvider)
        .printReceipt(
          order,
          operatorName: operatorName,
          logoFormat: logoFormat,
        );
    ref.invalidateSelf();
  }

  Future<void> printKitchenOrder(PosOrder order) async {
    await ref.read(bluetoothReceiptPrinterProvider).printKitchenOrder(order);
    ref.invalidateSelf();
  }

  Future<void> printCashSummary({
    required CashierSessionSummary summary,
    required List<PosOrder> orders,
    required List<CashMovement> cashMovements,
    CashierSession? session,
    String? operatorName,
  }) async {
    await ref
        .read(bluetoothReceiptPrinterProvider)
        .printCashSummary(
          summary: summary,
          orders: orders,
          cashMovements: cashMovements,
          session: session,
          operatorName: operatorName,
        );
    ref.invalidateSelf();
  }
}
