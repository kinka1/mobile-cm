part of '../cashier_demo_page.dart';

class CashSummaryScreen extends ConsumerWidget {
  const CashSummaryScreen({
    super.key,
    required this.onOpenDetail,
    required this.onOpenCashMovements,
  });

  final ValueChanged<int> onOpenDetail;
  final ValueChanged<int> onOpenCashMovements;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentSession = ref.watch(currentCashierSessionProvider);
    final sessions = ref.watch(cashierSessionsProvider);
    final activeSession = currentSession.when(
      data: (session) => session?.isOpen == true ? session : null,
      error: (_, _) => null,
      loading: () => null,
    );
    final hasActiveSession = activeSession != null;
    final userName = ref
        .watch(authControllerProvider)
        .when(
          data: (auth) => auth.user?.name ?? '-',
          error: (_, _) => '-',
          loading: () => '-',
        );

    return Column(
      children: [
        const _TopBar(title: 'Rekap Kas'),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(vertical: 26),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 900),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _formatDateTime(DateTime.now().toIso8601String()),
                        style: _Styles.heading,
                      ),
                      const SizedBox(height: 16),
                      const _ServerHistoryNotice(
                        padding: EdgeInsets.only(bottom: 16),
                      ),
                      currentSession.when(
                        data: (session) => session?.isOpen == true
                            ? _LoadingCashMovementEntryCard(
                                userName: userName,
                                session: session!,
                                onOpen: onOpenCashMovements,
                              )
                            : _InactiveCashierCard(
                                onOpenCashier: () =>
                                    _showOpenCashierDialog(context, ref: ref),
                              ),
                        error: (error, _) => _CenteredMessage(
                          message: error.toString(),
                          onRetry: () =>
                              ref.invalidate(currentCashierSessionProvider),
                        ),
                        loading: () =>
                            const Center(child: CircularProgressIndicator()),
                      ),
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton(
                              onPressed: hasActiveSession
                                  ? () => _showCashDialog(
                                      context,
                                      ref: ref,
                                      title: 'Uang Masuk',
                                      amountHint: 'Jumlah Uang Masuk',
                                      type: 'cash_in',
                                    )
                                  : null,
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.green,
                                disabledBackgroundColor: AppColors.muted
                                    .withValues(alpha: .35),
                                padding: const EdgeInsets.all(18),
                              ),
                              child: const Text('Uang Masuk'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: FilledButton(
                              onPressed: hasActiveSession
                                  ? () => _showCashDialog(
                                      context,
                                      ref: ref,
                                      title: 'Uang Keluar',
                                      amountHint: 'Jumlah Uang Keluar',
                                      type: 'cash_out',
                                    )
                                  : null,
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.red,
                                disabledBackgroundColor: AppColors.muted
                                    .withValues(alpha: .35),
                                padding: const EdgeInsets.all(18),
                              ),
                              child: const Text('Uang Keluar'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: hasActiveSession
                              ? () => _showCloseCashierDialog(context, ref: ref)
                              : null,
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.ink,
                            disabledBackgroundColor: AppColors.muted.withValues(
                              alpha: .35,
                            ),
                            padding: const EdgeInsets.all(18),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                          child: const Text('Tutup Kasir'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 40),
              sessions.when(
                data: (items) => _CashSessionHistoryList(
                  sessions: items,
                  onOpenDetail: onOpenDetail,
                ),
                error: (error, _) => _CenteredMessage(
                  message: error.toString(),
                  onRetry: () => ref.invalidate(cashierSessionsProvider),
                ),
                loading: () => const Center(child: CircularProgressIndicator()),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
