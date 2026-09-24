class StockItem {
  const StockItem({
    required this.productId,
    required this.productName,
    required this.stockInTotal,
    required this.stockOutTotal,
    required this.currentStock,
    this.sku,
    this.storeId,
    this.storeName,
    this.categoryId,
    this.categoryName,
    this.unitOfMeasure,
    this.minimumStock,
    this.costPrice,
    this.isActive = true,
    this.productType,
    this.isLowStock = false,
    this.lastTransactionDate,
  });

  final int productId;
  final String productName;
  final double stockInTotal;
  final double stockOutTotal;
  final double currentStock;
  final String? sku;
  final int? storeId;
  final String? storeName;
  final int? categoryId;
  final String? categoryName;
  final String? unitOfMeasure;
  final double? minimumStock;
  final double? costPrice;
  final bool isActive;
  final String? productType;
  final bool isLowStock;
  final String? lastTransactionDate;
}

class StockResult {
  const StockResult({
    required this.items,
    required this.currentPage,
    required this.lastPage,
    required this.perPage,
    required this.total,
  });

  const StockResult.empty()
    : items = const [],
      currentPage = 1,
      lastPage = 1,
      perPage = 15,
      total = 0;

  final List<StockItem> items;
  final int currentPage;
  final int lastPage;
  final int perPage;
  final int total;

  bool get hasPreviousPage => currentPage > 1;

  bool get hasNextPage => currentPage < lastPage;
}
