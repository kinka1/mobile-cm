class MenuProduct {
  const MenuProduct({
    required this.id,
    required this.storeId,
    required this.productName,
    required this.sku,
    required this.categoryId,
    required this.productType,
    required this.unitOfMeasure,
    required this.sellingPrice,
    required this.isActive,
    this.description,
    this.categoryName,
    this.createdAt,
    this.updatedAt,
    this.deletedAt,
  });

  final int id;
  final int storeId;
  final String productName;
  final String sku;
  final int categoryId;
  final String productType;
  final String unitOfMeasure;
  final double sellingPrice;
  final bool isActive;
  final String? description;
  final String? categoryName;
  final String? createdAt;
  final String? updatedAt;
  final String? deletedAt;
}

class MenuProductResult {
  const MenuProductResult({
    required this.items,
    required this.currentPage,
    required this.lastPage,
    required this.perPage,
    required this.total,
  });

  const MenuProductResult.empty()
    : items = const [],
      currentPage = 1,
      lastPage = 1,
      perPage = 15,
      total = 0;

  final List<MenuProduct> items;
  final int currentPage;
  final int lastPage;
  final int perPage;
  final int total;
}
