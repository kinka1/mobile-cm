import 'package:flutter/material.dart';

/// White modal frame shared by the cashier, product and sync dialogs
/// (design system: CashierModal, radius 6).
class CashierModalFrame extends StatelessWidget {
  const CashierModalFrame({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .16),
            blurRadius: 26,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: child,
    );
  }
}
