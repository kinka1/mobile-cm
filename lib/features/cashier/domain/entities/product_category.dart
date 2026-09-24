class ProductCategory {
  const ProductCategory({
    required this.id,
    required this.storeId,
    required this.name,
    this.description,
  });

  final int id;
  final int storeId;
  final String name;
  final String? description;
}
