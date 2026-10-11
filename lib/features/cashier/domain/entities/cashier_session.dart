import 'package:calon_mantoe/features/sync/domain/entities/sync_state.dart';

class CashierSession {
  const CashierSession({
    required this.id,
    required this.storeId,
    required this.employeeId,
    required this.openingCash,
    required this.status,
    required this.openedAt,
    this.storeName,
    this.employeeName,
    this.localId,
    this.serverId,
    this.syncState = SyncState.synced,
    this.closedAt,
    this.closingCash,
  });

  final int id;
  final int storeId;
  final int employeeId;
  final double openingCash;
  final String status;
  final String openedAt;
  final String? storeName;
  final String? employeeName;
  final String? localId;
  final int? serverId;
  final SyncState syncState;
  final String? closedAt;
  final double? closingCash;

  bool get isOpen => status == 'open';
}
