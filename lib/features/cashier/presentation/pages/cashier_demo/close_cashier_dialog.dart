part of '../cashier_demo_page.dart';

void _showCloseCashierDialog(
  BuildContext pageContext, {
  required WidgetRef ref,
}) {
  final closingCashController = TextEditingController();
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
                      'Tutup Kasir',
                      style: TextStyle(
                        color: AppColors.ink,
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Masukkan jumlah uang aktual di kasir sebelum menutup sesi.',
                      style: TextStyle(
                        color: AppColors.muted,
                        fontWeight: FontWeight.w600,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 26),
                    TextField(
                      controller: closingCashController,
                      keyboardType: TextInputType.number,
                      inputFormatters: const [_RupiahInputFormatter()],
                      enabled: !isSubmitting,
                      decoration: const InputDecoration(
                        hintText: 'Jumlah Uang Aktual',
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
                                    final closingCash = double.tryParse(
                                      closingCashController.text.replaceAll(
                                        '.',
                                        '',
                                      ),
                                    );
                                    if (closingCash == null ||
                                        closingCash < 0) {
                                      ScaffoldMessenger.of(
                                        pageContext,
                                      ).showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                            'Nominal uang aktual tidak valid.',
                                          ),
                                        ),
                                      );
                                      return;
                                    }

                                    setState(() => isSubmitting = true);
                                    try {
                                      final queued = await ref
                                          .read(
                                            currentCashierSessionProvider
                                                .notifier,
                                          )
                                          .closeSession(
                                            closingCash: closingCash,
                                            closingNotes: noteController.text,
                                          );
                                      ref.invalidate(cashierSessionsProvider);
                                      if (dialogContext.mounted) {
                                        Navigator.of(dialogContext).pop();
                                      }
                                      if (pageContext.mounted) {
                                        ScaffoldMessenger.of(
                                          pageContext,
                                        ).showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              queued > 0
                                                  ? '$queued data belum terkirim. Data akan dikirim otomatis saat jaringan tersedia.'
                                                  : 'Kasir berhasil ditutup.',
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
