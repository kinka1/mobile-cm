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
  });

  final int id;
  final int storeId;
  final int employeeId;
  final double openingCash;
  final String status;
  final String openedAt;
  final String? storeName;
  final String? employeeName;

  bool get isOpen => status == 'open';
}
