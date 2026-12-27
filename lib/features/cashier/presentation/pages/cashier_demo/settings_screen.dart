part of '../cashier_demo_page.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hardware = ref.watch(printerHardwareStatusProvider);
    final connection = ref.watch(printerControllerProvider);
    final devices = ref.watch(pairedBluetoothPrintersProvider);
    final logoFormat = ref.watch(connectedPrinterLogoFormatProvider);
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
                        logoFormat: logoFormat,
                        onCheckLogo: printerConnection?.connected == true
                            ? () => _checkPrinterLogo(context, ref)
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
    final controller = ref.read(printerControllerProvider.notifier);
    await controller.connect(device);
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
    if (state.value?.connected != true || !await controller.needsLogoCheck()) {
      return;
    }
    if (!context.mounted) return;
    final printTest = await _showPrinterLogoOfferDialog(
      context,
      printerName: state.value?.name ?? device.name,
    );
    if (printTest != true || !context.mounted) return;
    await _checkPrinterLogo(context, ref);
  }

  /// Prints the logo test slip, then saves the format the cashier picks.
  Future<void> _checkPrinterLogo(BuildContext context, WidgetRef ref) async {
    final controller = ref.read(printerControllerProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await controller.printLogoTest();
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(error.toString())));
      return;
    }
    messenger.showSnackBar(
      const SnackBar(content: Text('Lembar tes logo dikirim ke printer.')),
    );
    if (!context.mounted) return;
    final format = await _showPrinterLogoChoiceDialog(context);
    if (format == null) return;
    try {
      await controller.saveLogoFormat(format);
      messenger.showSnackBar(
        SnackBar(content: Text('Format logo disimpan: ${format.label}.')),
      );
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(error.toString())));
    }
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
