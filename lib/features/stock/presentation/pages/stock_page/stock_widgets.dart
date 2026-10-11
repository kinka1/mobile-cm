part of '../stock_page.dart';

class _StockFilterCard extends StatelessWidget {
  const _StockFilterCard({
    required this.controller,
    required this.lowStockOnly,
    required this.onSearchChanged,
    required this.onLowStockChanged,
    required this.onAddIngredient,
    required this.onRefresh,
  });

  final TextEditingController controller;
  final bool lowStockOnly;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<bool> onLowStockChanged;
  final VoidCallback onAddIngredient;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.line),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Wrap(
          spacing: 12,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 320,
              child: TextField(
                controller: controller,
                onChanged: onSearchChanged,
                decoration: const InputDecoration(
                  hintText: 'Cari bahan',
                  prefixIcon: Icon(Icons.search),
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            FilterChip(
              label: const Text('Stok Rendah'),
              selected: lowStockOnly,
              onSelected: onLowStockChanged,
            ),
            FilledButton.icon(
              onPressed: onAddIngredient,
              icon: const Icon(Icons.add),
              label: const Text('Tambah Ingredient'),
              style: FilledButton.styleFrom(backgroundColor: AppColors.red),
            ),
            OutlinedButton.icon(
              onPressed: onRefresh,
              icon: const Icon(Icons.refresh),
              label: const Text('Refresh'),
            ),
          ],
        ),
      ),
    );
  }
}

class _StockList extends StatelessWidget {
  const _StockList({required this.items, required this.onAdjust});

  final List<StockItem> items;
  final void Function(StockItem item, String type) onAdjust;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return const _StockEmpty();
    }

    return Column(
      children: [
        for (final item in items) ...[
          _StockRow(item: item, onAdjust: onAdjust),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

class _StockRow extends StatelessWidget {
  const _StockRow({required this.item, required this.onAdjust});

  final StockItem item;
  final void Function(StockItem item, String type) onAdjust;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.line),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.productName,
                        style: const TextStyle(
                          color: AppColors.ink,
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      if (item.sku?.isNotEmpty ?? false) ...[
                        const SizedBox(height: 4),
                        Text(
                          item.sku!,
                          style: const TextStyle(
                            color: AppColors.muted,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (item.isLowStock) ...[
                  Container(
                    margin: const EdgeInsets.only(right: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.red.withValues(alpha: .1),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Text(
                      'Stok Rendah',
                      style: TextStyle(
                        color: AppColors.red,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: item.currentStock <= 0
                        ? AppColors.red.withValues(alpha: .1)
                        : AppColors.green.withValues(alpha: .1),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    'Sisa ${_formatStock(item.currentStock)}${_unitSuffix(item)}',
                    style: TextStyle(
                      color: item.currentStock <= 0
                          ? AppColors.red
                          : AppColors.green,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 20,
              runSpacing: 10,
              children: [
                _StockMetric(
                  label: 'Kategori',
                  value: item.categoryName ?? '-',
                ),
                _StockMetric(label: 'Satuan', value: item.unitOfMeasure ?? '-'),
                _StockMetric(
                  label: 'Minimum',
                  value:
                      '${_formatStock(item.minimumStock ?? 0)}${_unitSuffix(item)}',
                ),
                _StockMetric(
                  label: 'Stock Masuk',
                  value:
                      '${_formatStock(item.stockInTotal)}${_unitSuffix(item)}',
                ),
                _StockMetric(
                  label: 'Stock Keluar',
                  value:
                      '${_formatStock(item.stockOutTotal)}${_unitSuffix(item)}',
                ),
                _StockMetric(
                  label: 'Transaksi Terakhir',
                  value: item.lastTransactionDate ?? '-',
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    onPressed: () => onAdjust(item, 'in'),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.green,
                      padding: const EdgeInsets.all(14),
                    ),
                    child: const Text('Tambah'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: () => onAdjust(item, 'out'),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.red,
                      padding: const EdgeInsets.all(14),
                    ),
                    child: const Text('Kurangi'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StockMetric extends StatelessWidget {
  const _StockMetric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 180,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: AppColors.muted,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(
              color: AppColors.ink,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}

class _StockPagination extends StatelessWidget {
  const _StockPagination({
    required this.result,
    required this.onPrevious,
    required this.onNext,
  });

  final StockResult result;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.line),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Wrap(
          spacing: 12,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          children: [
            Text(
              'Total ${result.total} bahan',
              style: const TextStyle(
                color: AppColors.muted,
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              'Halaman ${result.currentPage} / ${result.lastPage}',
              style: const TextStyle(
                color: AppColors.ink,
                fontWeight: FontWeight.w900,
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                OutlinedButton(
                  onPressed: result.hasPreviousPage ? onPrevious : null,
                  child: const Text('Sebelumnya'),
                ),
                const SizedBox(width: 10),
                FilledButton(
                  onPressed: result.hasNextPage ? onNext : null,
                  style: FilledButton.styleFrom(backgroundColor: AppColors.red),
                  child: const Text('Berikutnya'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StockEmpty extends StatelessWidget {
  const _StockEmpty();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.all(40),
      child: Center(
        child: Text(
          'Stock belum tersedia.',
          style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

class _StockError extends StatelessWidget {
  const _StockError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 14),
            OutlinedButton(onPressed: onRetry, child: const Text('Coba Lagi')),
          ],
        ),
      ),
    );
  }
}

class _StockTopBar extends StatelessWidget {
  const _StockTopBar({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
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
            Builder(
              builder: (context) => IconButton(
                onPressed: Scaffold.maybeOf(context)?.openDrawer,
                icon: const Icon(Icons.menu),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 3,
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.ink,
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            const Flexible(
              flex: 2,
              child: Align(
                alignment: Alignment.centerRight,
                child: SyncStatusIndicator(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _formatStock(double value) {
  if (value == value.roundToDouble()) {
    return value.toInt().toString();
  }
  return value.toStringAsFixed(2);
}

double? _parseStockInput(String value) {
  final normalized = value.replaceAll(',', '.').trim();
  if (normalized.isEmpty) return null;
  return double.tryParse(normalized);
}

String _unitSuffix(StockItem item) {
  final unit = item.unitOfMeasure?.trim();
  if (unit == null || unit.isEmpty) return '';
  return ' $unit';
}
