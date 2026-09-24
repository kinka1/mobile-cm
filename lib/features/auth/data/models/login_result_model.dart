import 'package:calon_mantoe/core/network/api_exception.dart';
import 'package:calon_mantoe/features/auth/data/models/auth_user_model.dart';
import 'package:calon_mantoe/features/auth/domain/entities/login_result.dart';

class LoginResultModel {
  const LoginResultModel({required this.user, required this.token});

  final AuthUserModel user;
  final String token;

  factory LoginResultModel.fromJson(Object? source) {
    if (source is! Map<String, dynamic>) {
      throw const ApiException('Format login API tidak valid.');
    }

    final userJson = source['user'];
    final token = source['token'];
    if (userJson is! Map<String, dynamic> || token is! String) {
      throw const ApiException('Format login API tidak valid.');
    }

    return LoginResultModel(
      user: AuthUserModel.fromJson(userJson),
      token: token,
    );
  }

  LoginResult toEntity() {
    return LoginResult(user: user.toEntity(), token: token);
  }
}
