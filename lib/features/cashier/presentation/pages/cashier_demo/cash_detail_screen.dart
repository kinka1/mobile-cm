part of '../cashier_demo_page.dart';

class CashDetailScreen extends ConsumerStatefulWidget {
  const CashDetailScreen({
    super.key,
    required this.sessionId,
    required this.onOpen,
  });

  final int? sessionId;
  final ValueChanged<CashierScreen> onOpen;

  @override
  ConsumerState<CashDetailScreen> createState() => _CashDetailScreenState();
}

class _CashDetailScreenState extends ConsumerState<CashDetailScreen> {
  var _isRefreshing = false;
  var _isPrinting = false;

  @override
  Widget build(BuildContext context) {
    final currentSession = ref
        .watch(currentCashierSessionProvider)
        .when(
          data: (session) => session,
          error: (_, _) => null,
          loading: () => null,
        );
    final effectiveSessionId = widget.sessionId ?? currentSession?.id;
    if (effectiveSessionId == null) {
      return Column(
        children: [
          _TopBar(
            title: 'Detail Kas',
            back: true,
            onBack: () => widget.onOpen(CashierScreen.cashSummary),
          ),
          const Expanded(
            child: _CenteredMessage(message: 'Sesi kasir tidak ditemukan.'),
          ),
        ],
      );
    }

    final session = ref.watch(cashierSessionByIdProvider(effectiveSessionId));
    final summary = ref.watch(
      cashierSessionSummaryProvider(effectiveSessionId),
    );
    final orders = ref.watch(cashierSessionOrdersProvider(effectiveSessionId));
    final cashMovements = ref.watch(cashMovementsProvider(effectiveSessionId));
    final operatorName = ref
        .watch(authControllerProvider)
        .when(
          data: (auth) => auth.user?.name ?? '-',
          error: (_, _) => '-',
          loading: () => '-',
        );
    final printerConnection = ref
        .watch(printerControllerProvider)
        .when(
          data: (connection) => connection,
          error: (_, _) => null,
          loading: () => null,
        );
    return Column(
      children: [
        _TopBar(
          title: 'Detail Kas',
          back: true,
          secondaryAction: _isRefreshing ? 'Refresh...' : 'Refresh',
          action: _isPrinting ? 'Cetak...' : 'Cetak',
          onSecondaryAction: _isRefreshing || _isPrinting
              ? null
              : () => _refreshCashDetail(context, effectiveSessionId),
          onAction: _isRefreshing || _isPrinting
              ? null
              : () => _printCashSummary(
                  context,
                  sessionId: effectiveSessionId,
                  operatorName: operatorName,
                  printerConnected: printerConnection?.connected == true,
                ),
          onBack: () => widget.onOpen(CashierScreen.cashSummary),
        ),
        if (_isRefreshing || _isPrinting)
          const LinearProgressIndicator(minHeight: 2),
        Expanded(
          child: summary.when(
            data: (item) => orders.when(
              data: (sessionOrders) => cashMovements.when(
                data: (movements) => _CashDetailContent(
                  summary: item,
                  session: session,
                  orders: sessionOrders,
                  cashMovements: movements,
                  operatorName: operatorName,
                  onOpenSoldProducts: () =>
                      widget.onOpen(CashierScreen.soldProducts),
                ),
                error: (error, _) => _CenteredMessage(
                  message: error.toString(),
                  onRetry: () =>
                      ref.invalidate(cashMovementsProvider(effectiveSessionId)),
                ),
                loading: () => const Center(child: CircularProgressIndicator()),
              ),
              error: (error, _) => _CenteredMessage(
                message: error.toString(),
                onRetry: () => ref.invalidate(
                  cashierSessionOrdersProvider(effectiveSessionId),
                ),
              ),
              loading: () => const Center(child: CircularProgressIndicator()),
            ),
            error: (error, _) => _CenteredMessage(
              message: error.toString(),
              onRetry: () => ref.invalidate(
                cashierSessionSummaryProvider(effectiveSessionId),
              ),
            ),
            loading: () => const Center(child: CircularProgressIndicator()),
          ),
        ),
      ],
    );
  }

  Future<_CashDetailPrintData> _loadLatestCashDetail(int sessionId) async {
    final summary = await ref.refresh(
      cashierSessionSummaryProvider(sessionId).future,
    );
    final orders = await ref.refresh(
      cashierSessionOrdersProvider(sessionId).future,
    );
    final cashMovements = await ref.refresh(
      cashMovementsProvider(sessionId).future,
    );
    return _CashDetailPrintData(
      summary: summary,
      orders: orders,
      cashMovements: cashMovements,
    );
  }

  Future<void> _refreshCashDetail(BuildContext context, int sessionId) async {
    setState(() => _isRefreshing = true);
    try {
      await _loadLatestCashDetail(sessionId);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Data detail kas diperbarui.')),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) setState(() => _isRefreshing = false);
    }
  }

  Future<void> _printCashSummary(
    BuildContext context, {
    required int sessionId,
    required String operatorName,
    required bool printerConnected,
  }) async {
    if (!printerConnected) {
      await _showBluetoothPrinterDialog(context, ref);
      return;
    }

    setState(() => _isPrinting = true);
    try {
      final latest = await ref.refresh(
        cashierSessionPrintSummaryProvider(sessionId).future,
      );
      await ref
          .read(printerControllerProvider.notifier)
          .printCashSummary(
            summary: latest.summary,
            orders: latest.orders,
            cashMovements: latest.cashMovements,
            operatorName: operatorName,
            session: latest.session,
          );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Struk detail kas dikirim ke printer')),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) setState(() => _isPrinting = false);
    }
  }
}

class _CashDetailPrintData {
  const _CashDetailPrintData({
    required this.summary,
    required this.orders,
    required this.cashMovements,
  });

  final CashierSessionSummary summary;
  final List<PosOrder> orders;
  final List<CashMovement> cashMovements;
}
