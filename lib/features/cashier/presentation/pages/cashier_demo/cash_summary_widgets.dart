part of '../cashier_demo_page.dart';

class _InactiveCashierCard extends StatelessWidget {
  const _InactiveCashierCard({required this.onOpenCashier});

  final VoidCallback onOpenCashier;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppColors.line),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .06),
            blurRadius: 18,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: AppColors.red.withValues(alpha: .1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.point_of_sale_outlined,
                    color: AppColors.red,
                  ),
                ),
                const SizedBox(width: 14),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Belum ada sesi kasir aktif',
                        style: TextStyle(
                          color: AppColors.ink,
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Buka kasir untuk mulai menerima pembayaran dan mencatat kas masuk/keluar.',
                        style: TextStyle(
                          color: AppColors.muted,
                          fontWeight: FontWeight.w600,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: onOpenCashier,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.red,
                  padding: const EdgeInsets.all(18),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                child: const Text('Buka Kasir'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LoadingCashMovementEntryCard extends ConsumerStatefulWidget {
  const _LoadingCashMovementEntryCard({
    required this.userName,
    required this.session,
    required this.onOpen,
  });

  final String userName;
  final CashierSession session;
  final ValueChanged<int> onOpen;

  @override
  ConsumerState<_LoadingCashMovementEntryCard> createState() =>
      _LoadingCashMovementEntryCardState();
}

class _LoadingCashMovementEntryCardState
    extends ConsumerState<_LoadingCashMovementEntryCard> {
  var _isLoading = false;

  Future<void> _openDetail() async {
    if (_isLoading) return;

    setState(() => _isLoading = true);
    try {
      await ref.read(cashMovementsProvider(widget.session.id).future);
      if (!mounted) return;
      widget.onOpen(widget.session.id);
      if (mounted) setState(() => _isLoading = false);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _CashMovementEntryCard(
      userName: widget.userName,
      session: widget.session,
      isLoading: _isLoading,
      onTap: _isLoading ? null : _openDetail,
    );
  }
}

class _CashMovementEntryCard extends StatelessWidget {
  const _CashMovementEntryCard({
    required this.userName,
    required this.session,
    required this.isLoading,
    required this.onTap,
  });

  final String userName;
  final CashierSession session;
  final bool isLoading;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: AppColors.line),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: .05),
              blurRadius: 16,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: AppColors.green.withValues(alpha: .1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.account_balance_wallet_outlined,
                color: AppColors.green,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(userName, style: _Styles.heading),
                  const SizedBox(height: 4),
                  Text(
                    'Status kasir: ${_sessionStatusLabel(session.status)}',
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Lihat detail uang masuk dan keluar',
                    style: TextStyle(
                      color: AppColors.red,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
            isLoading
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.chevron_right, color: AppColors.muted),
          ],
        ),
      ),
    );
  }
}

class _CashierModalFrame extends StatelessWidget {
  const _CashierModalFrame({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .16),
            blurRadius: 26,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: child,
    );
  }
}
