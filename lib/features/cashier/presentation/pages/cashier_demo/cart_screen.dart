part of '../cashier_demo_page.dart';

class CartScreen extends ConsumerStatefulWidget {
  const CartScreen({
    super.key,
    required this.onBack,
    required this.onSelectedCart,
  });

  final VoidCallback onBack;
  final VoidCallback onSelectedCart;

  @override
  ConsumerState<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends ConsumerState<CartScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(_loadCarts);
  }

  Future<void> _loadCarts() async {
    try {
      await ref.read(cartControllerProvider.notifier).load(force: true);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cart = ref.watch(cartControllerProvider);
    final cartController = ref.read(cartControllerProvider.notifier);

    return SafeArea(
      child: Column(
        children: [
          _TopBar(title: 'Keranjang', back: true, onBack: widget.onBack),
          if (cart.isLoading) const LinearProgressIndicator(minHeight: 2),
          Expanded(
            child: cart.carts.isEmpty && !cart.isLoading
                ? const _CenteredMessage(
                    message: 'Belum ada card pesanan aktif.',
                  )
                : RefreshIndicator(
                    onRefresh: () => cartController.load(force: true),
                    child: ListView.separated(
                      padding: const EdgeInsets.all(24),
                      itemCount: cart.carts.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final savedCart = cart.carts[index];
                        return _SavedCartTile(
                          cart: savedCart,
                          onTap: () async {
                            try {
                              await cartController.selectCart(savedCart.id);
                              if (!context.mounted) return;
                              widget.onSelectedCart();
                            } catch (error) {
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(error.toString())),
                              );
                            }
                          },
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _SavedCartTile extends StatelessWidget {
  const _SavedCartTile({required this.cart, required this.onTap});

  final PosCart cart;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final previewItems = cart.items.take(3).toList(growable: false);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.line),
          boxShadow: const [
            BoxShadow(
              color: AppColors.cardShadow,
              blurRadius: 18,
              offset: Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    cart.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _Styles.heading,
                  ),
                ),
                Text(_formatRupiah(cart.totalAmount), style: _Styles.heading),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '${cart.totalQuantity} item aktif',
              style: const TextStyle(
                color: AppColors.muted,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (previewItems.isNotEmpty) ...[
              const SizedBox(height: 14),
              for (final item in previewItems)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          item.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      Text('x${item.quantity}'),
                    ],
                  ),
                ),
              if (cart.items.length > previewItems.length)
                Text(
                  '+${cart.items.length - previewItems.length} item lainnya',
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CartPane extends ConsumerStatefulWidget {
  const _CartPane({
    required this.onOpen,
    required this.onPay,
    this.showSyncStatus = false,
  });

  final ValueChanged<CashierScreen> onOpen;
  final VoidCallback onPay;

  /// Shows the sync status at the start of the row with Hapus.
  final bool showSyncStatus;

  @override
  ConsumerState<_CartPane> createState() => _CartPaneState();
}

class _CartPaneState extends ConsumerState<_CartPane> {
  @override
  void initState() {
    super.initState();
    Future.microtask(_loadCart);
  }

  Future<void> _loadCart() async {
    try {
      await ref.read(cartControllerProvider.notifier).load();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cart = ref.watch(cartControllerProvider);
    final cartController = ref.read(cartControllerProvider.notifier);
    final cartLocked = cart.isSaving || cart.isCheckingOut;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 14, 24, 18),
          child: Row(
            children: [
              // The indicator shortens itself to fit what the buttons leave.
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: widget.showSyncStatus
                      ? const SyncStatusIndicator()
                      : const SizedBox.shrink(),
                ),
              ),
              IconButton(onPressed: () {}, icon: const Icon(Icons.percent)),
              IconButton(
                onPressed: () => widget.onOpen(CashierScreen.products),
                tooltip: 'Produk',
                icon: const Icon(Icons.badge_outlined),
              ),
              IconButton(
                onPressed: () {},
                icon: const Icon(Icons.account_box_outlined),
              ),
              const SizedBox(width: 12),
              OutlinedButton(
                onPressed: cart.isEmpty || cartLocked
                    ? null
                    : () async {
                        try {
                          await cartController.clear();
                        } catch (error) {
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(error.toString())),
                          );
                        }
                      },
                child: const Text('Hapus'),
              ),
            ],
          ),
        ),
        Expanded(
          child: cart.isEmpty
              ? const _EmptyCart()
              : ListView.separated(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 8,
                  ),
                  itemCount: cart.items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final item = cart.items[index];
                    return _CartLine(
                      item: item,
                      onEditNotes: cartLocked
                          ? null
                          : () async {
                              final notes = await _showItemNotesDialog(
                                context,
                                productName: item.displayName,
                                initialNotes: item.notes,
                              );
                              if (notes == null) return;
                              cartController.updateItemNotes(item, notes);
                            },
                      onDecrease: cartLocked
                          ? null
                          : () async {
                              try {
                                await cartController.decreaseItem(item);
                              } catch (error) {
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text(error.toString())),
                                );
                              }
                            },
                      onIncrease: cartLocked
                          ? null
                          : () async {
                              try {
                                await cartController.increaseItem(item);
                              } catch (error) {
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text(error.toString())),
                                );
                              }
                            },
                    );
                  },
                ),
        ),
        const Divider(thickness: 10, height: 10, color: AppColors.surface),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 14),
          child: Row(
            children: [
              Text('Total (${cart.totalQuantity})  ^', style: _Styles.heading),
              const Spacer(),
              Text(_formatRupiah(cart.totalAmount), style: _Styles.heading),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: cart.isEmpty || cart.isSaving || cart.isCheckingOut
                      ? null
                      : () async {
                          try {
                            String? cartName;
                            if (cart.selectedCartId == null) {
                              cartName = await _showCartNameDialog(context);
                              if (cartName == null) return;
                            }
                            await cartController.save(name: cartName);
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Card pesanan berhasil disimpan'),
                              ),
                            );
                          } catch (error) {
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(error.toString())),
                            );
                          }
                        },
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.all(18),
                  ),
                  child: cart.isSaving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Simpan'),
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                flex: 2,
                child: FilledButton(
                  onPressed: cart.isEmpty || cartLocked ? null : widget.onPay,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.red,
                    padding: const EdgeInsets.all(18),
                  ),
                  child: cart.isCheckingOut
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : const Text('Bayar'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _EmptyCart extends StatelessWidget {
  const _EmptyCart();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Text(
          'Tekan produk untuk menambahkan ke transaksi.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}
