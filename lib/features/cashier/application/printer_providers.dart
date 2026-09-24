import 'package:calon_mantoe/features/cashier/data/repositories/bluetooth_receipt_printer.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cash_movement.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cashier_session.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cashier_session_summary.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_order.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/printer_connection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final bluetoothReceiptPrinterProvider = Provider<BluetoothReceiptPrinter>((
  ref,
) {
  return BluetoothReceiptPrinter();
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
  }

  Future<void> disconnect() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() {
      return ref.read(bluetoothReceiptPrinterProvider).disconnect();
    });
    ref.invalidate(printerHardwareStatusProvider);
  }

  Future<void> printTest() async {
    await ref.read(bluetoothReceiptPrinterProvider).printTest();
    ref.invalidateSelf();
    ref.invalidate(printerHardwareStatusProvider);
  }

  Future<void> printSimpleTest() async {
    await ref.read(bluetoothReceiptPrinterProvider).printSimpleTest();
    ref.invalidateSelf();
    ref.invalidate(printerHardwareStatusProvider);
  }

  Future<void> printReceipt(PosOrder order, {String? operatorName}) async {
    await ref
        .read(bluetoothReceiptPrinterProvider)
        .printReceipt(order, operatorName: operatorName);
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
