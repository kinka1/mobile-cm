part of '../stock_page.dart';

void _showAddIngredientDialog(
  BuildContext pageContext, {
  required WidgetRef ref,
}) {
  final nameController = TextEditingController();
  final currentStockController = TextEditingController();
  final minimumStockController = TextEditingController(text: '0');
  final costPriceController = TextEditingController(text: '0');
  final descriptionController = TextEditingController();
  const units = ['gram', 'ml', 'pcs'];
  var unit = units.first;
  int? categoryId;

  showDialog<void>(
    context: pageContext,
    builder: (dialogContext) {
      var isSubmitting = false;
      return Consumer(
        builder: (context, dialogRef, _) {
          final categories = dialogRef.watch(posCategoriesProvider);
          return StatefulBuilder(
            builder: (context, setState) => Dialog(
              backgroundColor: Colors.transparent,
              elevation: 0,
              insetPadding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 560,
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
                        const Text(
                          'Tambah Ingredient',
                          style: TextStyle(
                            color: AppColors.ink,
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'Bahan aktif akan dibuat untuk store yang sedang digunakan.',
                          style: TextStyle(
                            color: AppColors.muted,
                            fontWeight: FontWeight.w600,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 24),
                        TextField(
                          controller: nameController,
                          enabled: !isSubmitting,
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(
                            hintText: 'Nama bahan',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 14),
                        categories.when(
                          data: (items) => DropdownButtonFormField<int>(
                            initialValue: categoryId,
                            decoration: const InputDecoration(
                              hintText: 'Pilih kategori',
                              border: OutlineInputBorder(),
                            ),
                            items: [
                              for (final category in items)
                                DropdownMenuItem(
                                  value: category.id,
                                  child: Text(category.name),
                                ),
                            ],
                            onChanged: isSubmitting
                                ? null
                                : (value) => setState(() => categoryId = value),
                          ),
                          error: (error, _) => Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(error.toString()),
                              const SizedBox(height: 8),
                              OutlinedButton(
                                onPressed: () =>
                                    dialogRef.invalidate(posCategoriesProvider),
                                child: const Text('Muat Ulang Kategori'),
                              ),
                            ],
                          ),
                          loading: () => const Padding(
                            padding: EdgeInsets.all(16),
                            child: Center(child: CircularProgressIndicator()),
                          ),
                        ),
                        const SizedBox(height: 14),
                        DropdownButtonFormField<String>(
                          initialValue: unit,
                          decoration: const InputDecoration(
                            hintText: 'Satuan',
                            border: OutlineInputBorder(),
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: 'gram',
                              child: Text('gram'),
                            ),
                            DropdownMenuItem(value: 'ml', child: Text('ml')),
                            DropdownMenuItem(value: 'pcs', child: Text('pcs')),
                          ],
                          onChanged: isSubmitting
                              ? null
                              : (value) => setState(() => unit = value ?? unit),
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: currentStockController,
                          enabled: !isSubmitting,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            hintText: 'Stok saat ini',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: minimumStockController,
                          enabled: !isSubmitting,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            hintText: 'Minimum stok',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: costPriceController,
                          enabled: !isSubmitting,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            hintText: 'Harga modal',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: descriptionController,
                          enabled: !isSubmitting,
                          minLines: 2,
                          maxLines: 4,
                          decoration: const InputDecoration(
                            hintText: 'Deskripsi (opsional)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 24),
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
                                        final currentStock = _parseStockInput(
                                          currentStockController.text,
                                        );
                                        final minimumStock =
                                            _parseStockInput(
                                              minimumStockController.text,
                                            ) ??
                                            0;
                                        final costPrice =
                                            _parseStockInput(
                                              costPriceController.text,
                                            ) ??
                                            0;
                                        setState(() => isSubmitting = true);
                                        try {
                                          await dialogRef
                                              .read(
                                                stockIngredientControllerProvider
                                                    .notifier,
                                              )
                                              .createIngredient(
                                                productName:
                                                    nameController.text,
                                                categoryId: categoryId,
                                                unitOfMeasure: unit,
                                                currentStock: currentStock,
                                                minimumStock: minimumStock,
                                                costPrice: costPrice,
                                                description:
                                                    descriptionController.text,
                                              );
                                          dialogRef
                                              .read(
                                                stockFilterProvider.notifier,
                                              )
                                              .setPage(1);
                                          dialogRef.invalidate(
                                            stockReportProvider,
                                          );
                                          if (dialogContext.mounted) {
                                            Navigator.of(dialogContext).pop();
                                          }
                                          if (pageContext.mounted) {
                                            ScaffoldMessenger.of(
                                              pageContext,
                                            ).showSnackBar(
                                              const SnackBar(
                                                content: Text(
                                                  'Ingredient berhasil ditambahkan.',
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
                                            setState(
                                              () => isSubmitting = false,
                                            );
                                          }
                                        }
                                      },
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppColors.red,
                                  padding: const EdgeInsets.all(16),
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
    },
  );
}
