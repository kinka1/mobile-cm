import 'package:calon_mantoe/core/network/api_exception.dart';
import 'package:calon_mantoe/core/network/network_providers.dart';
import 'package:calon_mantoe/features/attendance/data/repositories/api_attendance_repository.dart';
import 'package:calon_mantoe/features/attendance/domain/entities/attendance.dart';
import 'package:calon_mantoe/features/attendance/domain/repositories/attendance_repository.dart';
import 'package:calon_mantoe/features/auth/application/auth_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';

final attendanceRepositoryProvider = Provider<AttendanceRepository>((ref) {
  return ApiAttendanceRepository(ref.watch(apiClientProvider));
});

final imagePickerProvider = Provider<ImagePicker>((ref) => ImagePicker());

final attendanceControllerProvider =
    AsyncNotifierProvider<AttendanceController, Attendance?>(
      AttendanceController.new,
    );

class AttendanceController extends AsyncNotifier<Attendance?> {
  @override
  Future<Attendance?> build() async {
    return ref
        .read(attendanceRepositoryProvider)
        .today(employeeId: _employeeId);
  }

  Future<void> clockIn({String? notes}) async {
    final employeeId = _employeeId;
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final coordinates = await _locationCoordinates();
      final photo = await ref
          .read(imagePickerProvider)
          .pickImage(source: ImageSource.camera, imageQuality: 80);
      if (photo == null) {
        throw const ApiException('Foto absen masuk wajib diambil.');
      }
      return ref
          .read(attendanceRepositoryProvider)
          .clockIn(
            employeeId: employeeId,
            photoPath: photo.path,
            locationCoordinates: coordinates,
            notes: notes,
          );
    });
  }

  Future<void> clockOut({String? notes}) async {
    final employeeId = _employeeId;
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final coordinates = await _locationCoordinates();
      return ref
          .read(attendanceRepositoryProvider)
          .clockOut(
            employeeId: employeeId,
            locationCoordinates: coordinates,
            notes: notes,
          );
    });
  }

  int? get _employeeId {
    return ref
        .read(authControllerProvider)
        .when(
          data: (auth) => auth.user?.employeeId,
          error: (_, _) => null,
          loading: () => null,
        );
  }

  Future<String> _locationCoordinates() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw const ApiException(
        'GPS belum aktif. Aktifkan lokasi terlebih dulu.',
      );
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied) {
      throw const ApiException('Izin lokasi diperlukan untuk absen.');
    }
    if (permission == LocationPermission.deniedForever) {
      throw const ApiException(
        'Izin lokasi ditolak permanen. Aktifkan dari pengaturan aplikasi.',
      );
    }

    final position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
    );
    return '${position.latitude.toStringAsFixed(6)},${position.longitude.toStringAsFixed(6)}';
  }
}
