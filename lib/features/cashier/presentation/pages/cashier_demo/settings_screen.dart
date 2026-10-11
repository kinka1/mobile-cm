part of '../cashier_demo_page.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hardware = ref.watch(printerHardwareStatusProvider);
    final connection = ref.watch(printerControllerProvider);
    final devices = ref.watch(pairedBluetoothPrintersProvider);
    final printerConnection = connection.when(
      data: (connection) => connection,
      error: (_, _) => null,
      loading: () => null,
    );

    return Column(
      children: [
        _SettingsTopBar(onRefresh: () => _refreshPrinter(ref)),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 860),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _PrinterStatusCard(
                        hardware: hardware,
                        connection: printerConnection,
                        loading: connection.isLoading,
                        onDisconnect: printerConnection?.connected == true
                            ? () => _disconnectPrinter(context, ref)
                            : null,
                        onSimpleTestPrint: printerConnection?.connected == true
                            ? () => _simpleTestPrint(context, ref)
                            : null,
                        onTestPrint: printerConnection?.connected == true
                            ? () => _testPrint(context, ref)
                            : null,
                      ),
                      const SizedBox(height: 18),
                      _PrinterDeviceCard(
                        devices: devices,
                        connectionLoading: connection.isLoading,
                        connectedAddress: printerConnection?.address,
                        onRefresh: () => _refreshPrinter(ref),
                        onConnect: (device) =>
                            _connectPrinter(context, ref, device),
                      ),
                      const SizedBox(height: 18),
                      const _PrinterHelpCard(),
                      const SizedBox(height: 18),
                      const _SyncSettingsCard(),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _refreshPrinter(WidgetRef ref) {
    ref.invalidate(printerHardwareStatusProvider);
    ref.invalidate(printerControllerProvider);
    ref.invalidate(pairedBluetoothPrintersProvider);
  }

  Future<void> _connectPrinter(
    BuildContext context,
    WidgetRef ref,
    PrinterDevice device,
  ) async {
    await ref.read(printerControllerProvider.notifier).connect(device);
    final state = ref.read(printerControllerProvider);
    if (!context.mounted) return;
    state.whenOrNull(
      data: (connection) {
        final message = connection.connected
            ? 'Printer ${connection.name ?? device.name} terhubung.'
            : 'Printer gagal terhubung.';
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(message)));
      },
      error: (error, _) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.toString())));
      },
    );
  }

  Future<void> _disconnectPrinter(BuildContext context, WidgetRef ref) async {
    await ref.read(printerControllerProvider.notifier).disconnect();
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Printer diputuskan.')));
  }

  Future<void> _testPrint(BuildContext context, WidgetRef ref) async {
    try {
      await ref.read(printerControllerProvider.notifier).printTest();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Test print dikirim ke printer.')),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  Future<void> _simpleTestPrint(BuildContext context, WidgetRef ref) async {
    try {
      await ref.read(printerControllerProvider.notifier).printSimpleTest();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Test simple dikirim ke printer.')),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }
}
