import 'package:calon_mantoe/app/theme/app_colors.dart';
import 'package:calon_mantoe/core/network/api_exception.dart';
import 'package:calon_mantoe/features/cashier/application/menu_providers.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/product_category.dart';
import 'package:calon_mantoe/features/products/application/menu_product_providers.dart';
import 'package:calon_mantoe/features/products/domain/entities/menu_product.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class ProductManagementPage extends ConsumerStatefulWidget {
  const ProductManagementPage({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  ConsumerState<ProductManagementPage> createState() =>
      _ProductManagementPageState();
}

class _ProductManagementPageState extends ConsumerState<ProductManagementPage> {
  final _searchController = TextEditingController();
  bool _showDeleted = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mutation = ref.watch(menuProductMutationProvider);

    return ColoredBox(
      color: AppColors.surface,
      child: Column(
        children: [
          _ProductTopBar(
            showDeleted: _showDeleted,
            onAdd: mutation.isLoading ? null : () => _openForm(context),
            onOpenDeleted: () => setState(() => _showDeleted = true),
            onBack: _showDeleted
                ? () => setState(() => _showDeleted = false)
                : widget.onBack,
          ),
          if (mutation.isLoading) const LinearProgressIndicator(minHeight: 2),
          Expanded(
            child: _showDeleted ? _buildDeletedList() : _buildActiveList(),
          ),
        ],
      ),
    );
  }

  Widget _buildActiveList() {
    final products = ref.watch(menuProductsProvider);
    final categories = ref.watch(posCategoriesProvider);
    final filter = ref.watch(menuProductFilterProvider);
    final mutation = ref.watch(menuProductMutationProvider);

    return RefreshIndicator(
      onRefresh: () async => ref.refresh(menuProductsProvider.future),
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          _ProductFilters(
            searchController: _searchController,
            filter: filter,
            categories: categories.value ?? const [],
            onSearch: (value) =>
                ref.read(menuProductFilterProvider.notifier).setSearch(value),
            onCategory: (value) =>
                ref.read(menuProductFilterProvider.notifier).setCategory(value),
            onActive: (value) =>
                ref.read(menuProductFilterProvider.notifier).setActive(value),
          ),
          const SizedBox(height: 16),
          products.when(
            data: (result) => _ProductList(
              products: result.items,
              currentPage: result.currentPage,
              lastPage: result.lastPage,
              total: result.total,
              categories: categories.value ?? const [],
              onEdit: mutation.isLoading
                  ? null
                  : (product) => _openForm(context, product: product),
              onDelete: mutation.isLoading ? null : _deleteProduct,
              onPage: (page) =>
                  ref.read(menuProductFilterProvider.notifier).setPage(page),
            ),
            error: (error, _) => _ProductError(
              message: error.toString(),
              onRetry: () => ref.invalidate(menuProductsProvider),
            ),
            loading: () => const Padding(
              padding: EdgeInsets.all(48),
              child: Center(child: CircularProgressIndicator()),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDeletedList() {
    final deleted = ref.watch(deletedMenuProductsProvider);
    final mutation = ref.watch(menuProductMutationProvider);

    return RefreshIndicator(
      onRefresh: () async => ref.refresh(deletedMenuProductsProvider.future),
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          deleted.when(
            data: (result) => _DeletedProductList(
              products: result.items,
              currentPage: result.currentPage,
              lastPage: result.lastPage,
              onRestore: mutation.isLoading ? null : _restoreProduct,
              onPage: (page) =>
                  ref.read(deletedProductPageProvider.notifier).setPage(page),
            ),
            error: (error, _) => _ProductError(
              message: error.toString(),
              onRetry: () => ref.invalidate(deletedMenuProductsProvider),
            ),
            loading: () => const Padding(
              padding: EdgeInsets.all(48),
              child: Center(child: CircularProgressIndicator()),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _restoreProduct(MenuProduct product) async {
    final confirmed = await _showProductConfirmDialog(
      context,
      icon: Icons.restore_from_trash_outlined,
      title: 'Pulihkan Produk',
      message:
          '${product.productName} akan dikembalikan ke daftar produk aktif '
          'dan muncul lagi di menu POS.',
      confirmLabel: 'Pulihkan',
      destructive: false,
    );
    if (!confirmed || !mounted) return;

    await ref
        .read(menuProductMutationProvider.notifier)
        .restoreProduct(product.id);
    if (!mounted) return;
    final mutation = ref.read(menuProductMutationProvider);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          mutation.hasError ? mutation.error.toString() : 'Produk dipulihkan.',
        ),
      ),
    );
  }

  Future<void> _openForm(BuildContext context, {MenuProduct? product}) async {
    MenuProduct? initialProduct = product;
    if (product != null) {
      try {
        initialProduct = await ref.read(
          menuProductDetailProvider(product.id).future,
        );
      } catch (error) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.toString())));
        return;
      }
    }
    if (!context.mounted) return;
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => _ProductFormDialog(product: initialProduct),
    );
    if (saved == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(product == null ? 'Produk dibuat.' : 'Produk diubah.'),
        ),
      );
    }
  }

  Future<void> _deleteProduct(MenuProduct product) async {
    final confirmed = await _showProductConfirmDialog(
      context,
      icon: Icons.delete_outline,
      title: 'Hapus Produk',
      message:
          '${product.productName} akan dipindahkan ke daftar produk '
          'terhapus dan masih bisa dipulihkan kembali.',
      confirmLabel: 'Hapus',
    );
    if (!confirmed || !mounted) return;

    await ref
        .read(menuProductMutationProvider.notifier)
        .deleteProduct(product.id);
    if (!mounted) return;
    final mutation = ref.read(menuProductMutationProvider);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          mutation.hasError ? mutation.error.toString() : 'Produk dihapus.',
        ),
      ),
    );
  }
}

class _ProductTopBar extends StatelessWidget {
  const _ProductTopBar({
    required this.showDeleted,
    required this.onAdd,
    required this.onOpenDeleted,
    required this.onBack,
  });

  final bool showDeleted;
  final VoidCallback? onAdd;
  final VoidCallback onOpenDeleted;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Container(
        height: 72,
        color: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 22),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 600;
            return Row(
              children: [
                IconButton(
                  onPressed: onBack,
                  tooltip: showDeleted ? 'Kembali ke daftar produk' : 'Kembali',
                  icon: const Icon(Icons.arrow_back, color: AppColors.ink),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    showDeleted ? 'Produk Terhapus' : 'Produk',
                    overflow: TextOverflow.ellipsis,
                    style: _productTitleStyle,
                  ),
                ),
                if (!showDeleted) ...[
                  IconButton(
                    onPressed: onOpenDeleted,
                    tooltip: 'Produk terhapus',
                    icon: const Icon(
                      Icons.delete_sweep_outlined,
                      color: AppColors.muted,
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (compact)
                    IconButton.filled(
                      onPressed: onAdd,
                      tooltip: 'Tambah Produk',
                      style: IconButton.styleFrom(
                        backgroundColor: AppColors.red,
                      ),
                      icon: const Icon(Icons.add),
                    )
                  else
                    FilledButton.icon(
                      onPressed: onAdd,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.red,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 16,
                        ),
                      ),
                      icon: const Icon(Icons.add),
                      label: const Text('Tambah Produk'),
                    ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ProductFilters extends StatelessWidget {
  const _ProductFilters({
    required this.searchController,
    required this.filter,
    required this.categories,
    required this.onSearch,
    required this.onCategory,
    required this.onActive,
  });

  final TextEditingController searchController;
  final MenuProductFilter filter;
  final List<ProductCategory> categories;
  final ValueChanged<String> onSearch;
  final ValueChanged<int?> onCategory;
  final ValueChanged<bool?> onActive;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.line),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final search = TextField(
              controller: searchController,
              onChanged: onSearch,
              textInputAction: TextInputAction.search,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                labelText: 'Cari nama produk',
                border: OutlineInputBorder(),
              ),
            );
            final category = DropdownButtonFormField<int?>(
              initialValue: filter.categoryId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Kategori',
                border: OutlineInputBorder(),
              ),
              items: [
                const DropdownMenuItem<int?>(
                  value: null,
                  child: Text('Semua kategori'),
                ),
                for (final item in categories)
                  DropdownMenuItem<int?>(
                    value: item.id,
                    child: Text(item.name, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: onCategory,
            );
            final status = DropdownButtonFormField<bool?>(
              initialValue: filter.isActive,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Status',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem<bool?>(value: null, child: Text('Semua')),
                DropdownMenuItem<bool?>(value: true, child: Text('Aktif')),
                DropdownMenuItem<bool?>(value: false, child: Text('Nonaktif')),
              ],
              onChanged: onActive,
            );

            if (constraints.maxWidth < 720) {
              return Column(
                children: [
                  search,
                  const SizedBox(height: 12),
                  category,
                  const SizedBox(height: 12),
                  status,
                ],
              );
            }
            return Row(
              children: [
                Expanded(flex: 3, child: search),
                const SizedBox(width: 12),
                Expanded(flex: 2, child: category),
                const SizedBox(width: 12),
                Expanded(flex: 2, child: status),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ProductList extends StatelessWidget {
  const _ProductList({
    required this.products,
    required this.currentPage,
    required this.lastPage,
    required this.total,
    required this.categories,
    required this.onEdit,
    required this.onDelete,
    required this.onPage,
  });

  final List<MenuProduct> products;
  final int currentPage;
  final int lastPage;
  final int total;
  final List<ProductCategory> categories;
  final ValueChanged<MenuProduct>? onEdit;
  final ValueChanged<MenuProduct>? onDelete;
  final ValueChanged<int> onPage;

  @override
  Widget build(BuildContext context) {
    return _ProductCard(
      header: _ProductCardHeader(
        title: '$total produk menu',
        page: 'Halaman $currentPage/$lastPage',
      ),
      body: products.isEmpty
          ? const _ProductEmptyState(
              icon: Icons.inventory_2_outlined,
              title: 'Belum ada produk menu',
              message: 'Tekan Tambah Produk untuk membuat menu pertama.',
            )
          : Column(
              children: [
                for (final product in products)
                  _ProductTile(
                    product: product,
                    categoryName:
                        product.categoryName ??
                        _categoryName(categories, product.categoryId),
                    onEdit: onEdit == null ? null : () => onEdit!(product),
                    onDelete: onDelete == null
                        ? null
                        : () => onDelete!(product),
                  ),
              ],
            ),
      currentPage: currentPage,
      lastPage: lastPage,
      onPage: onPage,
    );
  }
}

/// Kerangka kartu yang dipakai daftar produk aktif maupun produk terhapus.
class _ProductCard extends StatelessWidget {
  const _ProductCard({
    required this.header,
    required this.body,
    required this.currentPage,
    required this.lastPage,
    required this.onPage,
  });

  final Widget header;
  final Widget body;
  final int currentPage;
  final int lastPage;
  final ValueChanged<int> onPage;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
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
        children: [
          header,
          const Divider(height: 1, color: AppColors.line),
          body,
          const Divider(height: 1, color: AppColors.line),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                OutlinedButton(
                  onPressed: currentPage <= 1
                      ? null
                      : () => onPage(currentPage - 1),
                  child: const Text('Sebelumnya'),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: currentPage >= lastPage
                      ? null
                      : () => onPage(currentPage + 1),
                  child: const Text('Berikutnya'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ProductCardHeader extends StatelessWidget {
  const _ProductCardHeader({required this.title, required this.page});

  final String title;
  final String page;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              overflow: TextOverflow.ellipsis,
              style: _productHeadingStyle,
            ),
          ),
          Text(
            page,
            style: const TextStyle(
              color: AppColors.muted,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _ProductEmptyState extends StatelessWidget {
  const _ProductEmptyState({
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 56),
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: AppColors.surface,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: AppColors.muted, size: 30),
          ),
          const SizedBox(height: 16),
          Text(title, textAlign: TextAlign.center, style: _productHeadingStyle),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.muted,
              fontWeight: FontWeight.w600,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }
}

class _ProductAvatar extends StatelessWidget {
  const _ProductAvatar({required this.label, this.muted = false});

  final String label;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 46,
      height: 46,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: muted ? AppColors.surface : AppColors.red.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: muted ? AppColors.muted : AppColors.red,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}

class _ProductTile extends StatelessWidget {
  const _ProductTile({
    required this.product,
    required this.categoryName,
    required this.onEdit,
    required this.onDelete,
  });

  final MenuProduct product;
  final String categoryName;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 720;
        final name = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              product.productName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _productHeadingStyle,
            ),
            const SizedBox(height: 2),
            Text(
              '$categoryName · ${product.sku}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.muted,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        );
        final price = Text(
          _formatRupiah(product.sellingPrice),
          style: const TextStyle(
            color: AppColors.red,
            fontWeight: FontWeight.w800,
          ),
        );
        final status = _ProductStatusChip(isActive: product.isActive);

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              child: Row(
                children: [
                  _ProductAvatar(label: _initials(product.productName)),
                  const SizedBox(width: 14),
                  Expanded(
                    child: compact
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              name,
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  price,
                                  const SizedBox(width: 10),
                                  status,
                                ],
                              ),
                            ],
                          )
                        : Row(
                            children: [
                              Expanded(flex: 3, child: name),
                              Expanded(flex: 2, child: price),
                              Expanded(
                                flex: 2,
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: status,
                                ),
                              ),
                            ],
                          ),
                  ),
                  IconButton(
                    tooltip: 'Edit',
                    onPressed: onEdit,
                    icon: const Icon(Icons.edit_outlined, color: AppColors.ink),
                  ),
                  IconButton(
                    tooltip: 'Hapus',
                    onPressed: onDelete,
                    icon: const Icon(
                      Icons.delete_outline,
                      color: AppColors.red,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: AppColors.line),
          ],
        );
      },
    );
  }
}

class _ProductStatusChip extends StatelessWidget {
  const _ProductStatusChip({required this.isActive});

  final bool isActive;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: isActive
            ? AppColors.green.withValues(alpha: .12)
            : AppColors.surface,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        isActive ? 'Aktif' : 'Nonaktif',
        style: TextStyle(
          color: isActive ? AppColors.green : AppColors.muted,
          fontSize: 12,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _DeletedProductList extends StatelessWidget {
  const _DeletedProductList({
    required this.products,
    required this.currentPage,
    required this.lastPage,
    required this.onRestore,
    required this.onPage,
  });

  final List<MenuProduct> products;
  final int currentPage;
  final int lastPage;
  final ValueChanged<MenuProduct>? onRestore;
  final ValueChanged<int> onPage;

  @override
  Widget build(BuildContext context) {
    return _ProductCard(
      header: _ProductCardHeader(
        title: '${products.length} produk terhapus',
        page: 'Halaman $currentPage/$lastPage',
      ),
      body: products.isEmpty
          ? const _ProductEmptyState(
              icon: Icons.delete_sweep_outlined,
              title: 'Tidak ada produk terhapus',
              message:
                  'Produk yang dihapus akan muncul di sini dan bisa '
                  'dipulihkan kembali.',
            )
          : Column(
              children: [
                for (final product in products)
                  _DeletedProductTile(
                    product: product,
                    onRestore: onRestore == null
                        ? null
                        : () => onRestore!(product),
                  ),
              ],
            ),
      currentPage: currentPage,
      lastPage: lastPage,
      onPage: onPage,
    );
  }
}

class _DeletedProductTile extends StatelessWidget {
  const _DeletedProductTile({required this.product, required this.onRestore});

  final MenuProduct product;
  final VoidCallback? onRestore;

  @override
  Widget build(BuildContext context) {
    final deletedAt = _formatDeletedAt(product.deletedAt);
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 600;
        final restoreButton = OutlinedButton.icon(
          onPressed: onRestore,
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.ink,
            side: const BorderSide(color: AppColors.line),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          icon: const Icon(Icons.restore_from_trash_outlined, size: 18),
          label: const Text('Pulihkan'),
        );
        final detail = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              product.productName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _productHeadingStyle,
            ),
            const SizedBox(height: 2),
            Text(
              product.sku,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.muted,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (deletedAt != null) ...[
              const SizedBox(height: 6),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.schedule, size: 13, color: AppColors.muted),
                  const SizedBox(width: 4),
                  Text(
                    'Dihapus $deletedAt',
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ],
          ],
        );

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _ProductAvatar(
                    label: _initials(product.productName),
                    muted: true,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: compact
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              detail,
                              const SizedBox(height: 10),
                              Align(
                                alignment: Alignment.centerLeft,
                                child: restoreButton,
                              ),
                            ],
                          )
                        : detail,
                  ),
                  if (!compact) ...[const SizedBox(width: 12), restoreButton],
                ],
              ),
            ),
            const Divider(height: 1, color: AppColors.line),
          ],
        );
      },
    );
  }
}

class _ProductFormDialog extends ConsumerStatefulWidget {
  const _ProductFormDialog({this.product});

  final MenuProduct? product;

  @override
  ConsumerState<_ProductFormDialog> createState() => _ProductFormDialogState();
}

class _ProductFormDialogState extends ConsumerState<_ProductFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _priceController;
  late final TextEditingController _descriptionController;
  int? _categoryId;
  bool _isActive = true;

  bool get _isEditing => widget.product != null;

  @override
  void initState() {
    super.initState();
    final product = widget.product;
    _nameController = TextEditingController(text: product?.productName ?? '');
    _priceController = TextEditingController(
      text: product == null ? '' : product.sellingPrice.toStringAsFixed(0),
    );
    _descriptionController = TextEditingController(
      text: product?.description ?? '',
    );
    _categoryId = product?.categoryId;
    _isActive = product?.isActive ?? true;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _priceController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final categories = ref.watch(posCategoriesProvider);
    final mutation = ref.watch(menuProductMutationProvider);
    final saving = mutation.isLoading;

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
        child: _ProductModalFrame(
          child: Form(
            key: _formKey,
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
                        child: Icon(
                          _isEditing ? Icons.edit_outlined : Icons.add,
                          color: AppColors.red,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _isEditing ? 'Edit Produk' : 'Tambah Produk',
                              style: const TextStyle(
                                color: AppColors.ink,
                                fontSize: 22,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _isEditing
                                  ? 'Perbarui detail menu ini.'
                                  : 'SKU dan stok diisi otomatis oleh sistem.',
                              style: const TextStyle(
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
                    controller: _nameController,
                    enabled: !saving,
                    decoration: const InputDecoration(
                      labelText: 'Nama produk',
                      border: OutlineInputBorder(),
                    ),
                    textInputAction: TextInputAction.next,
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Nama produk wajib diisi.'
                        : null,
                  ),
                  const SizedBox(height: 16),
                  categories.when(
                    data: (items) => DropdownButtonFormField<int>(
                      initialValue: _categoryId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Kategori',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        for (final category in items)
                          DropdownMenuItem<int>(
                            value: category.id,
                            child: Text(
                              category.name,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: saving
                          ? null
                          : (value) => setState(() => _categoryId = value),
                      validator: (value) =>
                          value == null ? 'Kategori wajib dipilih.' : null,
                    ),
                    error: (error, _) => _ProductError(
                      message: error.toString(),
                      onRetry: () => ref.invalidate(posCategoriesProvider),
                    ),
                    loading: () => const LinearProgressIndicator(),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _priceController,
                    enabled: !saving,
                    decoration: const InputDecoration(
                      labelText: 'Harga jual',
                      prefixText: 'Rp ',
                      border: OutlineInputBorder(),
                    ),
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    validator: (value) => _parsePrice(value) == null
                        ? 'Harga jual wajib diisi.'
                        : null,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _descriptionController,
                    enabled: !saving,
                    decoration: const InputDecoration(
                      labelText: 'Deskripsi opsional',
                      border: OutlineInputBorder(),
                    ),
                    minLines: 2,
                    maxLines: 3,
                  ),
                  if (_isEditing) ...[
                    const SizedBox(height: 16),
                    Material(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(12),
                      clipBehavior: Clip.antiAlias,
                      child: SwitchListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 4,
                        ),
                        value: _isActive,
                        onChanged: saving
                            ? null
                            : (value) => setState(() => _isActive = value),
                        title: const Text(
                          'Produk aktif',
                          style: TextStyle(
                            color: AppColors.ink,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        subtitle: const Text(
                          'Produk nonaktif disembunyikan dari menu POS.',
                          style: TextStyle(
                            color: AppColors.muted,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                  if (mutation.hasError) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.red.withValues(alpha: .08),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.error_outline,
                            color: AppColors.red,
                            size: 18,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              mutation.error.toString(),
                              style: const TextStyle(
                                color: AppColors.red,
                                fontWeight: FontWeight.w600,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 26),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton(
                          onPressed: saving
                              ? null
                              : () => Navigator.pop(context),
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
                          onPressed: saving ? null : _save,
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.red,
                            padding: const EdgeInsets.all(16),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                          child: saving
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
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final controller = ref.read(menuProductMutationProvider.notifier);
    try {
      final product = widget.product;
      if (product == null) {
        await controller.createProduct(
          productName: _nameController.text,
          categoryId: _categoryId,
          sellingPrice: _parsePrice(_priceController.text),
          description: _descriptionController.text,
        );
      } else {
        await controller.updateProduct(
          productId: product.id,
          productName: _nameController.text,
          categoryId: _categoryId,
          sellingPrice: _parsePrice(_priceController.text),
          isActive: _isActive,
          description: _descriptionController.text,
        );
      }
      if (!mounted || ref.read(menuProductMutationProvider).hasError) return;
      Navigator.pop(context, true);
    } on ApiException catch (_) {
      // Error state is rendered from the mutation provider.
    }
  }

  double? _parsePrice(String? value) {
    final normalized = value?.replaceAll('.', '').trim();
    if (normalized == null || normalized.isEmpty) return null;
    return double.tryParse(normalized);
  }
}

/// Modal konfirmasi bergaya modal kasir, dipakai untuk hapus dan pulihkan.
Future<bool> _showProductConfirmDialog(
  BuildContext context, {
  required IconData icon,
  required String title,
  required String message,
  required String confirmLabel,
  bool destructive = true,
}) async {
  final accent = destructive ? AppColors.red : AppColors.ink;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: _ProductModalFrame(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  width: 52,
                  height: 52,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: .08),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(icon, color: accent, size: 26),
                ),
                const SizedBox(height: 18),
                Text(
                  title,
                  style: const TextStyle(
                    color: AppColors.ink,
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  message,
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontWeight: FontWeight.w600,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 26),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton(
                        onPressed: () => Navigator.pop(dialogContext, false),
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
                        onPressed: () => Navigator.pop(dialogContext, true),
                        style: FilledButton.styleFrom(
                          backgroundColor: destructive
                              ? AppColors.red
                              : AppColors.green,
                          padding: const EdgeInsets.all(16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        child: Text(confirmLabel),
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
  return confirmed ?? false;
}

/// Bingkai modal putih, menyamai `_CashierModalFrame` di fitur cashier yang
/// tidak bisa dipakai lintas library karena bersifat privat.
class _ProductModalFrame extends StatelessWidget {
  const _ProductModalFrame({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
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
      child: child,
    );
  }
}

class _ProductError extends StatelessWidget {
  const _ProductError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: onRetry, child: const Text('Coba Lagi')),
        ],
      ),
    );
  }
}

const _productTitleStyle = TextStyle(
  color: AppColors.ink,
  fontSize: 21,
  fontWeight: FontWeight.w800,
);

const _productHeadingStyle = TextStyle(
  color: AppColors.ink,
  fontSize: 16,
  fontWeight: FontWeight.w800,
);

String _initials(String name) {
  final words = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((word) => word.isNotEmpty)
      .toList(growable: false);
  if (words.isEmpty) return '?';
  if (words.length == 1) {
    final word = words.first;
    return word.substring(0, word.length >= 2 ? 2 : 1).toUpperCase();
  }
  return '${words[0][0]}${words[1][0]}'.toUpperCase();
}

String? _formatDeletedAt(String? value) {
  if (value == null || value.isEmpty) return null;
  final parsed = DateTime.tryParse(value);
  if (parsed == null) return null;
  final local = parsed.toLocal();
  String pad(int number) => number.toString().padLeft(2, '0');
  return '${pad(local.day)}/${pad(local.month)}/${local.year} '
      '${pad(local.hour)}:${pad(local.minute)}';
}

String _formatRupiah(double value) {
  final digits = value.toStringAsFixed(0);
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    final reverseIndex = digits.length - i;
    buffer.write(digits[i]);
    if (reverseIndex > 1 && reverseIndex % 3 == 1) buffer.write('.');
  }
  return 'Rp$buffer';
}

String _categoryName(List<ProductCategory> categories, int categoryId) {
  for (final category in categories) {
    if (category.id == categoryId) return category.name;
  }
  return '-';
}
