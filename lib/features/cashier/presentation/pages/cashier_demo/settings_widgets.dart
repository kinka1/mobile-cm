part of '../cashier_demo_page.dart';

class _SettingsTopBar extends StatelessWidget {
  const _SettingsTopBar({required this.onRefresh});

  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Container(
        height: 72,
        padding: const EdgeInsets.symmetric(horizontal: 22),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.line)),
        ),
        child: Row(
          children: [
            Builder(
              builder: (context) => IconButton(
                onPressed: Scaffold.maybeOf(context)?.openDrawer,
                icon: const Icon(Icons.menu),
              ),
            ),
            const SizedBox(width: 8),
            Text('Setting', style: _Styles.title),
            const Spacer(),
            OutlinedButton.icon(
              onPressed: onRefresh,
              icon: const Icon(Icons.refresh),
              label: const Text('Refresh'),
            ),
          ],
        ),
      ),
    );
  }
}

class _PrinterStatusCard extends StatelessWidget {
  const _PrinterStatusCard({
    required this.hardware,
    required this.connection,
    required this.loading,
    required this.onDisconnect,
    required this.onSimpleTestPrint,
    required this.onTestPrint,
    required this.logoFormat,
    required this.onCheckLogo,
  });

  final AsyncValue<PrinterHardwareStatus> hardware;
  final PrinterConnection? connection;
  final bool loading;
  final VoidCallback? onDisconnect;
  final VoidCallback? onSimpleTestPrint;
  final VoidCallback? onTestPrint;

  /// Logo format saved for the connected printer; null when unchecked.
  final AsyncValue<ReceiptLogoFormat?> logoFormat;
  final VoidCallback? onCheckLogo;

  @override
  Widget build(BuildContext context) {
    final connected = connection?.connected == true;
    final logoFormatLabel = connected
        ? logoFormat.when(
            data: (format) =>
                format?.label ??
                'Belum dicek (pakai ${ReceiptLogoFormat.fallback.label})',
            error: (_, _) => '-',
            loading: () => '-',
          )
        : '-';
    return _SettingsCard(
      title: 'Printer Thermal',
      icon: Icons.print_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _StatusPill(
                label: loading
                    ? 'Memeriksa koneksi'
                    : connection?.statusLabel ?? 'Belum Terhubung',
                ok: connected,
                loading: loading,
              ),
              hardware.when(
                data: (status) => _StatusPill(
                  label: status.bluetoothEnabled
                      ? 'Bluetooth Aktif'
                      : 'Bluetooth Mati',
                  ok: status.bluetoothEnabled,
                ),
                error: (_, _) => const _StatusPill(
                  label: 'Status Bluetooth Tidak Terbaca',
                  ok: false,
                ),
                loading: () => const _StatusPill(
                  label: 'Cek Bluetooth',
                  ok: false,
                  loading: true,
                ),
              ),
              hardware.when(
                data: (status) => _StatusPill(
                  label: status.permissionGranted
                      ? 'Izin Bluetooth OK'
                      : 'Izin Bluetooth Belum Aktif',
                  ok: status.permissionGranted,
                ),
                error: (_, _) => const _StatusPill(
                  label: 'Izin Bluetooth Tidak Terbaca',
                  ok: false,
                ),
                loading: () => const _StatusPill(
                  label: 'Cek Izin',
                  ok: false,
                  loading: true,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          _SettingInfoRow(
            label: 'Nama Printer',
            value: connection?.name ?? '-',
          ),
          _SettingInfoRow(
            label: 'MAC Address',
            value: connection?.address ?? '-',
          ),
          _SettingInfoRow(label: 'Format Logo', value: logoFormatLabel),
          const SizedBox(height: 18),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              FilledButton.icon(
                onPressed: loading ? null : onSimpleTestPrint,
                icon: const Icon(Icons.text_snippet_outlined),
                label: const Text('Test Simple'),
                style: FilledButton.styleFrom(backgroundColor: AppColors.green),
              ),
              FilledButton.icon(
                onPressed: loading ? null : onTestPrint,
                icon: const Icon(Icons.receipt_long_outlined),
                label: const Text('Test Struk'),
                style: FilledButton.styleFrom(backgroundColor: AppColors.red),
              ),
              OutlinedButton.icon(
                onPressed: loading ? null : onCheckLogo,
                icon: const Icon(Icons.image_outlined),
                label: const Text('Cek Logo'),
              ),
              OutlinedButton.icon(
                onPressed: loading ? null : onDisconnect,
                icon: const Icon(Icons.bluetooth_disabled),
                label: const Text('Putuskan Printer'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PrinterDeviceCard extends StatelessWidget {
  const _PrinterDeviceCard({
    required this.devices,
    required this.connectionLoading,
    required this.connectedAddress,
    required this.onRefresh,
    required this.onConnect,
  });

  final AsyncValue<List<PrinterDevice>> devices;
  final bool connectionLoading;
  final String? connectedAddress;
  final VoidCallback onRefresh;
  final ValueChanged<PrinterDevice> onConnect;

  @override
  Widget build(BuildContext context) {
    return _SettingsCard(
      title: 'Daftar Printer Bluetooth',
      icon: Icons.bluetooth_searching,
      trailing: IconButton(
        onPressed: onRefresh,
        icon: const Icon(Icons.refresh),
        tooltip: 'Refresh printer',
      ),
      child: devices.when(
        data: (items) {
          if (items.isEmpty) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 18),
              child: Text(
                'Tidak ada printer terpasang. Pair printer dari pengaturan Bluetooth perangkat terlebih dahulu.',
                style: TextStyle(
                  color: AppColors.ink,
                  fontWeight: FontWeight.w700,
                ),
              ),
            );
          }
          return Column(
            children: [
              for (var index = 0; index < items.length; index++) ...[
                _PrinterDeviceTile(
                  device: items[index],
                  connected: items[index].address == connectedAddress,
                  loading: connectionLoading,
                  onConnect: () => onConnect(items[index]),
                ),
                if (index < items.length - 1)
                  const Divider(color: AppColors.line),
              ],
            ],
          );
        },
        error: (error, _) => Text(
          error.toString(),
          style: const TextStyle(
            color: AppColors.red,
            fontWeight: FontWeight.w700,
          ),
        ),
        loading: () => const Padding(
          padding: EdgeInsets.symmetric(vertical: 30),
          child: Center(child: CircularProgressIndicator()),
        ),
      ),
    );
  }
}

class _PrinterDeviceTile extends StatelessWidget {
  const _PrinterDeviceTile({
    required this.device,
    required this.connected,
    required this.loading,
    required this.onConnect,
  });

  final PrinterDevice device;
  final bool connected;
  final bool loading;
  final VoidCallback onConnect;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(
        backgroundColor: connected
            ? AppColors.green.withValues(alpha: .12)
            : AppColors.surface,
        child: Icon(
          connected ? Icons.bluetooth_connected : Icons.print_outlined,
          color: connected ? AppColors.green : AppColors.ink,
        ),
      ),
      title: Text(device.name, style: _Styles.heading),
      subtitle: Text(device.address),
      trailing: FilledButton(
        onPressed: loading || connected ? null : onConnect,
        style: FilledButton.styleFrom(
          backgroundColor: connected ? AppColors.green : AppColors.red,
        ),
        child: Text(connected ? 'Terhubung' : 'Hubungkan'),
      ),
    );
  }
}

class _PrinterHelpCard extends StatelessWidget {
  const _PrinterHelpCard();

  @override
  Widget build(BuildContext context) {
    return const _SettingsCard(
      title: 'Jika Printer Tidak Tersambung',
      icon: Icons.help_outline,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _HelpText('Nyalakan printer thermal dan pastikan baterai cukup.'),
          _HelpText(
            'Pair printer dari pengaturan Bluetooth Android terlebih dahulu.',
          ),
          _HelpText(
            'Aplikasi akan mencoba Native Insecure, Native Secure, Bluetooth Classic/SPP, lalu fallback thermal plugin.',
          ),
          _HelpText(
            'Aktifkan izin Nearby devices / Bluetooth untuk aplikasi ini.',
          ),
          _HelpText(
            'Jika printer sudah pernah terhubung ke HP lain, putuskan dari HP tersebut.',
          ),
          _HelpText(
            'Tekan Refresh, pilih printer, lalu gunakan Test Simple sebelum Test Struk.',
          ),
        ],
      ),
    );
  }
}

/// Card in Setting that shows the sync status and opens the sync panel.
class _SyncSettingsCard extends ConsumerWidget {
  const _SyncSettingsCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(syncControllerProvider);
    return InkWell(
      onTap: () => showSyncPanel(context),
      borderRadius: BorderRadius.circular(12),
      child: _SettingsCard(
        title: 'Sinkronisasi',
        icon: Icons.sync,
        trailing: const Icon(Icons.chevron_right, color: AppColors.muted),
        child: Text(
          status.label,
          style: const TextStyle(
            color: AppColors.ink,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({
    required this.title,
    required this.icon,
    required this.child,
    this.trailing,
  });

  final String title;
  final IconData icon;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.line),
      ),
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, color: AppColors.red),
                const SizedBox(width: 10),
                Expanded(child: Text(title, style: _Styles.title)),
                ?trailing,
              ],
            ),
            const SizedBox(height: 18),
            child,
          ],
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({
    required this.label,
    required this.ok,
    this.loading = false,
  });

  final String label;
  final bool ok;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final color = ok ? AppColors.green : AppColors.red;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .1),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: .35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (loading)
            SizedBox.square(
              dimension: 14,
              child: CircularProgressIndicator(strokeWidth: 2, color: color),
            )
          else
            Icon(
              ok ? Icons.check_circle : Icons.error_outline,
              size: 16,
              color: color,
            ),
          const SizedBox(width: 8),
          Text(
            label,
            style: TextStyle(color: color, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }
}

class _SettingInfoRow extends StatelessWidget {
  const _SettingInfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130,
            child: Text(
              label,
              style: const TextStyle(
                color: AppColors.muted,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                color: AppColors.ink,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HelpText extends StatelessWidget {
  const _HelpText(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.check, size: 18, color: AppColors.green),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                color: AppColors.ink,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
