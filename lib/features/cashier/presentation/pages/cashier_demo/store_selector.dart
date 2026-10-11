part of '../cashier_demo_page.dart';

void showStoreSelectorDialog(BuildContext pageContext, WidgetRef ref) {
  showDialog<void>(
    context: pageContext,
    builder: (dialogContext) {
      var isSwitching = false;
      return Consumer(
        builder: (context, dialogRef, _) => StatefulBuilder(
          builder: (context, setState) {
            final stores = dialogRef.watch(accessibleStoresProvider);
            final activeStoreId = dialogRef
                .watch(authControllerProvider)
                .when(
                  data: (auth) => auth.user?.currentStoreId,
                  error: (_, _) => null,
                  loading: () => null,
                );

            return Dialog(
              insetPadding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Pilih Store',
                              style: TextStyle(
                                color: AppColors.ink,
                                fontSize: 22,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: isSwitching
                                ? null
                                : () => Navigator.of(dialogContext).pop(),
                            icon: const Icon(Icons.close),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      stores.when(
                        data: (items) => items.isEmpty
                            ? const Padding(
                                padding: EdgeInsets.symmetric(vertical: 24),
                                child: Text(
                                  'Tidak ada store yang tersedia.',
                                  style: TextStyle(
                                    color: AppColors.muted,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              )
                            : Flexible(
                                child: ListView.separated(
                                  shrinkWrap: true,
                                  itemCount: items.length,
                                  separatorBuilder: (_, _) => const Divider(
                                    height: 1,
                                    color: AppColors.line,
                                  ),
                                  itemBuilder: (context, index) {
                                    final store = items[index];
                                    final selected = store.id == activeStoreId;
                                    return ListTile(
                                      enabled: !isSwitching,
                                      leading: Icon(
                                        selected
                                            ? Icons.radio_button_checked
                                            : Icons.radio_button_unchecked,
                                        color: selected
                                            ? AppColors.red
                                            : AppColors.muted,
                                      ),
                                      title: Text(
                                        store.name,
                                        style: const TextStyle(
                                          color: AppColors.ink,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                      subtitle: Text(
                                        [
                                          store.code,
                                          if (store.address != null &&
                                              store.address!.isNotEmpty)
                                            store.address!,
                                        ].join(' - '),
                                      ),
                                      onTap: selected
                                          ? () => Navigator.of(
                                              dialogContext,
                                            ).pop()
                                          : () async {
                                              setState(
                                                () => isSwitching = true,
                                              );
                                              try {
                                                await _switchStore(
                                                  dialogRef,
                                                  store: store,
                                                );
                                                if (dialogContext.mounted) {
                                                  Navigator.of(
                                                    dialogContext,
                                                  ).pop();
                                                }
                                                if (pageContext.mounted) {
                                                  ScaffoldMessenger.of(
                                                    pageContext,
                                                  ).showSnackBar(
                                                    SnackBar(
                                                      content: Text(
                                                        'Store diganti ke ${store.name}.',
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
                                                      content: Text(
                                                        error.toString(),
                                                      ),
                                                    ),
                                                  );
                                                }
                                                if (context.mounted) {
                                                  setState(
                                                    () => isSwitching = false,
                                                  );
                                                }
                                              }
                                            },
                                    );
                                  },
                                ),
                              ),
                        error: (error, _) => Column(
                          children: [
                            Text(error.toString(), textAlign: TextAlign.center),
                            const SizedBox(height: 12),
                            OutlinedButton(
                              onPressed: () => dialogRef.invalidate(
                                accessibleStoresProvider,
                              ),
                              child: const Text('Coba Lagi'),
                            ),
                          ],
                        ),
                        loading: () => const Padding(
                          padding: EdgeInsets.all(24),
                          child: Center(child: CircularProgressIndicator()),
                        ),
                      ),
                      if (isSwitching) ...[
                        const SizedBox(height: 14),
                        const LinearProgressIndicator(),
                      ],
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      );
    },
  );
}

Future<void> _switchStore(WidgetRef ref, {required AuthStore store}) async {
  final blocker = pendingSyncBlocker(ref.read(syncControllerProvider));
  if (blocker != null) throw ApiException(blocker);
  await ref
      .read(authControllerProvider.notifier)
      .switchStore(storeId: store.id);
  ref.read(cartControllerProvider.notifier).resetLocal();
  ref.read(posMenuFilterProvider.notifier).reset();
  ref.invalidate(currentCashierSessionProvider);
  ref.invalidate(cashierSessionsProvider);
  ref.invalidate(posCategoriesProvider);
  ref.invalidate(posMenuProductsProvider);
  ref.invalidate(posOrdersProvider);
  ref.invalidate(stockReportProvider);
}
