part of '../stock_page.dart';

void _showAdjustmentDialog(
  BuildContext pageContext, {
  required WidgetRef ref,
  required StockItem item,
  required String transactionType,
}) {
  final quantityController = TextEditingController();
  final notesController = TextEditingController();
  final isIn = transactionType == 'in';
  showDialog<void>(
    context: pageContext,
    builder: (dialogContext) {
      var isSubmitting = false;
      return StatefulBuilder(
        builder: (context, setState) => Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          insetPadding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 520,
              maxHeight:
                  MediaQuery.sizeOf(context).height -
                  MediaQuery.viewInsetsOf(context).bottom -
                  48,
            ),
            child: DecoratedBox(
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
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      isIn ? 'Tambah Stock' : 'Kurangi Stock',
                      style: const TextStyle(
                        color: AppColors.ink,
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      item.productName,
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 26),
                    TextField(
                      controller: quantityController,
                      enabled: !isSubmitting,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        hintText: 'Quantity',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: notesController,
                      enabled: !isSubmitting,
                      minLines: 2,
                      maxLines: 4,
                      decoration: const InputDecoration(
                        hintText: 'Catatan',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 26),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton(
                            onPressed: isSubmitting
                                ? null
                                : () => Navigator.of(dialogContext).pop(),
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
                            onPressed: isSubmitting
                                ? null
                                : () async {
                                    final quantity = double.tryParse(
                                      quantityController.text.replaceAll(
                                        ',',
                                        '.',
                                      ),
                                    );
                                    if (quantity == null || quantity <= 0) {
                                      ScaffoldMessenger.of(
                                        pageContext,
                                      ).showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                            'Quantity stok tidak valid.',
                                          ),
                                        ),
                                      );
                                      return;
                                    }

                                    setState(() => isSubmitting = true);
                                    try {
                                      await ref
                                          .read(
                                            stockTransactionControllerProvider
                                                .notifier,
                                          )
                                          .adjustStock(
                                            productId: item.productId,
                                            transactionType: transactionType,
                                            quantity: quantity,
                                            notes: notesController.text,
                                          );
                                      ref.invalidate(stockReportProvider);
                                      if (dialogContext.mounted) {
                                        Navigator.of(dialogContext).pop();
                                      }
                                      if (pageContext.mounted) {
                                        ScaffoldMessenger.of(
                                          pageContext,
                                        ).showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              isIn
                                                  ? 'Stok berhasil ditambahkan.'
                                                  : 'Stok berhasil dikurangi.',
                                            ),
                                          ),
                                        );
                                      }
                                    } catch (error) {
                                      if (pageContext.mounted) {
                                        ScaffoldMessenger.of(
                                          pageContext,
                                        ).showSnackBar(
                                          SnackBar(
                                            content: Text(error.toString()),
                                          ),
                                        );
                                      }
                                      if (context.mounted) {
                                        setState(() => isSubmitting = false);
                                      }
                                    }
                                  },
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.red,
                              padding: const EdgeInsets.all(16),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                            child: isSubmitting
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      color: Colors.white,
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Text('Simpan'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}
