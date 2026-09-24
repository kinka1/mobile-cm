class AuthUser {
  const AuthUser({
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

  AuthUser copyWith({
    int? id,
    String? name,
    String? username,
    int? employeeId,
    int? currentStoreId,
  }) {
    return AuthUser(
      id: id ?? this.id,
      name: name ?? this.name,
      username: username ?? this.username,
      employeeId: employeeId ?? this.employeeId,
      currentStoreId: currentStoreId ?? this.currentStoreId,
    );
  }
}
