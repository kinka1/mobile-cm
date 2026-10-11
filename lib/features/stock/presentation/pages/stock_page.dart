import 'package:calon_mantoe/app/theme/app_colors.dart';
import 'package:calon_mantoe/features/cashier/application/menu_providers.dart';
import 'package:calon_mantoe/features/stock/application/stock_providers.dart';
import 'package:calon_mantoe/features/stock/domain/entities/stock_item.dart';
import 'package:calon_mantoe/features/sync/presentation/sync_status_indicator.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

part 'stock_page/stock_adjustment_dialog.dart';
part 'stock_page/stock_add_ingredient_dialog.dart';
part 'stock_page/stock_widgets.dart';

class StockPage extends ConsumerStatefulWidget {
  const StockPage({super.key});

  @override
  ConsumerState<StockPage> createState() => _StockPageState();
}

class _StockPageState extends ConsumerState<StockPage> {
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(stockFilterProvider);
    final stocks = ref.watch(stockReportProvider);

    return Column(
      children: [
        const _StockTopBar(title: 'Stock'),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 960),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _StockFilterCard(
                        controller: _searchController,
                        lowStockOnly: filter.lowStockOnly,
                        onSearchChanged: (value) {
                          ref
                              .read(stockFilterProvider.notifier)
                              .setSearch(value);
                        },
                        onLowStockChanged: (value) {
                          ref
                              .read(stockFilterProvider.notifier)
                              .setLowStockOnly(value);
                        },
                        onAddIngredient: () =>
                            _showAddIngredientDialog(context, ref: ref),
                        onRefresh: () => ref.invalidate(stockReportProvider),
                      ),
                      const SizedBox(height: 18),
                      stocks.when(
                        data: (result) => Column(
                          children: [
                            _StockList(
                              items: result.items,
                              onAdjust: (item, type) => _showAdjustmentDialog(
                                context,
                                ref: ref,
                                item: item,
                                transactionType: type,
                              ),
                            ),
                            const SizedBox(height: 16),
                            _StockPagination(
                              result: result,
                              onPrevious: () => ref
                                  .read(stockFilterProvider.notifier)
                                  .previousPage(),
                              onNext: () => ref
                                  .read(stockFilterProvider.notifier)
                                  .nextPage(result.lastPage),
                            ),
                          ],
                        ),
                        error: (error, _) => _StockError(
                          message: error.toString(),
                          onRetry: () => ref.invalidate(stockReportProvider),
                        ),
                        loading: () => const Center(
                          child: Padding(
                            padding: EdgeInsets.all(40),
                            child: CircularProgressIndicator(),
                          ),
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
    );
  }
}
