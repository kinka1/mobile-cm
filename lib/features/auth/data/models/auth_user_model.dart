import 'package:calon_mantoe/features/auth/domain/entities/auth_user.dart';

class AuthUserModel {
  const AuthUserModel({
    required this.id,
    required this.name,
    required this.username,
    this.employeeId,
    this.currentStoreId,
  });

  final int id;
  final String name;
  final String username;
  final int? employeeId;
  final int? currentStoreId;

  factory AuthUserModel.fromJson(Map<String, dynamic> json) {
    final employee = json['employee'];

    return AuthUserModel(
      id: _readInt(json['id']) ?? 0,
      name: json['name']?.toString() ?? '-',
      username: json['username']?.toString() ?? '-',
      employeeId:
          _readInt(json['employee_id']) ??
          (employee is Map<String, dynamic> ? _readInt(employee['id']) : null),
      currentStoreId: _readInt(json['current_store_id']),
    );
  }

  AuthUser toEntity() {
    return AuthUser(
      id: id,
      name: name,
      username: username,
      employeeId: employeeId,
      currentStoreId: currentStoreId,
    );
  }

  static int? _readInt(Object? value) {
    if (value is int) return value;
    if (value is String) return int.tryParse(value);
    return null;
  }
}
