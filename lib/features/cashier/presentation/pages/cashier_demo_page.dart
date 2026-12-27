import 'package:calon_mantoe/app/theme/app_colors.dart';
import 'package:calon_mantoe/app/widgets/cashier_modal_frame.dart';
import 'package:calon_mantoe/core/debug/app_logger.dart';
import 'package:calon_mantoe/core/formatting/wib_date.dart';
import 'package:calon_mantoe/core/network/api_exception.dart';
import 'package:calon_mantoe/features/attendance/presentation/pages/attendance_page.dart';
import 'package:calon_mantoe/features/auth/application/auth_providers.dart';
import 'package:calon_mantoe/features/auth/domain/entities/auth_store.dart';
import 'package:calon_mantoe/features/cashier/application/cart_providers.dart';
import 'package:calon_mantoe/features/cashier/application/cashier_session_providers.dart';
import 'package:calon_mantoe/features/cashier/application/menu_auto_refresh.dart';
import 'package:calon_mantoe/features/cashier/application/menu_providers.dart';
import 'package:calon_mantoe/features/cashier/application/offline_bootstrapper.dart';
import 'package:calon_mantoe/features/cashier/application/printer_providers.dart';
import 'package:calon_mantoe/features/cashier/application/server_history_importer.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cart_item.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cash_movement.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cashier_session.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/cashier_session_summary.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/order_totals.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_cart.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_modifier.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/pos_order.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/printer_connection.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/product.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/product_category.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/receipt_logo_format.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/text_limits.dart';
import 'package:calon_mantoe/features/products/presentation/pages/product_management_page.dart';
import 'package:calon_mantoe/features/stock/presentation/pages/stock_page.dart';
import 'package:calon_mantoe/features/sync/application/pending_sync_guard.dart';
import 'package:calon_mantoe/features/sync/application/sync_providers.dart';
import 'package:calon_mantoe/features/sync/domain/entities/sync_state.dart';
import 'package:calon_mantoe/features/sync/presentation/sync_panel.dart';
import 'package:calon_mantoe/features/sync/presentation/sync_status_indicator.dart';
import 'package:calon_mantoe/features/stock/application/stock_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

part 'cashier_demo/navigation_menu.dart';
part 'cashier_demo/store_selector.dart';
part 'cashier_demo/settings_screen.dart';
part 'cashier_demo/settings_widgets.dart';
part 'cashier_demo/printer_logo_dialogs.dart';
part 'cashier_demo/transaction_products.dart';
part 'cashier_demo/cart_screen.dart';
part 'cashier_demo/cart_dialogs.dart';
part 'cashier_demo/payment_screen.dart';
part 'cashier_demo/receipt_screen.dart';
part 'cashier_demo/receipt_card.dart';
part 'cashier_demo/history_order_detail.dart';
part 'cashier_demo/cash_summary_screen.dart';
part 'cashier_demo/open_cashier_dialog.dart';
part 'cashier_demo/close_cashier_dialog.dart';
part 'cashier_demo/cash_movement_dialog.dart';
part 'cashier_demo/cash_summary_widgets.dart';
part 'cashier_demo/cash_movement_detail.dart';
part 'cashier_demo/cash_detail_screen.dart';
part 'cashier_demo/sold_products_screen.dart';
part 'cashier_demo/base_widgets.dart';
part 'cashier_demo/formatters.dart';
part 'cashier_demo/list_section_widgets.dart';

class CashierDemoPage extends ConsumerStatefulWidget {
  const CashierDemoPage({super.key});

  @override
  ConsumerState<CashierDemoPage> createState() => _CashierDemoPageState();
}

class _CashierDemoPageState extends ConsumerState<CashierDemoPage>
    with WidgetsBindingObserver {
  CashierScreen _screen = CashierScreen.transaction;
  bool _sidebarExpanded = false;
  int? _selectedSessionId;
  int? _selectedCashMovementSessionId;
  int? _selectedOrderId;
  PosOrder? _receiptOrder;

  @override
  void initState() {
    super.initState();
    // Build the sync controller as soon as the cashier opens, so the startup
    // sync and its timer do not depend on which screen is visible.
    ref.read(syncControllerProvider);
    // Likewise the menu check, so web admin menu edits reach any screen.
    ref.read(menuAutoRefreshProvider);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(syncControllerProvider.notifier).onResumed();
      ref.read(menuAutoRefreshProvider.notifier).onResumed();
    } else if (state == AppLifecycleState.paused) {
      ref.read(menuAutoRefreshProvider.notifier).onPaused();
    }
  }

  void _open(CashierScreen screen) {
    setState(() => _screen = screen);
  }

  void _openCashDetail(int sessionId) {
    setState(() {
      _selectedSessionId = sessionId;
      _screen = CashierScreen.cashDetail;
    });
  }

  void _openCashMovements(int sessionId) {
    setState(() {
      _selectedCashMovementSessionId = sessionId;
      _screen = CashierScreen.cashMovements;
    });
  }

  void _openOrderDetail(int orderId) {
    setState(() {
      _selectedOrderId = orderId;
      _screen = CashierScreen.orderDetail;
    });
  }

  void _openReceipt(PosOrder order) {
    setState(() {
      _receiptOrder = order;
      _screen = CashierScreen.receipt;
    });
  }

  Future<void> _logout() async {
    final session = await ref.read(currentCashierSessionProvider.future);
    if (!mounted) return;
    if (session?.isOpen == true) {
      setState(() => _screen = CashierScreen.cashSummary);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Tutup kasir terlebih dahulu sebelum keluar.'),
        ),
      );
      return;
    }
    final syncStatus = ref.read(syncControllerProvider);
    final blocker = pendingSyncBlocker(syncStatus);
    if (blocker != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(blocker)));
      return;
    }
    final notice = refusedSyncNotice(syncStatus);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(authControllerProvider.notifier).logout();
    } catch (error) {
      // The cashier is signed out locally anyway; only the server call failed.
      AppLogger.error('AUTH', 'logout request failed', error);
    }
    if (notice != null) {
      messenger.showSnackBar(SnackBar(content: Text(notice)));
    }
  }

  Future<void> _payOrOpenCashWarning() async {
    final session = await ref.read(currentCashierSessionProvider.future);
    if (!mounted) return;
    if (session?.isOpen == true) {
      _open(CashierScreen.payment);
      return;
    }
    setState(() => _screen = CashierScreen.cashSummary);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Buka kasir terlebih dahulu di Rekap Kas.')),
    );
  }

  void _openStoreSelector() {
    showStoreSelectorDialog(context, ref);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(offlineReadinessProvider, (_, next) {
      final result = next.isLoading ? null : next.value;
      final notices = [?result?.sessionDataFailure, ?result?.cartsFailure];
      if (notices.isEmpty) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(notices.join('\n'))));
    });
    final readiness = ref.watch(offlineReadinessProvider);
    if (readiness.isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator(color: AppColors.red)),
      );
    }
    final result = readiness.value;
    if (result == null || !result.isReady) {
      return Scaffold(
        body: _OfflineSetupCard(
          failure: result?.failure,
          onRetry: () => ref.invalidate(offlineReadinessProvider),
          onSwitchStore: _openStoreSelector,
          onLogout: _logout,
        ),
      );
    }
    return _buildCashier(context);
  }

  Widget _buildCashier(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= 900;

    return Scaffold(
      drawer: wide
          ? null
          : _DemoDrawer(
              selected: _screen,
              onSelected: _open,
              onStoreSwitch: _openStoreSelector,
              onLogout: _logout,
            ),
      body: Row(
        children: [
          if (wide)
            _SideMenu(
              selected: _screen,
              expanded: _sidebarExpanded,
              onToggle: () {
                setState(() => _sidebarExpanded = !_sidebarExpanded);
              },
              onSelected: _open,
              onStoreSwitch: _openStoreSelector,
              onLogout: _logout,
            ),
          Expanded(
            child: switch (_screen) {
              CashierScreen.transaction => TransactionScreen(
                onOpen: _open,
                onPay: _payOrOpenCashWarning,
              ),
              CashierScreen.payment => PaymentScreen(
                onBack: () => _open(CashierScreen.transaction),
                onPaid: _openReceipt,
              ),
              CashierScreen.cart => CartScreen(
                onBack: () => _open(CashierScreen.transaction),
                onSelectedCart: () => _open(CashierScreen.transaction),
              ),
              CashierScreen.receipt => ReceiptScreen(
                order: _receiptOrder,
                onDone: () => _open(CashierScreen.transaction),
              ),
              CashierScreen.history => HistoryScreen(
                onOpenDetail: _openOrderDetail,
              ),
              CashierScreen.orderDetail => OrderDetailScreen(
                orderId: _selectedOrderId,
                onBack: () => _open(CashierScreen.history),
              ),
              CashierScreen.cashSummary => CashSummaryScreen(
                onOpenDetail: _openCashDetail,
                onOpenCashMovements: _openCashMovements,
              ),
              CashierScreen.cashDetail => CashDetailScreen(
                sessionId: _selectedSessionId,
                onOpen: _open,
              ),
              CashierScreen.cashMovements => CashMovementDetailScreen(
                sessionId: _selectedCashMovementSessionId,
                onBack: () => _open(CashierScreen.cashSummary),
              ),
              CashierScreen.soldProducts => SoldProductsScreen(
                sessionId: _selectedSessionId,
                onBack: () => _open(CashierScreen.cashDetail),
              ),
              CashierScreen.products => ProductManagementPage(
                onBack: () => _open(CashierScreen.transaction),
              ),
              CashierScreen.attendance => const AttendancePage(),
              CashierScreen.stock => const StockPage(),
              CashierScreen.settings => const SettingsScreen(),
            },
          ),
        ],
      ),
    );
  }
}

/// Shown on the first run of a store when the setup failed, with why it
/// failed and a way out to another store or the login page.
class _OfflineSetupCard extends StatelessWidget {
  const _OfflineSetupCard({
    required this.failure,
    required this.onRetry,
    required this.onSwitchStore,
    required this.onLogout,
  });

  final String? failure;
  final VoidCallback onRetry;
  final VoidCallback onSwitchStore;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.line),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Siapkan mode offline', style: _Styles.heading),
                const SizedBox(height: 8),
                const Text(
                  'Butuh koneksi internet sekali untuk menyiapkan menu dan sesi kasir di tablet ini.',
                  style: TextStyle(color: AppColors.muted, fontSize: 14),
                ),
                if (failure case final failure?) ...[
                  const SizedBox(height: 12),
                  Text(
                    failure,
                    style: const TextStyle(
                      color: AppColors.red,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: onRetry,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.red,
                    padding: const EdgeInsets.all(16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  child: const Text('Coba Lagi'),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _SetupSecondaryButton(
                        label: 'Ganti Store',
                        onPressed: onSwitchStore,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _SetupSecondaryButton(
                        label: 'Keluar',
                        onPressed: onLogout,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SetupSecondaryButton extends StatelessWidget {
  const _SetupSecondaryButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.ink,
        side: const BorderSide(color: AppColors.line),
        padding: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      ),
      child: Text(label),
    );
  }
}
