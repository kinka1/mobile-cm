class StockTransaction {
  const StockTransaction({
    required this.id,
    required this.storeId,
    required this.productId,
    required this.transactionType,
    required this.quantity,
    required this.referenceType,
    this.referenceId,
    this.employeeId,
    this.notes,
    this.transactionDate,
    this.createdAt,
  });

  final int id;
  final int storeId;
  final int productId;
  final String transactionType;
  final double quantity;
  final String referenceType;
  final int? referenceId;
  final int? employeeId;
  final String? notes;
  final String? transactionDate;
  final String? createdAt;
}
