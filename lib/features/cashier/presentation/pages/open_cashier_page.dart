import 'package:calon_mantoe/app/theme/app_colors.dart';
import 'package:calon_mantoe/features/auth/application/auth_providers.dart';
import 'package:calon_mantoe/features/cashier/application/cashier_session_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class OpenCashierPage extends ConsumerStatefulWidget {
  const OpenCashierPage({super.key});

  @override
  ConsumerState<OpenCashierPage> createState() => _OpenCashierPageState();
}

class _OpenCashierPageState extends ConsumerState<OpenCashierPage> {
  final _openingCashController = TextEditingController(text: '500000');
  final _notesController = TextEditingController();

  @override
  void dispose() {
    _openingCashController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(currentCashierSessionProvider);
    final auth = ref.watch(authControllerProvider).value;
    final user = auth?.user;

    ref.listen(currentCashierSessionProvider, (_, next) {
      next.whenOrNull(
        error: (error, _) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(error.toString())));
        },
      );
    });

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(
              child: ColoredBox(color: Colors.black.withValues(alpha: .06)),
            ),
            Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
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
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              const Expanded(
                                child: Text(
                                  'Buka Kasir',
                                  style: TextStyle(
                                    color: AppColors.ink,
                                    fontSize: 22,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: 'Keluar',
                                onPressed: () => ref
                                    .read(authControllerProvider.notifier)
                                    .logout(),
                                icon: const Icon(Icons.logout),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Halo ${user?.name ?? 'Kasir'}, masukkan modal awal untuk membuka kasir toko ini.',
                            style: const TextStyle(
                              color: AppColors.muted,
                              fontWeight: FontWeight.w600,
                              height: 1.4,
                            ),
                          ),
                          const SizedBox(height: 26),
                          TextField(
                            controller: _openingCashController,
                            keyboardType: TextInputType.number,
                            enabled: !session.isLoading,
                            decoration: const InputDecoration(
                              hintText: 'Jumlah Uang Awal',
                              prefixText: 'Rp ',
                              border: OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: 16),
                          TextField(
                            controller: _notesController,
                            enabled: !session.isLoading,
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
                                  onPressed: session.isLoading
                                      ? null
                                      : () => ref
                                            .read(
                                              authControllerProvider.notifier,
                                            )
                                            .logout(),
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
                                  onPressed: session.isLoading
                                      ? null
                                      : _openCashier,
                                  style: FilledButton.styleFrom(
                                    backgroundColor: AppColors.red,
                                    padding: const EdgeInsets.all(16),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                  ),
                                  child: session.isLoading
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
            ),
          ],
        ),
      ),
    );
  }

  void _openCashier() {
    final value = _openingCashController.text
        .replaceAll('.', '')
        .replaceAll(',', '');
    final openingCash = double.tryParse(value);
    if (openingCash == null || openingCash < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nominal uang awal tidak valid.')),
      );
      return;
    }

    ref
        .read(currentCashierSessionProvider.notifier)
        .openSession(
          openingCash: openingCash,
          openingNotes: _notesController.text.trim(),
        );
  }
}
