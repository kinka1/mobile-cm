import 'package:calon_mantoe/features/cashier/data/repositories/bluetooth_receipt_printer.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/printer_connection.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const permissions = MethodChannel('calon_mantoe/bluetooth_permissions');
  const native = MethodChannel('calon_mantoe/native_bluetooth_printer');
  // bluetooth_classic opens its socket on Android's main thread, so a
  // printer that does not answer freezes the app until Android closes it.
  const classic = MethodChannel('com.matteogassend/bluetooth_classic');
  const device = PrinterDevice(name: 'RPP02', address: 'AA:BB:CC:DD:EE:FF');

  late List<String> classicCalls;
  late List<String> thermalConnects;
  Map<String, Object?>? nativeAnswer;

  setUp(() {
    classicCalls = [];
    thermalConnects = [];
    nativeAnswer = null;
    messenger.setMockMethodCallHandler(permissions, (call) async => true);
    messenger.setMockMethodCallHandler(native, (call) async {
      switch (call.method) {
        case 'connect':
          final answer = nativeAnswer;
          if (answer == null) {
            throw PlatformException(code: 'connect_failed');
          }
          return answer;
        case 'status':
          return {'connected': false};
      }
      return null;
    });
    messenger.setMockMethodCallHandler(classic, (call) async {
      classicCalls.add(call.method);
      if (call.method == 'connect') {
        throw PlatformException(code: 'connection_failed');
      }
      return true;
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(permissions, null);
    messenger.setMockMethodCallHandler(native, null);
    messenger.setMockMethodCallHandler(classic, null);
  });

  BluetoothReceiptPrinter printer() => BluetoothReceiptPrinter(
    connectThermal: (address) async {
      thermalConnects.add(address);
      return false;
    },
  );

  test('a printer that does not answer fails with a clear message', () async {
    await expectLater(
      printer().connect(device),
      throwsA(
        isA<ReceiptPrinterException>().having(
          (error) => error.message,
          'message',
          startsWith('Printer tidak dapat dihubungkan.'),
        ),
      ),
    );

    expect(classicCalls, isEmpty);
    expect(thermalConnects, [device.address]);
  });

  test('a printer that answers is connected through the app socket', () async {
    nativeAnswer = {
      'connected': true,
      'name': 'RPP02',
      'address': device.address,
      'mode': 'native_secure',
    };

    final connection = await printer().connect(device);

    expect(connection.connected, isTrue);
    expect(connection.adapter, PrinterAdapterType.nativeSecure);
    expect(classicCalls, isEmpty);
    expect(thermalConnects, isEmpty);
  });
}
