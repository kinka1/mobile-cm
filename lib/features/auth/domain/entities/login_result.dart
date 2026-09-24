import 'package:calon_mantoe/features/auth/domain/entities/auth_user.dart';

class LoginResult {
  const LoginResult({required this.user, required this.token});

  final AuthUser user;
  final String token;
}
