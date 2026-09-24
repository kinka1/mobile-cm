enum PrinterConnectionType { none, bluetooth }

enum PrinterAdapterType {
  none,
  nativeInsecure,
  nativeSecure,
  nativeChannelOne,
  bluetoothClassic,
  printBluetoothThermal,
}

class PrinterConnection {
  const PrinterConnection({
    required this.type,
    required this.connected,
    this.adapter = PrinterAdapterType.none,
    this.name,
    this.address,
  });

  const PrinterConnection.none()
    : type = PrinterConnectionType.none,
      connected = false,
      adapter = PrinterAdapterType.none,
      name = null,
      address = null;

  final PrinterConnectionType type;
  final bool connected;
  final PrinterAdapterType adapter;
  final String? name;
  final String? address;

  String get statusLabel {
    if (!connected) return 'Belum Terhubung';
    return switch (adapter) {
      PrinterAdapterType.nativeInsecure => 'Terhubung Native Insecure',
      PrinterAdapterType.nativeSecure => 'Terhubung Native Secure',
      PrinterAdapterType.nativeChannelOne => 'Terhubung Native Channel 1',
      PrinterAdapterType.bluetoothClassic => 'Terhubung Bluetooth Classic',
      PrinterAdapterType.printBluetoothThermal => 'Terhubung Thermal Plugin',
      PrinterAdapterType.none => switch (type) {
        PrinterConnectionType.bluetooth => 'Terhubung Bluetooth',
        PrinterConnectionType.none => 'Belum Terhubung',
      },
    };
  }
}

class PrinterDevice {
  const PrinterDevice({required this.name, required this.address});

  final String name;
  final String address;
}

class PrinterHardwareStatus {
  const PrinterHardwareStatus({
    required this.bluetoothEnabled,
    required this.permissionGranted,
    required this.connected,
  });

  final bool bluetoothEnabled;
  final bool permissionGranted;
  final bool connected;
}
