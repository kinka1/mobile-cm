import 'package:calon_mantoe/features/sync/domain/entities/sync_state.dart';

class CashMovement {
  const CashMovement({
    required this.id,
    required this.cashierSessionId,
    required this.type,
    required this.amount,
    this.category,
    this.description,
    this.createdAt,
    this.syncState = SyncState.synced,
  });

  final int id;
  final int cashierSessionId;
  final String type;
  final double amount;
  final String? category;
  final String? description;
  final String? createdAt;
  final SyncState syncState;
}
