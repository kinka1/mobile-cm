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

  factory AuthUserModel.fromEntity(AuthUser user) {
    return AuthUserModel(
      id: user.id,
      name: user.name,
      username: user.username,
      employeeId: user.employeeId,
      currentStoreId: user.currentStoreId,
    );
  }

  /// Uses the same keys as the API, so [AuthUserModel.fromJson] reads it back.
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'username': username,
      'employee_id': employeeId,
      'current_store_id': currentStoreId,
    };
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
