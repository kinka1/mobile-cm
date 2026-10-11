import 'package:calon_mantoe/features/sync/domain/entities/sync_state.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_modifier.dart';

class PosOrder {
  const PosOrder({
    required this.id,
    required this.orderNumber,
    required this.subtotal,
    required this.discount,
    required this.totalAmount,
    required this.paymentMethod,
    required this.paymentStatus,
    required this.orderStatus,
    required this.details,
    this.amountPaid,
    this.changeAmount,
    this.cashierSessionId,
    this.orderType,
    this.tableLabel,
    this.customerName,
    this.createdAt,
    this.localId,
    this.clientOrderNumber,
    this.syncState = SyncState.synced,
    this.syncError,
  });

  final int id;
  final String orderNumber;
  final double subtotal;
  final double discount;
  final double totalAmount;
  final String paymentMethod;
  final String paymentStatus;
  final String orderStatus;
  final double? amountPaid;
  final double? changeAmount;
  final int? cashierSessionId;
  final String? orderType;
  final String? tableLabel;
  final String? customerName;
  final String? createdAt;
  final List<PosOrderItem> details;
  final String? localId;
  final String? clientOrderNumber;
  final SyncState syncState;
  final String? syncError;
}

class PosOrderItem {
  const PosOrderItem({
    required this.productId,
    required this.productName,
    required this.quantity,
    required this.unitPrice,
    required this.subtotal,
    this.notes,
    this.modifiers = const [],
  });

  final int productId;
  final String productName;
  final int quantity;
  final double unitPrice;
  final double subtotal;
  final String? notes;
  final List<PosModifier> modifiers;
}
