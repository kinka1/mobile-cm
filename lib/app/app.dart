import 'dart:async';

import 'package:calon_mantoe/app/theme/app_theme.dart';
import 'package:calon_mantoe/core/permissions/startup_permissions.dart';
import 'package:calon_mantoe/features/auth/application/auth_providers.dart';
import 'package:calon_mantoe/features/auth/presentation/pages/login_page.dart';
import 'package:calon_mantoe/features/cashier/presentation/pages/cashier_demo_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class CalonMantoeApp extends StatelessWidget {
  const CalonMantoeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Calon Mantoe',
      theme: AppTheme.light,
      home: const _AuthGate(),
    );
  }
}

class _AuthGate extends ConsumerStatefulWidget {
  const _AuthGate();

  @override
  ConsumerState<_AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends ConsumerState<_AuthGate> {
  @override
  void initState() {
    super.initState();
    // Once the first screen shows, ask for camera, location and Bluetooth;
    // only the very first launch of the app actually asks.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(ref.read(startupPermissionsProvider).requestOnFirstLaunch());
    });
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);

    return auth.when(
      data: (state) {
        if (!state.isAuthenticated) {
          return const LoginPage();
        }
        return const CashierDemoPage();
      },
      error: (_, _) => const LoginPage(),
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
    );
  }
}
