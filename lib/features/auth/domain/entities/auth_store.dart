class AuthStore {
  const AuthStore({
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
}
