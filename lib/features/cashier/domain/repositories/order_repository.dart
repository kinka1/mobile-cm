import 'package:calon_mantoe/features/cashier/data/models/create_cash_order_request.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_order.dart';

abstract class OrderRepository {
  Future<PosOrder> createCashOrder(CreateCashOrderRequest request);

  Future<List<PosOrder>> getOrders({
    required int storeId,
    String? date,
    int perPage = 100,
  });

  Future<PosOrder> getOrderDetail({required int orderId});
}
