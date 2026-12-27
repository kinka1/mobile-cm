import 'package:bluetooth_classic/bluetooth_classic.dart';
import 'package:calon_mantoe/core/debug/app_logger.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cash_movement.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cashier_session.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cashier_session_summary.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_modifier.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_order.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/printer_connection.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/receipt_logo_format.dart';
import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';

part 'bluetooth_receipt_printer/receipt_bytes.dart';

class BluetoothReceiptPrinter {
  BluetoothReceiptPrinter({
    BluetoothClassic? bluetoothClassic,
    Future<bool> Function(String address)? connectThermal,
  }) : _classic = bluetoothClassic ?? BluetoothClassic(),
       _connectThermal = connectThermal ?? _thermalConnect;

  static Future<bool> _thermalConnect(String address) =>
      PrintBluetoothThermal.connect(macPrinterAddress: address);

  static const _permissionChannel = MethodChannel(
    'calon_mantoe/bluetooth_permissions',
  );
  static const _nativePrinterChannel = MethodChannel(
    'calon_mantoe/native_bluetooth_printer',
  );
  static const _writeChunkSize = 128;
  static const _writeChunkDelay = Duration(milliseconds: 120);
  static const _writeRetryDelay = Duration(milliseconds: 180);
  static const _writeMaxAttempts = 3;

  final BluetoothClassic _classic;

  /// Opens the print_bluetooth_thermal socket (off Android's main thread).
  final Future<bool> Function(String address) _connectThermal;
  PrinterConnection _connection = const PrinterConnection.none();

  Future<PrinterHardwareStatus> getHardwareStatus() async {
    final bluetoothEnabled = await PrintBluetoothThermal.bluetoothEnabled;
    final permissionGranted =
        await PrintBluetoothThermal.isPermissionBluetoothGranted;
    final nativeStatus = await _nativeStatus();
    final connected =
        nativeStatus.connected ||
        _connection.connected ||
        await PrintBluetoothThermal.connectionStatus;
    return PrinterHardwareStatus(
      bluetoothEnabled: bluetoothEnabled,
      permissionGranted: permissionGranted,
      connected: connected,
    );
  }

  Future<PrinterConnection> getConnection() async {
    if (_connection.connected) return _connection;

    final nativeStatus = await _nativeStatus();
    if (nativeStatus.connected) {
      _connection = nativeStatus;
      return _connection;
    }

    final thermalConnected = await PrintBluetoothThermal.connectionStatus;
    if (!thermalConnected) return const PrinterConnection.none();

    return const PrinterConnection(
      type: PrinterConnectionType.bluetooth,
      connected: true,
      adapter: PrinterAdapterType.printBluetoothThermal,
    );
  }

  Future<List<PrinterDevice>> getPairedDevices() async {
    await _ensureBluetoothReady();
    await _classic.initPermissions();

    final devicesByAddress = <String, PrinterDevice>{};
    final nativeDevices = await _nativePairedDevices();
    for (final device in nativeDevices) {
      devicesByAddress[device.address] = device;
    }

    final classicDevices = await _classic.getPairedDevices();
    for (final device in classicDevices) {
      devicesByAddress[device.address] = PrinterDevice(
        name: device.name ?? device.address,
        address: device.address,
      );
    }

    final thermalDevices = await PrintBluetoothThermal.pairedBluetooths;
    for (final device in thermalDevices) {
      devicesByAddress.putIfAbsent(
        device.macAdress,
        () => PrinterDevice(name: device.name, address: device.macAdress),
      );
    }

    return devicesByAddress.values.toList(growable: false);
  }

  /// Tries the app's own socket (three modes, off Android's main thread),
  /// then print_bluetooth_thermal. bluetooth_classic is not tried: it opens
  /// the same socket as the secure mode but on the main thread, so a printer
  /// that does not answer froze the app until Android closed it.
  Future<PrinterConnection> connect(PrinterDevice device) async {
    await _ensureBluetoothReady();
    await _safeDisconnectCurrent();

    final nativeConnection = await _tryNativeConnect(device.address);
    if (nativeConnection.connected) {
      _connection = PrinterConnection(
        type: PrinterConnectionType.bluetooth,
        connected: true,
        adapter: nativeConnection.adapter,
        name: nativeConnection.name ?? device.name,
        address: nativeConnection.address ?? device.address,
      );
      return _connection;
    }

    final thermalConnected = await _connectThermal(device.address);
    if (thermalConnected) {
      _connection = PrinterConnection(
        type: PrinterConnectionType.bluetooth,
        connected: true,
        adapter: PrinterAdapterType.printBluetoothThermal,
        name: device.name,
        address: device.address,
      );
      return _connection;
    }

    _connection = const PrinterConnection.none();
    throw const ReceiptPrinterException(
      'Printer tidak dapat dihubungkan. Pastikan printer menyala, dekat dengan '
      'tablet, dan tidak sedang tersambung ke perangkat lain.',
    );
  }

  Future<PrinterConnection> disconnect() async {
    await _safeDisconnectCurrent();
    _connection = const PrinterConnection.none();
    return _connection;
  }

  Future<void> _safeDisconnectCurrent() async {
    if (_connection.adapter == PrinterAdapterType.nativeInsecure ||
        _connection.adapter == PrinterAdapterType.nativeSecure ||
        _connection.adapter == PrinterAdapterType.nativeChannelOne) {
      try {
        await _nativePrinterChannel.invokeMethod<Object?>('disconnect');
      } on PlatformException {
        // Native socket may already be closed by the printer or Android stack.
      }
    }
    if (_connection.adapter == PrinterAdapterType.bluetoothClassic) {
      try {
        await _classic.disconnect();
      } on PlatformException {
        // bluetooth_classic throws when disconnect is called without a socket.
      }
    }
    await PrintBluetoothThermal.disconnect;
    _connection = const PrinterConnection.none();
  }

  /// Prints a sample payment receipt (see [sampleReceiptBytes]).
  Future<void> printTest({
    String? operatorName,
    ReceiptLogoFormat logoFormat = ReceiptLogoFormat.fallback,
  }) async {
    final profile = await CapabilityProfile.load();
    final generator = Generator(PaperSize.mm58, profile);
    final bytes = await sampleReceiptBytes(
      generator,
      operatorName: operatorName,
      logoFormat: logoFormat,
      printedAt: DateTime.now(),
    );

    await _writeBytes(
      bytes,
      failureMessage: 'Gagal mengirim struk tes ke printer.',
    );
  }

  Future<void> printReceipt(
    PosOrder order, {
    String? operatorName,
    ReceiptLogoFormat logoFormat = ReceiptLogoFormat.fallback,
  }) async {
    final profile = await CapabilityProfile.load();
    final generator = Generator(PaperSize.mm58, profile);
    final bytes = await _buildPaymentReceiptBytes(
      generator,
      order,
      operatorName: operatorName,
      logoFormat: logoFormat,
    );

    await _writeBytes(
      bytes,
      failureMessage: 'Gagal mengirim struk ke printer.',
    );
  }

  /// Prints the receipt logo in every testable format, numbered, so the
  /// cashier can pick the one this printer prints cleanly.
  Future<void> printLogoTest({String? printerName}) async {
    final logo = await _loadReceiptLogo();
    if (logo == null) {
      throw const ReceiptPrinterException('Logo struk tidak terbaca.');
    }
    final profile = await CapabilityProfile.load();
    final generator = Generator(PaperSize.mm58, profile);
    final bytes = logoTestBytes(generator, logo, printerName: printerName);

    await _writeBytes(
      bytes,
      failureMessage: 'Gagal mengirim lembar tes logo ke printer.',
    );
  }

  Future<void> printKitchenOrder(PosOrder order) async {
    final profile = await CapabilityProfile.load();
    final generator = Generator(PaperSize.mm58, profile);
    final bytes = _buildKitchenOrderBytes(generator, order);

    await _writeBytes(
      bytes,
      failureMessage: 'Gagal mengirim pesanan ke printer.',
    );
  }

  Future<void> printCashSummary({
    required CashierSessionSummary summary,
    required List<PosOrder> orders,
    required List<CashMovement> cashMovements,
    CashierSession? session,
    String? operatorName,
  }) async {
    final profile = await CapabilityProfile.load();
    final generator = Generator(PaperSize.mm58, profile);
    final bytes = _buildCashSummaryBytes(
      generator,
      summary: summary,
      orders: orders,
      cashMovements: cashMovements,
      session: session,
      operatorName: operatorName,
    );

    await _writeBytes(
      bytes,
      failureMessage: 'Gagal mengirim struk detail kas ke printer.',
    );
  }

  Future<void> _writeBytes(
    List<int> bytes, {
    required String failureMessage,
  }) async {
    final connection = await getConnection();
    if (!connection.connected) {
      throw const ReceiptPrinterException('Printer Bluetooth belum terhubung.');
    }

    final chunks = _byteChunks(bytes, _writeChunkSize);
    final writeContext = _PrinterWriteContext(
      connection: connection,
      totalBytes: bytes.length,
      totalChunks: chunks.length,
    );
    AppLogger.info('PRINTER', writeContext.startLogMessage);

    for (var index = 0; index < chunks.length; index++) {
      final success = await _writeByteChunkWithRetry(
        writeContext,
        chunks[index],
        index: index,
      );
      if (!success) {
        AppLogger.error(
          'PRINTER',
          writeContext.failedChunkLogMessage(index, _writeMaxAttempts),
        );
        await _safeDisconnectCurrent();
        throw ReceiptPrinterException(
          writeContext.failureMessage(failureMessage, index),
        );
      }
      if (index < chunks.length - 1) {
        await Future<void>.delayed(_writeChunkDelay);
      }
    }
  }

  Future<bool> _writeByteChunkWithRetry(
    _PrinterWriteContext writeContext,
    List<int> chunk, {
    required int index,
  }) async {
    for (var attempt = 1; attempt <= _writeMaxAttempts; attempt++) {
      final success = await _writeByteChunk(writeContext.adapter, chunk);
      if (success) return true;

      AppLogger.error(
        'PRINTER',
        writeContext.failedAttemptLogMessage(
          index: index,
          attempt: attempt,
          maxAttempts: _writeMaxAttempts,
          chunkBytes: chunk.length,
        ),
      );
      if (attempt < _writeMaxAttempts) {
        await Future<void>.delayed(_writeRetryDelay);
      }
    }
    return false;
  }

  Future<bool> _writeByteChunk(PrinterAdapterType adapter, List<int> chunk) {
    return switch (adapter) {
      PrinterAdapterType.nativeInsecure ||
      PrinterAdapterType.nativeSecure ||
      PrinterAdapterType.nativeChannelOne => _nativeWriteBytes(chunk),
      PrinterAdapterType.bluetoothClassic => _classic.writeBytes(
        Uint8List.fromList(chunk),
      ),
      PrinterAdapterType.printBluetoothThermal =>
        PrintBluetoothThermal.writeBytes(chunk),
      PrinterAdapterType.none => Future<bool>.value(false),
    };
  }

  List<List<int>> _byteChunks(List<int> bytes, int chunkSize) {
    if (bytes.isEmpty) return const [];
    final chunks = <List<int>>[];
    for (var start = 0; start < bytes.length; start += chunkSize) {
      final end = (start + chunkSize).clamp(0, bytes.length);
      chunks.add(bytes.sublist(start, end));
    }
    return chunks;
  }

  Future<List<PrinterDevice>> _nativePairedDevices() async {
    try {
      final items = await _nativePrinterChannel.invokeListMethod<Object?>(
        'pairedDevices',
      );
      if (items == null) return const [];
      return items
          .whereType<Map>()
          .map((item) {
            final address = item['address']?.toString() ?? '-';
            return PrinterDevice(
              name: item['name']?.toString() ?? address,
              address: address,
            );
          })
          .toList(growable: false);
    } on PlatformException {
      return const [];
    }
  }

  Future<PrinterConnection> _tryNativeConnect(String address) async {
    try {
      final response = await _nativePrinterChannel
          .invokeMapMethod<String, Object?>('connect', {'address': address});
      return _connectionFromNativeStatus(response);
    } on PlatformException {
      return const PrinterConnection.none();
    }
  }

  Future<PrinterConnection> _nativeStatus() async {
    try {
      final response = await _nativePrinterChannel
          .invokeMapMethod<String, Object?>('status');
      return _connectionFromNativeStatus(response);
    } on PlatformException {
      return const PrinterConnection.none();
    }
  }

  PrinterConnection _connectionFromNativeStatus(
    Map<String, Object?>? response,
  ) {
    if (response == null || response['connected'] != true) {
      return const PrinterConnection.none();
    }
    return PrinterConnection(
      type: PrinterConnectionType.bluetooth,
      connected: true,
      adapter: _adapterFromNativeMode(response['mode']?.toString()),
      name: response['name']?.toString(),
      address: response['address']?.toString(),
    );
  }

  PrinterAdapterType _adapterFromNativeMode(String? mode) {
    return switch (mode) {
      'native_secure' => PrinterAdapterType.nativeSecure,
      'native_channel_1' => PrinterAdapterType.nativeChannelOne,
      _ => PrinterAdapterType.nativeInsecure,
    };
  }

  Future<bool> _nativeWriteBytes(List<int> bytes) async {
    try {
      final success = await _nativePrinterChannel.invokeMethod<bool>(
        'writeBytes',
        Uint8List.fromList(bytes),
      );
      return success == true;
    } on PlatformException {
      return false;
    }
  }

  Future<void> _ensureBluetoothReady() async {
    final enabled = await PrintBluetoothThermal.bluetoothEnabled;
    if (!enabled) {
      throw const ReceiptPrinterException(
        'Bluetooth belum aktif. Aktifkan Bluetooth perangkat terlebih dahulu.',
      );
    }

    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;

    final granted = await _permissionChannel.invokeMethod<bool>(
      'requestBluetooth',
    );
    if (granted != true) {
      throw const ReceiptPrinterException(
        'Izin Bluetooth diperlukan untuk menghubungkan printer.',
      );
    }
  }
}

class ReceiptPrinterException implements Exception {
  const ReceiptPrinterException(this.message);

  final String message;

  @override
  String toString() => message;
}

class _PrinterWriteContext {
  const _PrinterWriteContext({
    required this.connection,
    required this.totalBytes,
    required this.totalChunks,
  });

  final PrinterConnection connection;
  final int totalBytes;
  final int totalChunks;

  PrinterAdapterType get adapter => connection.adapter;

  String get startLogMessage {
    return 'write bytes length=$totalBytes chunks=$totalChunks adapter=${adapter.name} printer=$printerName address=$printerAddress';
  }

  String failedChunkLogMessage(int index, int maxAttempts) {
    return 'write chunk failed after $maxAttempts attempts index=${index + 1}/$totalChunks adapter=${adapter.name} printer=$printerName address=$printerAddress';
  }

  String failedAttemptLogMessage({
    required int index,
    required int attempt,
    required int maxAttempts,
    required int chunkBytes,
  }) {
    return 'write chunk attempt failed attempt=$attempt/$maxAttempts index=${index + 1}/$totalChunks adapter=${adapter.name} chunkBytes=$chunkBytes';
  }

  String failureMessage(String baseMessage, int index) {
    return '$baseMessage Gagal pada bagian ${index + 1}/$totalChunks. Hubungkan ulang printer lalu coba lagi.';
  }

  String get printerName => connection.name ?? '-';

  String get printerAddress => connection.address ?? '-';
}
