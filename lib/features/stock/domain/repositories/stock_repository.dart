import 'package:calon_mantoe/features/stock/domain/entities/stock_item.dart';
import 'package:calon_mantoe/features/stock/domain/entities/stock_transaction.dart';

abstract class StockRepository {
  Future<StockResult> getStockReport({
    int? storeId,
    int? categoryId,
    int? productId,
    bool? lowStockOnly,
    String? search,
    int page = 1,
    int perPage = 15,
  });

  Future<StockTransaction> createStockTransaction({
    required int productId,
    int? storeId,
    required String transactionType,
    required double quantity,
    String referenceType = 'adjustment',
    int? referenceId,
    int? employeeId,
    String? notes,
    String? transactionDate,
  });

  Future<StockItem> createIngredient({
    required int storeId,
    required String productName,
    required String sku,
    required int categoryId,
    required String unitOfMeasure,
    required double currentStock,
    double minimumStock = 0,
    double costPrice = 0,
    String? description,
  });
}
