part of '../cashier_demo_page.dart';

void _showOpenCashierDialog(
  BuildContext pageContext, {
  required WidgetRef ref,
}) {
  final openingCashController = TextEditingController(text: '500.000');
  final noteController = TextEditingController();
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
            child: CashierModalFrame(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Buka Kasir',
                      style: TextStyle(
                        color: AppColors.ink,
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Masukkan modal awal untuk membuka kasir toko ini.',
                      style: TextStyle(
                        color: AppColors.muted,
                        fontWeight: FontWeight.w600,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 26),
                    TextField(
                      controller: openingCashController,
                      keyboardType: TextInputType.number,
                      inputFormatters: const [_RupiahInputFormatter()],
                      enabled: !isSubmitting,
                      decoration: const InputDecoration(
                        hintText: 'Jumlah Uang Awal',
                        prefixText: 'Rp ',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: noteController,
                      enabled: !isSubmitting,
                      minLines: 1,
                      maxLines: 3,
                      maxLength: TextLimits.notes,
                      decoration: const InputDecoration(
                        hintText: 'Catatan',
                        border: OutlineInputBorder(),
                        counterText: '',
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
                                    final openingCash = double.tryParse(
                                      openingCashController.text
                                          .replaceAll('.', '')
                                          .replaceAll(',', ''),
                                    );
                                    if (openingCash == null ||
                                        openingCash < 0) {
                                      ScaffoldMessenger.of(
                                        pageContext,
                                      ).showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                            'Nominal uang awal tidak valid.',
                                          ),
                                        ),
                                      );
                                      return;
                                    }

                                    setState(() => isSubmitting = true);
                                    try {
                                      await ref
                                          .read(
                                            currentCashierSessionProvider
                                                .notifier,
                                          )
                                          .openSession(
                                            openingCash: openingCash,
                                            openingNotes: noteController.text
                                                .trim(),
                                          );
                                      ref.invalidate(cashierSessionsProvider);
                                      if (dialogContext.mounted) {
                                        Navigator.of(dialogContext).pop();
                                      }
                                      if (pageContext.mounted) {
                                        ScaffoldMessenger.of(
                                          pageContext,
                                        ).showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              'Kasir berhasil dibuka.',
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
