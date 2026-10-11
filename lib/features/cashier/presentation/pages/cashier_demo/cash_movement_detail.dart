part of '../cashier_demo_page.dart';

class CashMovementDetailScreen extends ConsumerWidget {
  const CashMovementDetailScreen({
    super.key,
    required this.sessionId,
    required this.onBack,
  });

  final int? sessionId;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = sessionId;
    return Column(
      children: [
        _TopBar(title: 'Detail Uang Masuk/Keluar', back: true, onBack: onBack),
        Expanded(
          child: id == null
              ? const _CenteredMessage(message: 'Sesi kasir tidak ditemukan.')
              : ref
                    .watch(cashMovementsProvider(id))
                    .when(
                      data: (items) => _CashMovementDetailContent(
                        movements: items,
                        onRetry: () =>
                            ref.invalidate(cashMovementsProvider(id)),
                      ),
                      error: (error, _) => _CenteredMessage(
                        message: error.toString(),
                        onRetry: () =>
                            ref.invalidate(cashMovementsProvider(id)),
                      ),
                      loading: () =>
                          const Center(child: CircularProgressIndicator()),
                    ),
        ),
      ],
    );
  }
}

class _CashMovementDetailContent extends StatelessWidget {
  const _CashMovementDetailContent({
    required this.movements,
    required this.onRetry,
  });

  final List<CashMovement> movements;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final cashInTotal = movements
        .where((movement) => movement.type == 'cash_in')
        .fold<double>(0, (total, movement) => total + movement.amount);
    final cashOutTotal = movements
        .where((movement) => movement.type == 'cash_out')
        .fold<double>(0, (total, movement) => total + movement.amount);
    final netMovement = cashInTotal - cashOutTotal;

    return RefreshIndicator(
      onRefresh: () async => onRetry(),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _MovementSummaryCard(
                          label: 'Uang Masuk',
                          amount: cashInTotal,
                          color: AppColors.green,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _MovementSummaryCard(
                          label: 'Uang Keluar',
                          amount: cashOutTotal,
                          color: AppColors.red,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _MovementSummaryCard(
                          label: 'Selisih',
                          amount: netMovement,
                          color: netMovement < 0
                              ? AppColors.red
                              : AppColors.ink,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  Text('Riwayat Arus Kas', style: _Styles.title),
                  const SizedBox(height: 12),
                  if (movements.isEmpty)
                    const _CenteredMessage(
                      message: 'Belum ada uang masuk atau keluar.',
                    )
                  else
                    for (final movement in movements)
                      _CashMovementTile(movement: movement),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MovementSummaryCard extends StatelessWidget {
  const _MovementSummaryCard({
    required this.label,
    required this.amount,
    required this.color,
  });

  final String label;
  final double amount;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: AppColors.muted,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _formatRupiah(amount),
            style: TextStyle(
              color: color,
              fontSize: 18,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}

class _CashMovementTile extends StatelessWidget {
  const _CashMovementTile({required this.movement});

  final CashMovement movement;

  @override
  Widget build(BuildContext context) {
    final isCashIn = movement.type == 'cash_in';
    final color = isCashIn ? AppColors.green : AppColors.red;
    final label = isCashIn ? 'Uang Masuk' : 'Uang Keluar';
    final category = movement.category?.trim();
    final description = movement.description?.trim();

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: color.withValues(alpha: .1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              isCashIn ? Icons.south_west : Icons.north_east,
              color: color,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(label, style: _Styles.heading)),
                    Text(
                      _formatRupiah(movement.amount),
                      style: TextStyle(
                        color: color,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                if (category != null && category.isNotEmpty)
                  Text(
                    category,
                    style: const TextStyle(
                      color: AppColors.ink,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                if (description != null && description.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    description,
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                if (movement.createdAt != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    _formatDateTime(movement.createdAt),
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
                if (movement.syncState == SyncState.pending ||
                    movement.syncState == SyncState.failed) ...[
                  const SizedBox(height: 4),
                  _SyncMarker(syncState: movement.syncState),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
