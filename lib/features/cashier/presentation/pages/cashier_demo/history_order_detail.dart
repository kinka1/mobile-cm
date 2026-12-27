part of '../cashier_demo_page.dart';

class HistoryScreen extends ConsumerWidget {
  const HistoryScreen({super.key, required this.onOpenDetail});

  final ValueChanged<int> onOpenDetail;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final orders = ref.watch(filteredPosOrdersProvider);
    final searching = ref.watch(orderSearchQueryProvider).trim().isNotEmpty;

    return Column(
      children: [
        const _TopBar(title: 'Riwayat Transaksi'),
        const _SegmentedTabs(labels: ['Transaksi', 'Kasbon'], selectedIndex: 0),
        Padding(
          padding: const EdgeInsets.all(24),
          child: _SearchField(
            hint: 'Cari nomor transaksi atau pelanggan',
            onChanged: (query) =>
                ref.read(orderSearchQueryProvider.notifier).set(query),
          ),
        ),
        const _ServerHistoryNotice(padding: EdgeInsets.fromLTRB(24, 0, 24, 16)),
        Expanded(
          child: orders.when(
            data: (items) => _OrderHistoryList(
              orders: items,
              onOpenDetail: onOpenDetail,
              emptyMessage: searching
                  ? 'Transaksi tidak ditemukan.'
                  : 'Belum ada transaksi.',
            ),
            error: (error, _) => _CenteredMessage(
              message: error.toString(),
              onRetry: () => ref.invalidate(posOrdersProvider),
            ),
            loading: () => const Center(child: CircularProgressIndicator()),
          ),
        ),
      ],
    );
  }
}

class _OrderHistoryList extends StatelessWidget {
  const _OrderHistoryList({
    required this.orders,
    required this.onOpenDetail,
    required this.emptyMessage,
  });

  final List<PosOrder> orders;
  final ValueChanged<int> onOpenDetail;
  final String emptyMessage;

  @override
  Widget build(BuildContext context) {
    if (orders.isEmpty) {
      return _CenteredMessage(message: emptyMessage);
    }

    final grouped = _groupOrdersByDate(orders);
    return ListView(
      children: [
        for (final entry in grouped.entries) ...[
          _DateHeader(
            date: entry.key,
            amount: _formatRupiah(
              entry.value.fold<double>(
                0,
                (total, order) => total + order.totalAmount,
              ),
            ),
          ),
          for (final order in entry.value)
            _TransactionTile(
              onTap: () => onOpenDetail(order.id),
              code: order.orderNumber,
              receiptNumber: _temporaryReceiptNumber(order),
              method: _paymentLabel(order.paymentMethod),
              amount: _formatRupiah(order.totalAmount),
              time: _formatTime(order.createdAt),
              syncState: order.syncState,
            ),
        ],
      ],
    );
  }
}

class OrderDetailScreen extends ConsumerWidget {
  const OrderDetailScreen({
    super.key,
    required this.orderId,
    required this.onBack,
  });

  final int? orderId;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = orderId;
    return Column(
      children: [
        _TopBar(title: 'Detail Transaksi', back: true, onBack: onBack),
        Expanded(
          child: id == null
              ? const _CenteredMessage(message: 'Transaksi tidak ditemukan.')
              : ref
                    .watch(posOrderDetailProvider(id))
                    .when(
                      data: (order) => _OrderDetailContent(order: order),
                      error: (error, _) => _CenteredMessage(
                        message: error.toString(),
                        onRetry: () =>
                            ref.invalidate(posOrderDetailProvider(id)),
                      ),
                      loading: () =>
                          const Center(child: CircularProgressIndicator()),
                    ),
        ),
      ],
    );
  }
}

class _OrderDetailContent extends ConsumerWidget {
  const _OrderDetailContent({required this.order});

  final PosOrder order;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final itemSubtotal = order.details.fold<double>(
      0,
      (total, item) => total + item.subtotal,
    );
    final discount = (itemSubtotal - order.totalAmount)
        .clamp(0, itemSubtotal)
        .toDouble();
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
    final receiptNumber = _temporaryReceiptNumber(order);

    return ListView(
      padding: EdgeInsets.zero,
      children: [
        _Section(
          children: [
            _InfoRow(
              label: 'Nomor Transaksi',
              value: order.orderNumber,
              bold: true,
            ),
            if (receiptNumber != null)
              _InfoRow(label: 'Struk', value: receiptNumber),
            _InfoRow(label: 'Tanggal', value: _formatDateTime(order.createdAt)),
            _InfoRow(
              label: 'Metode Pembayaran',
              value: _paymentLabel(order.paymentMethod),
            ),
            _InfoRow(
              label: 'Status Pembayaran',
              value: _statusLabel(order.paymentStatus),
            ),
            _InfoRow(
              label: 'Status Pesanan',
              value: _statusLabel(order.orderStatus),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: printerConnection?.connected == true
                    ? () => _printReceipt(context, ref, order, operatorName)
                    : () => _showBluetoothPrinterDialog(context, ref),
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
          ],
        ),
        _Section(
          title: 'Produk',
          subtitle: 'Daftar produk pada transaksi ini.',
          children: order.details.isEmpty
              ? const [_InfoRow(label: 'Produk', value: 'Tidak ada item')]
              : [
                  for (final item in order.details)
                    _OrderItemSummary(
                      name: item.productName,
                      quantity: item.quantity,
                      subtotal: item.subtotal,
                      notes: item.notes,
                      modifiers: item.modifiers,
                    ),
                ],
        ),
        _Section(
          title: 'Pembayaran',
          children: [
            _InfoRow(label: 'Subtotal', value: _formatRupiah(itemSubtotal)),
            _InfoRow(label: 'Diskon', value: '-${_formatRupiah(discount)}'),
            _InfoRow(
              label: 'Total Bayar',
              value: _formatRupiah(order.totalAmount),
              bold: true,
            ),
          ],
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
}
