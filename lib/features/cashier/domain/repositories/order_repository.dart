import 'package:calon_mantoe/features/cashier/domain/entities/place_order_request.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_order.dart';

abstract class OrderRepository {
  /// Saves a paid order locally and queues it for sync.
  Future<PosOrder> placeOrder(PlaceOrderRequest request);

  Future<List<PosOrder>> getOrders({required int storeId});

  Future<PosOrder> getOrderDetail({required int orderId});
}
