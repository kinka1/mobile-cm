import 'package:calon_mantoe/features/attendance/domain/entities/attendance.dart';

abstract class AttendanceRepository {
  Future<Attendance?> today({int? employeeId});

  Future<Attendance> clockIn({
    int? employeeId,
    String? photoPath,
    String? locationCoordinates,
    String? notes,
  });

  Future<Attendance> clockOut({
    int? employeeId,
    String? locationCoordinates,
    String? notes,
  });
}
