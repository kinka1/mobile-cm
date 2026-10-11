part of '../cashier_demo_page.dart';

enum CashierScreen {
  transaction,
  payment,
  cart,
  receipt,
  history,
  orderDetail,
  cashSummary,
  cashDetail,
  cashMovements,
  soldProducts,
  products,
  attendance,
  stock,
  settings,
}

const _appVersionName = '1.0.1';

class _SideMenu extends StatelessWidget {
  const _SideMenu({
    required this.selected,
    required this.expanded,
    required this.onToggle,
    required this.onSelected,
    required this.onStoreSwitch,
    required this.onLogout,
  });

  final CashierScreen selected;
  final bool expanded;
  final VoidCallback onToggle;
  final ValueChanged<CashierScreen> onSelected;
  final VoidCallback onStoreSwitch;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: expanded ? 220 : 92,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(right: BorderSide(color: AppColors.line)),
      ),
      child: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 8),
            IconButton(
              onPressed: onToggle,
              tooltip: expanded ? 'Tutup sidebar' : 'Buka sidebar',
              icon: const Icon(Icons.menu, color: AppColors.ink),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(top: 16),
                children: [
                  _MenuButton(
                    icon: Icons.point_of_sale_outlined,
                    label: 'Transaksi',
                    expanded: expanded,
                    selected:
                        selected == CashierScreen.transaction ||
                        selected == CashierScreen.payment ||
                        selected == CashierScreen.cart ||
                        selected == CashierScreen.receipt,
                    onTap: () => onSelected(CashierScreen.transaction),
                  ),
                  _MenuButton(
                    icon: Icons.receipt_long_outlined,
                    label: 'Riwayat',
                    expanded: expanded,
                    selected:
                        selected == CashierScreen.history ||
                        selected == CashierScreen.orderDetail,
                    onTap: () => onSelected(CashierScreen.history),
                  ),
                  _MenuButton(
                    icon: Icons.account_balance_wallet_outlined,
                    label: 'Kas',
                    expanded: expanded,
                    selected:
                        selected == CashierScreen.cashSummary ||
                        selected == CashierScreen.cashDetail ||
                        selected == CashierScreen.cashMovements ||
                        selected == CashierScreen.soldProducts,
                    onTap: () => onSelected(CashierScreen.cashSummary),
                  ),
                  _MenuButton(
                    icon: Icons.access_time,
                    label: 'Absen',
                    expanded: expanded,
                    selected: selected == CashierScreen.attendance,
                    onTap: () => onSelected(CashierScreen.attendance),
                  ),
                  _MenuButton(
                    icon: Icons.inventory_2_outlined,
                    label: 'Stock',
                    expanded: expanded,
                    selected: selected == CashierScreen.stock,
                    onTap: () => onSelected(CashierScreen.stock),
                  ),
                  _MenuButton(
                    icon: Icons.settings_outlined,
                    label: 'Setting',
                    expanded: expanded,
                    selected: selected == CashierScreen.settings,
                    onTap: () => onSelected(CashierScreen.settings),
                  ),
                ],
              ),
            ),
            // _MenuButton(
            //   icon: Icons.storefront_outlined,
            //   label: 'Store',
            //   expanded: expanded,
            //   selected: false,
            //   onTap: onStoreSwitch,
            // ),
            _MenuButton(
              icon: Icons.logout,
              label: 'Keluar',
              expanded: expanded,
              selected: false,
              onTap: onLogout,
            ),
            if (expanded) ...[
              const SizedBox(height: 4),
              const Text(
                'Versi $_appVersionName',
                style: TextStyle(
                  color: AppColors.muted,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
}

class _MenuButton extends StatelessWidget {
  const _MenuButton({
    required this.icon,
    required this.label,
    required this.expanded,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool expanded;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        padding: EdgeInsets.symmetric(
          horizontal: expanded ? 18 : 0,
          vertical: 12,
        ),
        decoration: BoxDecoration(
          color: selected ? AppColors.red.withValues(alpha: .1) : null,
          borderRadius: BorderRadius.circular(14),
        ),
        child: expanded ? _expandedContent() : _collapsedContent(),
      ),
    );
  }

  Widget _collapsedContent() {
    return Column(
      children: [Icon(icon, color: selected ? AppColors.red : AppColors.ink)],
    );
  }

  Widget _expandedContent() {
    return Row(
      children: [
        Icon(icon, color: selected ? AppColors.red : AppColors.ink),
        const SizedBox(width: 14),
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color: selected ? AppColors.red : AppColors.ink,
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
  }
}

class _DemoDrawer extends ConsumerWidget {
  const _DemoDrawer({
    required this.selected,
    required this.onSelected,
    required this.onStoreSwitch,
    required this.onLogout,
  });

  final CashierScreen selected;
  final ValueChanged<CashierScreen> onSelected;
  final VoidCallback onStoreSwitch;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref
        .watch(authControllerProvider)
        .when(
          data: (auth) => auth.user,
          error: (_, _) => null,
          loading: () => null,
        );
    return Drawer(
      child: SafeArea(
        child: Column(
          children: [
            ListTile(
              title: Text(user?.name ?? '-'),
              subtitle: const Text('Kasir'),
            ),
            _DrawerTile(
              title: 'Transaksi',
              icon: Icons.point_of_sale_outlined,
              selected:
                  selected == CashierScreen.transaction ||
                  selected == CashierScreen.payment ||
                  selected == CashierScreen.cart ||
                  selected == CashierScreen.receipt,
              onTap: () => _select(context, CashierScreen.transaction),
            ),
            _DrawerTile(
              title: 'Riwayat Transaksi',
              icon: Icons.receipt_long_outlined,
              selected:
                  selected == CashierScreen.history ||
                  selected == CashierScreen.orderDetail,
              onTap: () => _select(context, CashierScreen.history),
            ),
            _DrawerTile(
              title: 'Rekap Kas',
              icon: Icons.account_balance_wallet_outlined,
              selected:
                  selected == CashierScreen.cashSummary ||
                  selected == CashierScreen.cashDetail ||
                  selected == CashierScreen.cashMovements ||
                  selected == CashierScreen.soldProducts,
              onTap: () => _select(context, CashierScreen.cashSummary),
            ),
            _DrawerTile(
              title: 'Absen',
              icon: Icons.access_time,
              selected: selected == CashierScreen.attendance,
              onTap: () => _select(context, CashierScreen.attendance),
            ),
            _DrawerTile(
              title: 'Stock',
              icon: Icons.inventory_2_outlined,
              selected: selected == CashierScreen.stock,
              onTap: () => _select(context, CashierScreen.stock),
            ),
            _DrawerTile(
              title: 'Setting',
              icon: Icons.settings_outlined,
              selected: selected == CashierScreen.settings,
              onTap: () => _select(context, CashierScreen.settings),
            ),
            const Spacer(),
            ListTile(
              leading: const Icon(
                Icons.storefront_outlined,
                color: AppColors.ink,
              ),
              title: const Text('Ganti Store'),
              onTap: () {
                Navigator.pop(context);
                onStoreSwitch();
              },
            ),
            ListTile(
              leading: const Icon(Icons.logout, color: AppColors.ink),
              title: const Text('Keluar'),
              onTap: () {
                Navigator.pop(context);
                onLogout();
              },
            ),
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text(
                'Versi $_appVersionName',
                style: TextStyle(
                  color: AppColors.muted,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _select(BuildContext context, CashierScreen screen) {
    Navigator.pop(context);
    onSelected(screen);
  }
}

class _DrawerTile extends StatelessWidget {
  const _DrawerTile({
    required this.title,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, color: selected ? AppColors.red : AppColors.ink),
      selected: selected,
      selectedTileColor: AppColors.red.withValues(alpha: .08),
      title: Text(title),
      onTap: onTap,
    );
  }
}
