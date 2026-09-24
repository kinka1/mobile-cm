class Attendance {
  const Attendance({
    required this.id,
    required this.employeeId,
    required this.storeId,
    required this.date,
    required this.status,
    this.clockIn,
    this.clockOut,
    this.photoUrl,
    this.locationCoordinates,
    this.notes,
    this.employeeName,
    this.storeName,
  });

  final int id;
  final int employeeId;
  final int storeId;
  final String date;
  final String? clockIn;
  final String? clockOut;
  final String? photoUrl;
  final String status;
  final String? locationCoordinates;
  final String? notes;
  final String? employeeName;
  final String? storeName;
}
