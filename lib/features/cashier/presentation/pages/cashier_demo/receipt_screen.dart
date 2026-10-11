part of '../cashier_demo_page.dart';

class ReceiptScreen extends ConsumerWidget {
  const ReceiptScreen({super.key, required this.order, required this.onDone});

  final PosOrder? order;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final item = order;
    final operatorName = ref
        .watch(authControllerProvider)
        .when(
          data: (auth) => auth.user?.name ?? '-',
          error: (_, _) => '-',
          loading: () => '-',
        );
    final printer = ref.watch(printerControllerProvider);
    final printerConnection = printer.when(
      data: (connection) => connection,
      error: (_, _) => null,
      loading: () => null,
    );
    return Column(
      children: [
        _ReceiptTopBar(
          onBack: onDone,
          connection: printerConnection,
          loading: printer.isLoading,
          onConnect: () => _showBluetoothPrinterDialog(context, ref),
        ),
        Expanded(
          child: item == null
              ? const _CenteredMessage(message: 'Data struk tidak ditemukan.')
              : ListView(
                  padding: const EdgeInsets.all(24),
                  children: [
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 520),
                        child: _ReceiptCard(
                          order: item,
                          operatorName: operatorName,
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 520),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            OutlinedButton(
                              onPressed: onDone,
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.all(16),
                              ),
                              child: const Text('Kembali ke Transaksi'),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: FilledButton.icon(
                                    onPressed:
                                        printerConnection?.connected == true
                                        ? () => _printReceipt(
                                            context,
                                            ref,
                                            item,
                                            operatorName,
                                          )
                                        : () => _showBluetoothPrinterDialog(
                                            context,
                                            ref,
                                          ),
                                    icon: const Icon(Icons.print_outlined),
                                    label: Text(
                                      printerConnection?.connected == true
                                          ? 'Cetak Struk'
                                          : 'Hubungkan Printer',
                                    ),
                                    style: FilledButton.styleFrom(
                                      backgroundColor: AppColors.red,
                                      padding: const EdgeInsets.all(16),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: FilledButton.icon(
                                    onPressed:
                                        printerConnection?.connected == true
                                        ? () => _printKitchenOrder(
                                            context,
                                            ref,
                                            item,
                                          )
                                        : () => _showBluetoothPrinterDialog(
                                            context,
                                            ref,
                                          ),
                                    icon: const Icon(Icons.restaurant_outlined),
                                    label: Text(
                                      printerConnection?.connected == true
                                          ? 'Cetak Pesanan'
                                          : 'Hubungkan Printer',
                                    ),
                                    style: FilledButton.styleFrom(
                                      backgroundColor: AppColors.ink,
                                      padding: const EdgeInsets.all(16),
                                    ),
                                  ),
                                ),
                              ],
                            ),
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

  Future<void> _printReceipt(
    BuildContext context,
    WidgetRef ref,
    PosOrder order,
    String operatorName,
  ) async {
    try {
      await ref
          .read(printerControllerProvider.notifier)
          .printReceipt(order, operatorName: operatorName);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Struk ${order.orderNumber} dikirim ke printer'),
        ),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  Future<void> _printKitchenOrder(
    BuildContext context,
    WidgetRef ref,
    PosOrder order,
  ) async {
    try {
      await ref
          .read(printerControllerProvider.notifier)
          .printKitchenOrder(order);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Pesanan ${order.orderNumber} dikirim ke dapur'),
        ),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  Future<void> _showBluetoothPrinterDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    ref.invalidate(pairedBluetoothPrintersProvider);
    await showDialog<void>(
      context: context,
      builder: (context) => const _BluetoothPrinterDialog(),
    );
  }
}

class _ReceiptTopBar extends StatelessWidget {
  const _ReceiptTopBar({
    required this.onBack,
    required this.connection,
    required this.loading,
    required this.onConnect,
  });

  final VoidCallback onBack;
  final PrinterConnection? connection;
  final bool loading;
  final VoidCallback onConnect;

  @override
  Widget build(BuildContext context) {
    final connected = connection?.connected == true;
    return SafeArea(
      bottom: false,
      child: Container(
        height: 72,
        padding: const EdgeInsets.symmetric(horizontal: 22),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.line)),
        ),
        child: Row(
          children: [
            IconButton(onPressed: onBack, icon: const Icon(Icons.arrow_back)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Struk Pembayaran',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _Styles.title,
              ),
            ),
            // Twice the share of the title and the pill, so the status words
            // fit on a 1024 px tablet with the sidebar open. A quarter of a
            // 320 px phone bar still holds the pill's icon and padding.
            const Flexible(
              flex: 2,
              child: Align(
                alignment: Alignment.centerRight,
                child: SyncStatusIndicator(),
              ),
            ),
            Flexible(
              child: InkWell(
                onTap: onConnect,
                borderRadius: BorderRadius.circular(999),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: connected
                        ? AppColors.green.withValues(alpha: .1)
                        : AppColors.surface,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: connected ? AppColors.green : AppColors.line,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (loading)
                        const SizedBox.square(
                          dimension: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      else
                        Icon(
                          connected
                              ? Icons.bluetooth_connected
                              : Icons.bluetooth_disabled,
                          size: 16,
                          color: connected ? AppColors.green : AppColors.muted,
                        ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          loading
                              ? 'Memeriksa Printer'
                              : connection?.statusLabel ?? 'Belum Terhubung',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: connected ? AppColors.green : AppColors.ink,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> _showBluetoothPrinterDialog(
  BuildContext context,
  WidgetRef ref,
) async {
  ref.invalidate(pairedBluetoothPrintersProvider);
  await showDialog<void>(
    context: context,
    builder: (context) => const _BluetoothPrinterDialog(),
  );
}

class _BluetoothPrinterDialog extends ConsumerWidget {
  const _BluetoothPrinterDialog();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final devices = ref.watch(pairedBluetoothPrintersProvider);
    final connection = ref.watch(printerControllerProvider);
    return Dialog(
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text('Printer Bluetooth', style: _Styles.title),
                  const Spacer(),
                  IconButton(
                    onPressed: () =>
                        ref.invalidate(pairedBluetoothPrintersProvider),
                    icon: const Icon(Icons.refresh),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'Pilih printer Bluetooth yang sudah dipasangkan di perangkat.',
                style: TextStyle(
                  color: AppColors.muted,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 18),
              devices.when(
                data: (items) {
                  if (items.isEmpty) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(vertical: 20),
                      child: Text(
                        'Tidak ada printer terpasang. Pair printer dari pengaturan Bluetooth perangkat terlebih dahulu.',
                        style: TextStyle(
                          color: AppColors.ink,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    );
                  }
                  return Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: items.length,
                      separatorBuilder: (_, _) =>
                          const Divider(color: AppColors.line),
                      itemBuilder: (context, index) {
                        final item = items[index];
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.print_outlined),
                          title: Text(item.name, style: _Styles.heading),
                          subtitle: Text(item.address),
                          trailing: connection.isLoading
                              ? const SizedBox.square(
                                  dimension: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.chevron_right),
                          onTap: connection.isLoading
                              ? null
                              : () async {
                                  await ref
                                      .read(printerControllerProvider.notifier)
                                      .connect(item);
                                  if (context.mounted) {
                                    Navigator.of(context).pop();
                                  }
                                },
                        );
                      },
                    ),
                  );
                },
                error: (error, _) => Text(
                  error.toString(),
                  style: const TextStyle(
                    color: AppColors.red,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                loading: () => const Padding(
                  padding: EdgeInsets.symmetric(vertical: 28),
                  child: Center(child: CircularProgressIndicator()),
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Tutup'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
