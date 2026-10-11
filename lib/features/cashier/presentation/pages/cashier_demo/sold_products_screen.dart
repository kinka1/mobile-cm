part of '../cashier_demo_page.dart';

class SoldProductsScreen extends ConsumerWidget {
  const SoldProductsScreen({
    super.key,
    required this.sessionId,
    required this.onBack,
  });

  final int? sessionId;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentSession = ref
        .watch(currentCashierSessionProvider)
        .when(
          data: (session) => session,
          error: (_, _) => null,
          loading: () => null,
        );
    final effectiveSessionId = sessionId ?? currentSession?.id;
    return Column(
      children: [
        _TopBar(
          title: 'Produk Terjual',
          back: true,
          action: 'Cetak',
          onBack: onBack,
        ),
        Expanded(
          child: effectiveSessionId == null
              ? const _CenteredMessage(message: 'Sesi kasir tidak ditemukan.')
              : ref
                    .watch(cashierSessionOrdersProvider(effectiveSessionId))
                    .when(
                      data: (orders) => Container(
                        padding: const EdgeInsets.all(24),
                        child: _SoldProductsList(orders: orders),
                      ),
                      error: (error, _) => _CenteredMessage(
                        message: error.toString(),
                        onRetry: () => ref.invalidate(
                          cashierSessionOrdersProvider(effectiveSessionId),
                        ),
                      ),
                      loading: () =>
                          const Center(child: CircularProgressIndicator()),
                    ),
        ),
      ],
    );
  }
}

class _CashSessionHistoryList extends StatelessWidget {
  const _CashSessionHistoryList({
    required this.sessions,
    required this.onOpenDetail,
  });

  final List<CashierSession> sessions;
  final ValueChanged<int> onOpenDetail;

  @override
  Widget build(BuildContext context) {
    if (sessions.isEmpty) {
      return const _CenteredMessage(message: 'Belum ada riwayat sesi kasir.');
    }

    final grouped = _groupSessionsByDate(sessions);
    return Column(
      children: [
        for (final entry in grouped.entries) ...[
          _DateHeader(date: entry.key),
          for (final session in entry.value)
            _CashHistoryTile(
              name: _cashierName(
                employeeName: session.employeeName,
                fallbackName: null,
                employeeId: session.employeeId,
              ),
              status: _sessionStatusLabel(session.status),
              time: _formatTime(session.openedAt),
              syncState: session.syncState,
              onTap: () => onOpenDetail(session.id),
            ),
        ],
      ],
    );
  }
}

class _CashDetailContent extends StatelessWidget {
  const _CashDetailContent({
    required this.summary,
    required this.orders,
    required this.cashMovements,
    required this.operatorName,
    required this.onOpenSoldProducts,
    this.session,
  });

  final CashierSessionSummary summary;
  final CashierSession? session;
  final List<PosOrder> orders;
  final List<CashMovement> cashMovements;
  final String operatorName;
  final VoidCallback onOpenSoldProducts;

  @override
  Widget build(BuildContext context) {
    final soldQuantity = _soldProductsFromOrders(
      orders,
    ).values.fold<double>(0, (total, quantity) => total + quantity);
    final actualCash = summary.closingCash ?? summary.expectedCash;
    final systemTotal = summary.expectedCash;
    final nonCashSales = summary.qrisSales + summary.transferSales;
    final difference = summary.cashDifference ?? actualCash - systemTotal;
    final cashInMovements = cashMovements
        .where((movement) => movement.type == 'cash_in')
        .toList(growable: false);
    final cashOutMovements = cashMovements
        .where((movement) => movement.type == 'cash_out')
        .toList(growable: false);

    return ListView(
      padding: EdgeInsets.zero,
      children: [
        _Section(
          children: [
            _InfoRow(
              label: 'Nama Pegawai',
              value: _cashierName(
                employeeName: session?.employeeName,
                fallbackName: operatorName,
                employeeId: summary.employeeId,
              ),
            ),
            _InfoRow(
              label: 'Buka Kasir',
              value: _formatDateTime(summary.openedAt),
            ),
            _InfoRow(
              label: 'Tutup Kasir',
              value: summary.closedAt == null
                  ? '-'
                  : _formatDateTime(summary.closedAt),
            ),
            _InfoRow(label: 'Outlet', value: session?.storeName ?? '-'),
          ],
        ),
        _Section(
          title: 'Penjualan Produk',
          subtitle: 'Produk yang terjual dari transaksi.',
          children: [
            _InfoRow(
              label: 'Total Produk Terjual',
              value: _formatQuantity(soldQuantity),
              bold: true,
            ),
            _WideOutlineButton(
              label: 'Lihat Daftar Produk Terjual',
              onPressed: onOpenSoldProducts,
            ),
          ],
        ),
        _Section(
          title: 'Transaksi Penjualan',
          subtitle:
              'Semua pemasukan tunai dan non-tunai yang tercatat dari Transaksi Penjualan, di luar Kas.',
          children: [
            _InfoRow(label: 'Tunai', value: _formatRupiah(summary.cashSales)),
            _InfoRow(label: 'QRIS', value: _formatRupiah(summary.qrisSales)),
            _InfoRow(
              label: 'Transfer',
              value: _formatRupiah(summary.transferSales),
            ),
            _InfoRow(
              label: 'Total Non Tunai',
              value: _formatRupiah(nonCashSales),
            ),
            _InfoRow(
              label: 'Total Transaksi Penjualan',
              value: _formatRupiah(summary.cashSales + nonCashSales),
              bold: true,
            ),
          ],
        ),
        _Section(
          title: 'Arus Kas',
          subtitle:
              'Semua pemasukan dan pengeluaran di luar Transaksi Penjualan.',
          children: [
            _InfoRow(
              label: 'Uang Awal',
              value: _formatRupiah(summary.openingCash),
            ),
            if (cashMovements.isEmpty)
              const Text(
                'Tidak ada uang masuk atau keluar tambahan.',
                style: TextStyle(
                  color: AppColors.muted,
                  fontWeight: FontWeight.w700,
                ),
              )
            else ...[
              for (final movement in cashInMovements)
                _InfoRow(
                  label: _cashMovementCompactLabel(movement),
                  value: _formatRupiah(movement.amount),
                ),
              for (final movement in cashOutMovements)
                _InfoRow(
                  label: _cashMovementCompactLabel(movement),
                  value: '-${_formatRupiah(movement.amount)}',
                ),
            ],
            const Divider(color: AppColors.line),
            _InfoRow(
              label: 'Total Kas',
              value: _formatRupiah(summary.expectedCash),
              bold: true,
            ),
          ],
        ),
        _Section(
          title: 'Penerimaan Aktual di Kasir',
          subtitle: 'Semua uang tunai dan non tunai diterima kasir.',
          children: [
            _InfoRow(label: 'Tunai', value: _formatRupiah(actualCash)),
            _InfoRow(label: 'Non Tunai', value: _formatRupiah(nonCashSales)),
            _InfoRow(
              label: 'Total Penerimaan Aktual',
              value: _formatRupiah(actualCash + nonCashSales),
              bold: true,
            ),
          ],
        ),
        _Section(
          title: 'Rekap',
          children: [
            _InfoRow(
              label:
                  'Penerimaan Sistem\n(Total Kas + Total Transaksi Penjualan)',
              value: _formatRupiah(systemTotal + nonCashSales),
            ),
            _InfoRow(
              label:
                  'Selisih Total\nTotal Penerimaan Aktual - Total Penerimaan Sistem',
              value: _formatRupiah(difference),
              bold: true,
            ),
          ],
        ),
      ],
    );
  }
}

class _SoldProductsList extends StatelessWidget {
  const _SoldProductsList({required this.orders});

  final List<PosOrder> orders;

  @override
  Widget build(BuildContext context) {
    final soldProductsByDate = _soldProductsByDateFromOrders(orders);
    if (soldProductsByDate.isEmpty) {
      return const _CenteredMessage(message: 'Belum ada produk terjual.');
    }
    final total = soldProductsByDate.values.fold<double>(
      0,
      (sum, products) =>
          sum +
          products.values.fold<double>(0, (subtotal, qty) => subtotal + qty),
    );

    return ListView(
      children: [
        _SoldProductRow(
          label: 'Total',
          value: _formatQuantity(total),
          verticalPadding: 28,
        ),
        for (final dateEntry in soldProductsByDate.entries) ...[
          _SoldProductDateHeader(date: dateEntry.key),
          const SizedBox(height: 20),
          for (final productEntry in dateEntry.value.entries)
            _SoldProductRow(
              label: productEntry.key,
              value: '${_formatQuantity(productEntry.value)} Pcs',
            ),
          const SizedBox(height: 20),
        ],
      ],
    );
  }
}

class _SoldProductDateHeader extends StatelessWidget {
  const _SoldProductDateHeader({required this.date});

  final String date;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      height: 60,
      color: AppColors.surface,
      alignment: Alignment.center,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(
            date,
            style: const TextStyle(
              color: AppColors.ink,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

class _SoldProductRow extends StatelessWidget {
  const _SoldProductRow({
    required this.label,
    required this.value,
    this.verticalPadding = 12,
  });

  final String label;
  final String value;
  final double verticalPadding;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900),
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: verticalPadding),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    color: AppColors.ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                value,
                style: const TextStyle(
                  color: AppColors.ink,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
