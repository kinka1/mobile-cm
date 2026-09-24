import 'package:calon_mantoe/app/theme/app_colors.dart';
import 'package:flutter/material.dart';

class AppTheme {
  const AppTheme._();

  static ThemeData get light {
    return ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: AppColors.red),
      fontFamily: 'Roboto',
      scaffoldBackgroundColor: Colors.white,
      useMaterial3: true,
    );
  }
}
