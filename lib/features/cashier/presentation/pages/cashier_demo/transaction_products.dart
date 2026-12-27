part of '../cashier_demo_page.dart';

class TransactionScreen extends ConsumerWidget {
  const TransactionScreen({
    super.key,
    required this.onOpen,
    required this.onPay,
  });

  final ValueChanged<CashierScreen> onOpen;
  final VoidCallback onPay;

  Future<void> _refresh(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(menuRefreshControllerProvider.notifier).refresh();
    } on ApiException catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(error.message)));
    } catch (error, stackTrace) {
      AppLogger.error('MENU', 'Gagal menyegarkan menu', '$error\n$stackTrace');
      messenger.showSnackBar(
        const SnackBar(content: Text('Gagal memperbarui menu. Coba lagi.')),
      );
    }
    ref.invalidate(currentCashierSessionProvider);
    await ref.read(cartControllerProvider.notifier).load(force: true);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wide = MediaQuery.sizeOf(context).width >= 1000;
    final productPane = _ProductPane(onOpen: onOpen);
    // On a tablet the sync status shares the row with Hapus. On a narrower
    // screen the cart sits below the products, so the status keeps its own
    // strip at the top, where the cashier sees it.
    final cartPane = _CartPane(
      onOpen: onOpen,
      onPay: onPay,
      showSyncStatus: wide,
    );

    return SafeArea(
      child: Column(
        children: [
          if (!wide)
            const Padding(
              padding: EdgeInsets.fromLTRB(24, 6, 24, 0),
              child: Align(
                alignment: Alignment.centerRight,
                child: SyncStatusIndicator(),
              ),
            ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) => RefreshIndicator(
                onRefresh: () => _refresh(context, ref),
                child: wide
                    ? SingleChildScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        child: SizedBox(
                          height: constraints.maxHeight,
                          child: Row(
                            children: [
                              Expanded(flex: 3, child: productPane),
                              const VerticalDivider(
                                width: 1,
                                color: AppColors.line,
                              ),
                              Expanded(flex: 2, child: cartPane),
                            ],
                          ),
                        ),
                      )
                    : ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: [
                          SizedBox(height: 560, child: productPane),
                          const Divider(height: 1, color: AppColors.line),
                          SizedBox(height: 390, child: cartPane),
                        ],
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProductPane extends ConsumerStatefulWidget {
  const _ProductPane({required this.onOpen});

  final ValueChanged<CashierScreen> onOpen;

  @override
  ConsumerState<_ProductPane> createState() => _ProductPaneState();
}

class _ProductPaneState extends ConsumerState<_ProductPane> {
  var _selectedTab = 1;
  var _manualDigits = '';

  double get _manualAmount {
    if (_manualDigits.isEmpty) return 0;
    return double.tryParse(_manualDigits) ?? 0;
  }

  @override
  Widget build(BuildContext context) {
    final categories = ref.watch(posCategoriesProvider);
    final menuFilter = ref.watch(posMenuFilterProvider);
    final selectedCategoryId = menuFilter.categoryId;
    final products = ref.watch(posMenuProductsProvider);
    final auth = ref
        .watch(authControllerProvider)
        .when(data: (auth) => auth, error: (_, _) => null, loading: () => null);
    final userName = auth?.user?.name ?? '-';

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 14, 24, 18),
          child: Row(
            children: [
              const SizedBox(width: 10),
              const Icon(
                Icons.account_circle_outlined,
                color: AppColors.red,
                size: 42,
              ),
              const SizedBox(width: 12),
              _TwoLineTitle(title: userName, subtitle: 'Kasir'),
              const SizedBox(width: 24),
              Expanded(
                child: _SearchField(
                  hint: 'Cari Produk',
                  onChanged: (value) =>
                      ref.read(posMenuFilterProvider.notifier).setSearch(value),
                ),
              ),
              const SizedBox(width: 18),
              IconButton(
                onPressed: () {},
                icon: const Icon(Icons.qr_code_scanner),
              ),
              IconButton(
                onPressed: () => widget.onOpen(CashierScreen.cart),
                icon: const Icon(Icons.receipt_long_outlined),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: _ManualProductTabs(
            selectedIndex: _selectedTab,
            onSelected: (index) => setState(() => _selectedTab = index),
          ),
        ),
        const SizedBox(height: 10),
        if (_selectedTab == 1)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: _CategoryChips(
              categories: categories,
              selectedCategoryId: selectedCategoryId,
              onSelected: (categoryId) {
                if (selectedCategoryId == categoryId) {
                  ref.invalidate(posMenuProductsProvider);
                  return;
                }
                ref
                    .read(posMenuFilterProvider.notifier)
                    .selectCategory(categoryId);
              },
              onRetry: () => ref.invalidate(posCategoriesProvider),
            ),
          ),
        if (_selectedTab == 1) const SizedBox(height: 12),
        Expanded(
          child: switch (_selectedTab) {
            0 => _ManualProductPad(
              amount: _manualAmount,
              onDigit: _appendManualDigit,
              onClear: () => setState(() => _manualDigits = ''),
              onBackspace: _backspaceManualDigit,
              onAdd: _manualAmount <= 0 ? null : _addManualItem,
            ),
            1 => products.when(
              data: (items) => _ProductList(products: items),
              error: (error, _) => _ProductLoadError(
                message: error.toString(),
                onRetry: () => ref.invalidate(posMenuProductsProvider),
              ),
              loading: () => const _ProductLoadingList(),
            ),
            _ => const _ProductLoadError(
              message: 'Favorit belum tersedia.',
              onRetry: null,
            ),
          },
        ),
      ],
    );
  }

  void _appendManualDigit(String value) {
    setState(() {
      final next = '$_manualDigits$value'.replaceFirst(RegExp(r'^0+'), '');
      _manualDigits = next.isEmpty ? '0' : next;
    });
  }

  void _backspaceManualDigit() {
    if (_manualDigits.isEmpty) return;
    setState(
      () =>
          _manualDigits = _manualDigits.substring(0, _manualDigits.length - 1),
    );
  }

  Future<void> _addManualItem() async {
    final description = await _showManualDescriptionDialog(context);
    if (description == null) return;
    try {
      await ref
          .read(cartControllerProvider.notifier)
          .addCustomItem(name: description, unitPrice: _manualAmount);
      if (!mounted) return;
      setState(() => _manualDigits = '');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$description ditambahkan'),
          duration: const Duration(milliseconds: 900),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }
}

class _ManualProductTabs extends StatelessWidget {
  const _ManualProductTabs({
    required this.selectedIndex,
    required this.onSelected,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    const labels = ['Manual', 'Produk', 'Favorit'];
    return Container(
      height: 46,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.tabsTrack,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        children: [
          for (final (index, label) in labels.indexed)
            Expanded(
              child: InkWell(
                onTap: () => onSelected(index),
                borderRadius: BorderRadius.circular(6),
                child: Container(
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selectedIndex == index
                        ? Colors.white
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    label,
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      color: selectedIndex == index
                          ? AppColors.ink
                          : AppColors.muted,
                      fontSize: 15,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ManualProductPad extends StatelessWidget {
  const _ManualProductPad({
    required this.amount,
    required this.onDigit,
    required this.onClear,
    required this.onBackspace,
    required this.onAdd,
  });

  final double amount;
  final ValueChanged<String> onDigit;
  final VoidCallback onClear;
  final VoidCallback onBackspace;
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    final hasAmount = amount > 0;
    return Container(
      color: AppColors.keypadSurface,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 18, 24, 24),
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.line),
                boxShadow: const [
                  BoxShadow(
                    color: AppColors.cardShadow,
                    blurRadius: 18,
                    offset: Offset(0, 8),
                  ),
                ],
              ),
              child: Align(
                alignment: Alignment.centerRight,
                child: Text(
                  _formatRupiah(amount),
                  style: TextStyle(
                    fontSize: hasAmount ? 32 : 28,
                    fontWeight: FontWeight.w900,
                    color: hasAmount ? AppColors.red : AppColors.ink,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    flex: 3,
                    child: _ManualKeyGrid(onDigit: onDigit, onClear: onClear),
                  ),
                  const SizedBox(width: 14),
                  SizedBox(
                    width: 150,
                    child: Column(
                      children: [
                        SizedBox(
                          height: 70,
                          width: double.infinity,
                          child: _ManualKey(
                            onTap: onBackspace,
                            backgroundColor: Colors.white,
                            child: const Icon(
                              Icons.backspace_outlined,
                              color: AppColors.ink,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Expanded(
                          child: _ManualKey(
                            onTap: onAdd,
                            backgroundColor: hasAmount
                                ? AppColors.red
                                : AppColors.keypadKey,
                            borderColor: hasAmount
                                ? AppColors.red
                                : AppColors.line,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.add_shopping_cart_outlined,
                                  color: hasAmount
                                      ? Colors.white
                                      : AppColors.muted,
                                  size: 34,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Tambah',
                                  style: TextStyle(
                                    color: hasAmount
                                        ? Colors.white
                                        : AppColors.muted,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ManualKeyGrid extends StatelessWidget {
  const _ManualKeyGrid({required this.onDigit, required this.onClear});

  final ValueChanged<String> onDigit;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final keys = ['1', '2', '3', '4', '5', '6', '7', '8', '9', '0', '000', 'C'];
    return GridView.builder(
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 2.7,
      ),
      itemCount: keys.length,
      itemBuilder: (context, index) {
        final key = keys[index];
        final isClear = key == 'C';
        return _ManualKey(
          onTap: isClear ? onClear : () => onDigit(key),
          backgroundColor: Colors.white,
          child: Text(
            key,
            style: TextStyle(
              fontSize: key == '000' ? 22 : 24,
              fontWeight: FontWeight.w800,
              color: isClear ? AppColors.red : AppColors.ink,
            ),
          ),
        );
      },
    );
  }
}

class _ManualKey extends StatelessWidget {
  const _ManualKey({
    required this.child,
    required this.onTap,
    this.backgroundColor = AppColors.keypadKey,
    this.borderColor = AppColors.line,
  });

  final Widget child;
  final VoidCallback? onTap;
  final Color backgroundColor;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: onTap == null ? AppColors.keypadKey : backgroundColor,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: borderColor),
          boxShadow: onTap == null
              ? const []
              : const [
                  BoxShadow(
                    color: AppColors.keyShadow,
                    blurRadius: 10,
                    offset: Offset(0, 4),
                  ),
                ],
        ),
        child: child,
      ),
    );
  }
}

Future<String?> _showManualDescriptionDialog(BuildContext context) async {
  final controller = TextEditingController();
  final formKey = GlobalKey<FormState>();
  final result = await showDialog<String>(
    context: context,
    builder: (context) {
      void submit() {
        if (!formKey.currentState!.validate()) return;
        Navigator.pop(context, controller.text.trim());
      }

      return Dialog(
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
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 46,
                          height: 46,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: AppColors.red.withValues(alpha: .08),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(
                            Icons.edit_note,
                            color: AppColors.red,
                          ),
                        ),
                        const SizedBox(width: 14),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Deskripsi Produk',
                                style: TextStyle(
                                  color: AppColors.ink,
                                  fontSize: 22,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              SizedBox(height: 4),
                              Text(
                                'Nama ini yang tampil di keranjang dan struk.',
                                style: TextStyle(
                                  color: AppColors.muted,
                                  fontWeight: FontWeight.w600,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 26),
                    TextFormField(
                      controller: controller,
                      autofocus: true,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.done,
                      maxLength: TextLimits.itemName,
                      decoration: const InputDecoration(
                        hintText: 'Deskripsi',
                        border: OutlineInputBorder(),
                        counterText: '',
                      ),
                      validator: (value) =>
                          value == null || value.trim().isEmpty
                          ? 'Deskripsi produk wajib diisi.'
                          : null,
                      onFieldSubmitted: (_) => submit(),
                    ),
                    const SizedBox(height: 26),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton(
                            onPressed: () => Navigator.pop(context),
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
                            onPressed: submit,
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.red,
                              padding: const EdgeInsets.all(16),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                            child: const Text('Simpan'),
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
  return result;
}

class _CategoryChips extends StatelessWidget {
  const _CategoryChips({
    required this.categories,
    required this.selectedCategoryId,
    required this.onSelected,
    required this.onRetry,
  });

  final AsyncValue<List<ProductCategory>> categories;
  final int? selectedCategoryId;
  final ValueChanged<int?> onSelected;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 42,
      child: categories.when(
        data: (items) => ListView(
          scrollDirection: Axis.horizontal,
          children: [
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilterChip(
                label: const Text('Semua'),
                selected: selectedCategoryId == null,
                onSelected: (_) => onSelected(null),
              ),
            ),
            for (final category in items)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: FilterChip(
                  label: Text(category.name),
                  selected: selectedCategoryId == category.id,
                  onSelected: (_) => onSelected(category.id),
                ),
              ),
          ],
        ),
        error: (error, _) => Row(
          children: [
            const Icon(Icons.info_outline, size: 18, color: AppColors.muted),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'Kategori tidak dapat dimuat.',
                style: TextStyle(
                  color: AppColors.muted,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            TextButton(onPressed: onRetry, child: const Text('Coba Lagi')),
          ],
        ),
        loading: () => const Align(
          alignment: Alignment.centerLeft,
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      ),
    );
  }
}

class _ProductList extends ConsumerWidget {
  const _ProductList({required this.products});

  final List<Product> products;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (products.isEmpty) {
      return const Center(
        child: Text(
          'Produk belum tersedia.',
          style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      itemCount: products.length,
      separatorBuilder: (_, _) =>
          const Divider(height: 28, color: AppColors.line),
      itemBuilder: (context, index) => _ProductRow(
        product: products[index],
        onTap: () async {
          final product = products[index];
          try {
            final modifiers = product.modifiers.isEmpty
                ? const <PosModifier>[]
                : await _showProductModifierDialog(context, product);
            if (modifiers == null) return;
            await ref
                .read(cartControllerProvider.notifier)
                .addProduct(product, modifiers: modifiers);
            if (!context.mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('${product.name} ditambahkan'),
                duration: const Duration(milliseconds: 800),
              ),
            );
          } catch (error) {
            if (!context.mounted) return;
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text(error.toString())));
          }
        },
      ),
    );
  }
}

class _ProductLoadingList extends StatelessWidget {
  const _ProductLoadingList();

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      itemCount: 4,
      separatorBuilder: (_, _) =>
          const Divider(height: 28, color: AppColors.line),
      itemBuilder: (context, index) => const Row(
        children: [
          SizedBox(
            width: 62,
            height: 62,
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          ),
          SizedBox(width: 16),
          Expanded(child: LinearProgressIndicator()),
        ],
      ),
    );
  }
}

class _ProductLoadError extends StatelessWidget {
  const _ProductLoadError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.ink,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: onRetry,
                child: const Text('Coba Lagi'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
