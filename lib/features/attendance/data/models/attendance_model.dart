import 'package:calon_mantoe/features/attendance/domain/entities/attendance.dart';

class AttendanceModel {
  const AttendanceModel({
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

  factory AttendanceModel.fromJson(Map<String, dynamic> json) {
    final employee = json['employee'];
    final store = json['store'];
    return AttendanceModel(
      id: _readInt(json['id']),
      employeeId: _readInt(json['employee_id']),
      storeId: _readInt(json['store_id']),
      date: json['date']?.toString() ?? '-',
      clockIn: json['clock_in']?.toString(),
      clockOut: json['clock_out']?.toString(),
      photoUrl: json['photo_url']?.toString(),
      status: json['status']?.toString() ?? '-',
      locationCoordinates: json['location_coordinates']?.toString(),
      notes: json['notes']?.toString(),
      employeeName: employee is Map<String, dynamic>
          ? employee['full_name']?.toString()
          : null,
      storeName: store is Map<String, dynamic>
          ? store['store_name']?.toString()
          : null,
    );
  }

  Attendance toEntity() {
    return Attendance(
      id: id,
      employeeId: employeeId,
      storeId: storeId,
      date: date,
      clockIn: clockIn,
      clockOut: clockOut,
      photoUrl: photoUrl,
      status: status,
      locationCoordinates: locationCoordinates,
      notes: notes,
      employeeName: employeeName,
      storeName: storeName,
    );
  }

  static int _readInt(Object? value) {
    if (value is int) return value;
    if (value is String) return int.tryParse(value) ?? 0;
    return 0;
  }
}
