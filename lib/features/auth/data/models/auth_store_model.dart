import 'package:calon_mantoe/features/auth/domain/entities/auth_store.dart';

class AuthStoreModel {
  const AuthStoreModel({
    required this.id,
    required this.name,
    required this.code,
    this.address,
    this.phone,
    this.isActive = true,
  });

  final int id;
  final String name;
  final String code;
  final String? address;
  final String? phone;
  final bool isActive;

  factory AuthStoreModel.fromJson(Map<String, dynamic> json) {
    return AuthStoreModel(
      id: _readInt(json['id']),
      name: json['store_name']?.toString() ?? '-',
      code: json['code']?.toString() ?? '-',
      address: json['address']?.toString(),
      phone: json['phone']?.toString(),
      isActive: _readBool(json['is_active']),
    );
  }

  AuthStore toEntity() {
    return AuthStore(
      id: id,
      name: name,
      code: code,
      address: address,
      phone: phone,
      isActive: isActive,
    );
  }

  static int _readInt(Object? value) {
    if (value is int) return value;
    if (value is String) return int.tryParse(value) ?? 0;
    return 0;
  }

  static bool _readBool(Object? value) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    if (value is String) return value == '1' || value.toLowerCase() == 'true';
    return true;
  }
}
