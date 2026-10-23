import 'package:calon_mantoe/app/theme/app_colors.dart';
import 'package:calon_mantoe/app/widgets/cashier_modal_frame.dart';
import 'package:calon_mantoe/core/formatting/wib_date.dart';
import 'package:calon_mantoe/features/sync/application/sync_providers.dart';
import 'package:calon_mantoe/features/sync/domain/entities/outbox_entry.dart';
import 'package:calon_mantoe/features/sync/domain/entities/sync_status.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _dialogTitle = TextStyle(
  color: AppColors.ink,
  fontSize: 22,
  fontWeight: FontWeight.w900,
);
const _heading = TextStyle(
  color: AppColors.ink,
  fontSize: 16,
  fontWeight: FontWeight.w800,
);
const _body = TextStyle(color: AppColors.ink, fontWeight: FontWeight.w600);
const _caption = TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600);

/// Opens the sync panel: queue size per type, entries the server rejected,
/// and Cek & Sinkronkan.
Future<void> showSyncPanel(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 520,
          maxHeight:
              MediaQuery.sizeOf(dialogContext).height -
              MediaQuery.viewInsetsOf(dialogContext).bottom -
              48,
        ),
        child: const CashierModalFrame(child: _SyncPanel()),
      ),
    ),
  );
}

String _entryTypeLabel(SyncEntryType type) => switch (type) {
  SyncEntryType.order => 'Order',
  SyncEntryType.cashMovement => 'Uang masuk/keluar',
  SyncEntryType.sessionOpen => 'Buka kasir',
  SyncEntryType.sessionClose => 'Tutup kasir',
};

String _entryTitle(OutboxEntry entry) {
  final label = _entryTypeLabel(entry.type);
  if (entry.type != SyncEntryType.order) return label;
  final number = entry.payload['client_order_number'];
  return number is String && number.isNotEmpty ? '$label $number' : label;
}

String _ignoreWarning(OutboxEntry entry) {
  return entry.type == SyncEntryType.sessionOpen
      ? 'Sesi ini beserta data terkait tidak akan dikirim ke server. Lanjutkan?'
      : 'Data ini tidak akan dikirim ke server. Lanjutkan?';
}

class _SyncPanel extends ConsumerStatefulWidget {
  const _SyncPanel();

  @override
  ConsumerState<_SyncPanel> createState() => _SyncPanelState();
}

class _SyncPanelState extends ConsumerState<_SyncPanel> {
  List<OutboxEntry> _attention = const [];
  PingOutcome? _outcome;
  String? _error;
  var _checking = false;

  @override
  void initState() {
    super.initState();
    _loadAttention();
  }

  Future<void> _loadAttention() async {
    try {
      final entries = await ref
          .read(syncControllerProvider.notifier)
          .attention();
      if (!mounted) return;
      setState(() => _attention = entries);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Daftar perlu perhatian tidak dapat dibaca.');
    }
  }

  Future<void> _runAction(Future<void> Function() action) async {
    setState(() => _error = null);
    try {
      await action();
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Aksi gagal diproses. Coba lagi.');
    }
    await _loadAttention();
  }

  Future<void> _retry(OutboxEntry entry) {
    return _runAction(
      () => ref.read(syncControllerProvider.notifier).retry(entry.id),
    );
  }

  Future<void> _ignore(OutboxEntry entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => _IgnoreConfirmation(message: _ignoreWarning(entry)),
    );
    if (confirmed != true || !mounted) return;
    await _runAction(
      () => ref.read(syncControllerProvider.notifier).ignore(entry.id),
    );
  }

  Future<void> _checkAndSync() async {
    if (_checking) return;
    setState(() {
      _checking = true;
      _outcome = null;
      _error = null;
    });
    final outcome = await ref.read(syncControllerProvider.notifier).syncNow();
    if (!mounted) return;
    setState(() {
      _checking = false;
      _outcome = outcome;
    });
    await _loadAttention();
  }

  @override
  Widget build(BuildContext context) {
    final status = ref.watch(syncControllerProvider);
    final lastSyncedAt = status.lastSyncedAt;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Sinkronisasi', style: _dialogTitle),
          const SizedBox(height: 10),
          Text(status.label, style: _body),
          const SizedBox(height: 4),
          Text(
            lastSyncedAt == null
                ? 'Belum pernah tersinkron'
                : 'Terakhir tersinkron: ${formatWibDateTime(toWib(lastSyncedAt))}',
            style: _caption,
          ),
          if (status.lastError != null) ...[
            const SizedBox(height: 4),
            Text(
              'Kendala terakhir: ${status.lastError}',
              style: const TextStyle(
                color: AppColors.red,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
          const SizedBox(height: 22),
          const Text('Menunggu dikirim', style: _heading),
          const SizedBox(height: 6),
          _CountRow(
            label: 'Order',
            count: status.pendingByType[SyncEntryType.order] ?? 0,
          ),
          _CountRow(
            label: 'Uang masuk/keluar',
            count: status.pendingByType[SyncEntryType.cashMovement] ?? 0,
          ),
          _CountRow(label: 'Sesi kasir', count: _sessionCount(status)),
          if (status.otherStores > 0)
            _CountRow(label: 'Data toko lain', count: status.otherStores),
          if (_attention.isNotEmpty) ...[
            const SizedBox(height: 22),
            const Text('Perlu perhatian', style: _heading),
            const SizedBox(height: 6),
            for (final entry in _attention)
              _AttentionRow(
                entry: entry,
                onRetry: () => _retry(entry),
                onIgnore: () => _ignore(entry),
              ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 14),
            Text(
              _error!,
              style: const TextStyle(
                color: AppColors.red,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
          if (_outcome != null) ...[
            const SizedBox(height: 18),
            _OutcomeLine(outcome: _outcome!),
          ],
          const SizedBox(height: 26),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.surface,
                    foregroundColor: AppColors.ink,
                    padding: const EdgeInsets.all(16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  child: const Text('Tutup'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: FilledButton(
                  onPressed: _checking ? null : _checkAndSync,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.red,
                    padding: const EdgeInsets.all(16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  child: _checking
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : const Text('Cek & Sinkronkan'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  int _sessionCount(SyncStatus status) {
    return (status.pendingByType[SyncEntryType.sessionOpen] ?? 0) +
        (status.pendingByType[SyncEntryType.sessionClose] ?? 0);
  }
}

class _CountRow extends StatelessWidget {
  const _CountRow({required this.label, required this.count});

  final String label;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(child: Text(label, style: _body)),
          Text(
            '$count',
            style: const TextStyle(
              color: AppColors.ink,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _AttentionRow extends StatelessWidget {
  const _AttentionRow({
    required this.entry,
    required this.onRetry,
    required this.onIgnore,
  });

  final OutboxEntry entry;
  final VoidCallback onRetry;
  final VoidCallback onIgnore;

  @override
  Widget build(BuildContext context) {
    final message = entry.lastError;
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_entryTitle(entry), style: _heading),
          if (message != null && message.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(message, style: _body),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              OutlinedButton(
                onPressed: onRetry,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.ink,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                child: const Text('Coba Lagi'),
              ),
              TextButton(
                onPressed: onIgnore,
                style: TextButton.styleFrom(foregroundColor: AppColors.red),
                child: const Text('Abaikan'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _OutcomeLine extends StatelessWidget {
  const _OutcomeLine({required this.outcome});

  final PingOutcome outcome;

  @override
  Widget build(BuildContext context) {
    final latency = outcome.latency;
    final text = !outcome.reachable
        ? 'Server tidak terjangkau'
        : latency == null
        ? 'Server terjangkau'
        : 'Server terjangkau · ${latency.inMilliseconds} ms';
    final color = outcome.reachable ? AppColors.green : AppColors.red;
    return Row(
      children: [
        Icon(
          outcome.reachable
              ? Icons.cloud_done_outlined
              : Icons.cloud_off_outlined,
          color: color,
        ),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: _heading)),
      ],
    );
  }
}

class _IgnoreConfirmation extends StatelessWidget {
  const _IgnoreConfirmation({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: CashierModalFrame(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Abaikan Data?', style: _dialogTitle),
                const SizedBox(height: 10),
                Text(message, style: _body),
                const SizedBox(height: 26),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton(
                        onPressed: () => Navigator.of(context).pop(false),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.surface,
                          foregroundColor: AppColors.ink,
                          padding: const EdgeInsets.all(16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        child: const Text('Batal'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: FilledButton(
                        onPressed: () => Navigator.of(context).pop(true),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.red,
                          padding: const EdgeInsets.all(16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        child: const Text('Lanjutkan'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
