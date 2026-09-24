import 'package:calon_mantoe/features/auth/domain/entities/auth_user.dart';

class AuthState {
  const AuthState._({required this.user, required this.token});

  const AuthState.unauthenticated() : this._(user: null, token: null);

  const AuthState.authenticated({required AuthUser user, required String token})
    : this._(user: user, token: token);

  final AuthUser? user;
  final String? token;

  bool get isAuthenticated => user != null && token != null;
}
