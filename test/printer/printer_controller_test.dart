import 'package:calon_mantoe/features/cashier/application/printer_providers.dart';
import 'package:calon_mantoe/features/cashier/data/repositories/bluetooth_receipt_printer.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_order.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/printer_connection.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/receipt_logo_format.dart';
import 'package:calon_mantoe/features/cashier/domain/repositories/printer_logo_format_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('receipt uses the format saved for the connected printer', () async {
    final printer = _FakeReceiptPrinter(_connected(address: 'AA'));
    final formats = _MemoryLogoFormatRepository()
      ..formats['AA'] = ReceiptLogoFormat.bitImage8;
    final container = _container(printer, formats);
    await container.read(printerControllerProvider.future);

    await container
        .read(printerControllerProvider.notifier)
        .printReceipt(_order);

    expect(printer.lastLogoFormat, ReceiptLogoFormat.bitImage8);
  });

  test('receipt uses raster for a printer that was never checked', () async {
    final printer = _FakeReceiptPrinter(_connected(address: 'AA'));
    final container = _container(printer, _MemoryLogoFormatRepository());
    await container.read(printerControllerProvider.future);

    await container
        .read(printerControllerProvider.notifier)
        .printReceipt(_order);

    expect(printer.lastLogoFormat, ReceiptLogoFormat.raster);
  });

  test(
    "connection without an address uses the last connected printer's format",
    () async {
      final printer = _FakeReceiptPrinter(_connected(address: null));
      final formats = _MemoryLogoFormatRepository()
        ..formats['AA'] = ReceiptLogoFormat.bitImage24
        ..last = 'AA';
      final container = _container(printer, formats);
      await container.read(printerControllerProvider.future);

      await container
          .read(printerControllerProvider.notifier)
          .printReceipt(_order);

      expect(printer.lastLogoFormat, ReceiptLogoFormat.bitImage24);
    },
  );

  test('test receipt uses the saved format and the given operator', () async {
    final printer = _FakeReceiptPrinter(_connected(address: 'AA'));
    final formats = _MemoryLogoFormatRepository()
      ..formats['AA'] = ReceiptLogoFormat.bitImage24;
    final container = _container(printer, formats);
    await container.read(printerControllerProvider.future);

    await container
        .read(printerControllerProvider.notifier)
        .printTest(operatorName: 'Rina');

    expect(printer.lastTestLogoFormat, ReceiptLogoFormat.bitImage24);
    expect(printer.lastTestOperatorName, 'Rina');
  });

  test('test receipt uses raster for a printer never checked', () async {
    final printer = _FakeReceiptPrinter(_connected(address: 'AA'));
    final container = _container(printer, _MemoryLogoFormatRepository());
    await container.read(printerControllerProvider.future);

    await container.read(printerControllerProvider.notifier).printTest();

    expect(printer.lastTestLogoFormat, ReceiptLogoFormat.raster);
  });

  test('needsLogoCheck is true until a format is saved', () async {
    final printer = _FakeReceiptPrinter(_connected(address: 'AA'));
    final formats = _MemoryLogoFormatRepository();
    final container = _container(printer, formats);
    await container.read(printerControllerProvider.future);
    final controller = container.read(printerControllerProvider.notifier);

    expect(await controller.needsLogoCheck(), isTrue);

    await controller.saveLogoFormat(ReceiptLogoFormat.none);

    expect(formats.formats['AA'], ReceiptLogoFormat.none);
    expect(await controller.needsLogoCheck(), isFalse);
  });

  test('a disconnected printer needs no logo check', () async {
    final printer = _FakeReceiptPrinter(const PrinterConnection.none());
    final container = _container(printer, _MemoryLogoFormatRepository());
    await container.read(printerControllerProvider.future);

    expect(
      await container.read(printerControllerProvider.notifier).needsLogoCheck(),
      isFalse,
    );
  });

  test('connected printer format follows a save', () async {
    final printer = _FakeReceiptPrinter(_connected(address: 'AA'));
    final container = _container(printer, _MemoryLogoFormatRepository());

    expect(
      await container.read(connectedPrinterLogoFormatProvider.future),
      isNull,
    );

    await container
        .read(printerControllerProvider.notifier)
        .saveLogoFormat(ReceiptLogoFormat.bitImage8);

    expect(
      await container.read(connectedPrinterLogoFormatProvider.future),
      ReceiptLogoFormat.bitImage8,
    );
  });

  test('connect remembers the printer as the last one', () async {
    final printer = _FakeReceiptPrinter(const PrinterConnection.none());
    final formats = _MemoryLogoFormatRepository();
    final container = _container(printer, formats);
    await container.read(printerControllerProvider.future);

    await container
        .read(printerControllerProvider.notifier)
        .connect(const PrinterDevice(name: 'RPP02N', address: 'CC'));

    expect(formats.last, 'CC');
  });

  test('printLogoTest passes the printer name', () async {
    final printer = _FakeReceiptPrinter(
      _connected(address: 'AA', name: 'RPP02N'),
    );
    final container = _container(printer, _MemoryLogoFormatRepository());
    await container.read(printerControllerProvider.future);

    await container.read(printerControllerProvider.notifier).printLogoTest();

    expect(printer.logoTestPrinterNames, ['RPP02N']);
  });
}

const _order = PosOrder(
  id: 1,
  orderNumber: 'ORD-1',
  subtotal: 20000,
  discount: 0,
  totalAmount: 20000,
  paymentMethod: 'cash',
  paymentStatus: 'paid',
  orderStatus: 'preparing',
  details: [],
);

PrinterConnection _connected({required String? address, String? name}) {
  return PrinterConnection(
    type: PrinterConnectionType.bluetooth,
    connected: true,
    adapter: PrinterAdapterType.nativeInsecure,
    name: name ?? 'Printer Test',
    address: address,
  );
}

ProviderContainer _container(
  _FakeReceiptPrinter printer,
  _MemoryLogoFormatRepository formats,
) {
  final container = ProviderContainer(
    overrides: [
      bluetoothReceiptPrinterProvider.overrideWithValue(printer),
      printerLogoFormatRepositoryProvider.overrideWithValue(formats),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

class _FakeReceiptPrinter implements BluetoothReceiptPrinter {
  _FakeReceiptPrinter(this.connection);

  PrinterConnection connection;
  ReceiptLogoFormat? lastLogoFormat;
  ReceiptLogoFormat? lastTestLogoFormat;
  String? lastTestOperatorName;
  final logoTestPrinterNames = <String?>[];

  @override
  Future<PrinterConnection> getConnection() async => connection;

  @override
  Future<PrinterConnection> connect(PrinterDevice device) async {
    return connection = PrinterConnection(
      type: PrinterConnectionType.bluetooth,
      connected: true,
      adapter: PrinterAdapterType.nativeInsecure,
      name: device.name,
      address: device.address,
    );
  }

  @override
  Future<PrinterHardwareStatus> getHardwareStatus() async {
    return const PrinterHardwareStatus(
      bluetoothEnabled: true,
      permissionGranted: true,
      connected: true,
    );
  }

  @override
  Future<void> printReceipt(
    PosOrder order, {
    String? operatorName,
    ReceiptLogoFormat logoFormat = ReceiptLogoFormat.fallback,
  }) async {
    lastLogoFormat = logoFormat;
  }

  @override
  Future<void> printTest({
    String? operatorName,
    ReceiptLogoFormat logoFormat = ReceiptLogoFormat.fallback,
  }) async {
    lastTestLogoFormat = logoFormat;
    lastTestOperatorName = operatorName;
  }

  @override
  Future<void> printLogoTest({String? printerName}) async {
    logoTestPrinterNames.add(printerName);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MemoryLogoFormatRepository implements PrinterLogoFormatRepository {
  final formats = <String, ReceiptLogoFormat>{};
  String? last;

  @override
  Future<ReceiptLogoFormat?> formatFor(String printerKey) async {
    return formats[printerKey];
  }

  @override
  Future<void> saveFormat(String printerKey, ReceiptLogoFormat format) async {
    formats[printerKey] = format;
  }

  @override
  Future<String?> lastPrinterKey() async => last;

  @override
  Future<void> saveLastPrinterKey(String printerKey) async {
    last = printerKey;
  }
}
