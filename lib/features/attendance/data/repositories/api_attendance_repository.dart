import 'package:calon_mantoe/core/network/api_client.dart';
import 'package:calon_mantoe/core/network/api_exception.dart';
import 'package:calon_mantoe/core/network/api_response.dart';
import 'package:calon_mantoe/features/attendance/data/models/attendance_model.dart';
import 'package:calon_mantoe/features/attendance/domain/entities/attendance.dart';
import 'package:calon_mantoe/features/attendance/domain/repositories/attendance_repository.dart';

class ApiAttendanceRepository implements AttendanceRepository {
  const ApiAttendanceRepository(this._apiClient);

  final ApiClient _apiClient;

  @override
  Future<Attendance?> today({int? employeeId}) async {
    final responseJson = await _apiClient.getJson(
      '/attendances/today',
      queryParameters: {'employee_id': ?employeeId},
    );
    return _parseNullableAttendance(responseJson);
  }

  @override
  Future<Attendance> clockIn({
    int? employeeId,
    String? photoPath,
    String? locationCoordinates,
    String? notes,
  }) async {
    final responseJson = await _apiClient.postMultipart(
      '/attendances/clock-in',
      fields: {
        'employee_id': employeeId,
        'location_coordinates': locationCoordinates,
        'notes': notes,
      },
      fileField: 'photo',
      filePath: photoPath,
    );
    return _parseAttendance(responseJson);
  }

  @override
  Future<Attendance> clockOut({
    int? employeeId,
    String? locationCoordinates,
    String? notes,
  }) async {
    final responseJson = await _apiClient.postJson(
      '/attendances/clock-out',
      body: {
        'employee_id': ?employeeId,
        if (locationCoordinates != null && locationCoordinates.isNotEmpty)
          'location_coordinates': locationCoordinates,
        if (notes != null && notes.isNotEmpty) 'notes': notes,
      },
    );
    return _parseAttendance(responseJson);
  }

  Attendance _parseAttendance(Map<String, dynamic> responseJson) {
    final attendance = _parseNullableAttendance(responseJson);
    if (attendance == null) {
      final response = ApiResponse.fromJson<Object>(
        responseJson,
        (data) => data ?? const Object(),
      );
      throw ApiException(response.message);
    }
    return attendance;
  }

  Attendance? _parseNullableAttendance(Map<String, dynamic> responseJson) {
    final response = ApiResponse.fromJson(
      responseJson,
      (data) => data is Map<String, dynamic>
          ? AttendanceModel.fromJson(data)
          : throw const ApiException('Format data absen tidak valid.'),
    );
    if (response.status != 'sukses') {
      throw ApiException(response.message);
    }
    return response.data?.toEntity();
  }
}
