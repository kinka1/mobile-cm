part of '../cashier_demo_page.dart';

void _showCashDialog(
  BuildContext context, {
  required WidgetRef ref,
  required String title,
  required String amountHint,
  required String type,
}) {
  final amountController = TextEditingController();
  final categoryController = TextEditingController(
    text: type == 'cash_in' ? 'Tambahan modal' : 'Operasional',
  );
  final noteController = TextEditingController();
  showDialog<void>(
    context: context,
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
            child: _CashierModalFrame(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: AppColors.ink,
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Masukkan jumlah dan catatan kas.',
                      style: TextStyle(
                        color: AppColors.muted,
                        fontWeight: FontWeight.w600,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 26),
                    TextField(
                      controller: amountController,
                      keyboardType: TextInputType.number,
                      inputFormatters: const [_RupiahInputFormatter()],
                      enabled: !isSubmitting,
                      decoration: InputDecoration(
                        hintText: amountHint,
                        prefixText: 'Rp ',
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: categoryController,
                      enabled: !isSubmitting,
                      decoration: const InputDecoration(
                        hintText: 'Kategori',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: noteController,
                      enabled: !isSubmitting,
                      minLines: 1,
                      maxLines: 3,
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
                                    final session = ref
                                        .read(currentCashierSessionProvider)
                                        .when(
                                          data: (session) => session,
                                          error: (_, _) => null,
                                          loading: () => null,
                                        );
                                    final amount = double.tryParse(
                                      amountController.text
                                          .replaceAll('.', '')
                                          .replaceAll(',', ''),
                                    );
                                    if (session == null ||
                                        amount == null ||
                                        amount <= 0) {
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                            'Nominal uang tidak valid.',
                                          ),
                                        ),
                                      );
                                      return;
                                    }

                                    setState(() => isSubmitting = true);
                                    try {
                                      await ref
                                          .read(
                                            cashierSessionRepositoryProvider,
                                          )
                                          .addCashMovement(
                                            sessionId: session.id,
                                            type: type,
                                            amount: amount,
                                            category: categoryController.text,
                                            description: noteController.text,
                                          );
                                      ref.invalidate(
                                        cashierSessionSummaryProvider(
                                          session.id,
                                        ),
                                      );
                                      ref.invalidate(
                                        cashMovementsProvider(session.id),
                                      );
                                      if (dialogContext.mounted) {
                                        Navigator.of(dialogContext).pop();
                                      }
                                    } catch (error) {
                                      if (context.mounted) {
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          SnackBar(
                                            content: Text(error.toString()),
                                          ),
                                        );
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
