import 'package:calon_mantoe/app/theme/app_colors.dart';
import 'package:calon_mantoe/features/attendance/application/attendance_providers.dart';
import 'package:calon_mantoe/features/attendance/domain/entities/attendance.dart';
import 'package:calon_mantoe/features/sync/presentation/sync_status_indicator.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

class AttendancePage extends ConsumerStatefulWidget {
  const AttendancePage({super.key});

  @override
  ConsumerState<AttendancePage> createState() => _AttendancePageState();
}

class _AttendancePageState extends ConsumerState<AttendancePage> {
  final _notesController = TextEditingController();

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final attendance = ref.watch(attendanceControllerProvider);
    final isLoading = attendance.isLoading;

    ref.listen(attendanceControllerProvider, (previous, next) {
      next.whenOrNull(
        data: (attendance) {
          if (attendance == null || previous?.isLoading != true) return;
          final message = attendance.clockOut == null
              ? 'clock in berhasil'
              : 'clock out berhasil';
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(message)));
          _notesController.clear();
        },
        error: (error, _) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(error.toString())));
        },
      );
    });

    return Column(
      children: [
        const _AttendanceTopBar(title: 'Absen'),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _AttendanceStatusCard(
                        isLoading: attendance.isLoading,
                        attendance: attendance.when(
                          data: (attendance) => attendance,
                          error: (_, _) => null,
                          loading: () => null,
                        ),
                      ),
                      const SizedBox(height: 18),
                      DecoratedBox(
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
                              const Text(
                                'Catatan Absen',
                                style: TextStyle(
                                  color: AppColors.ink,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              const SizedBox(height: 8),
                              const Text(
                                'Aplikasi akan mengambil GPS dan kamera saat absen masuk. Absen pulang memakai GPS.',
                                style: TextStyle(
                                  color: AppColors.muted,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 18),
                              TextField(
                                controller: _notesController,
                                enabled: !isLoading,
                                minLines: 2,
                                maxLines: 4,
                                decoration: const InputDecoration(
                                  hintText: 'Catatan',
                                  border: OutlineInputBorder(),
                                ),
                              ),
                              const SizedBox(height: 18),
                              Row(
                                children: [
                                  Expanded(
                                    child: FilledButton.icon(
                                      onPressed: isLoading
                                          ? null
                                          : () => ref
                                                .read(
                                                  attendanceControllerProvider
                                                      .notifier,
                                                )
                                                .clockIn(
                                                  notes: _notesController.text,
                                                ),
                                      icon: const Icon(
                                        Icons.camera_alt_outlined,
                                      ),
                                      label: const Text('Absen Masuk'),
                                      style: FilledButton.styleFrom(
                                        backgroundColor: AppColors.green,
                                        padding: const EdgeInsets.all(16),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: FilledButton.icon(
                                      onPressed: isLoading
                                          ? null
                                          : () => ref
                                                .read(
                                                  attendanceControllerProvider
                                                      .notifier,
                                                )
                                                .clockOut(
                                                  notes: _notesController.text,
                                                ),
                                      icon: const Icon(Icons.logout_outlined),
                                      label: const Text('Absen Pulang'),
                                      style: FilledButton.styleFrom(
                                        backgroundColor: AppColors.red,
                                        padding: const EdgeInsets.all(16),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (isLoading) ...[
                                const SizedBox(height: 18),
                                const LinearProgressIndicator(),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AttendanceStatusCard extends StatelessWidget {
  const _AttendanceStatusCard({
    required this.attendance,
    required this.isLoading,
  });

  final Attendance? attendance;
  final bool isLoading;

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
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Status Absen Terakhir',
              style: TextStyle(
                color: AppColors.ink,
                fontSize: 18,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 16),
            if (isLoading)
              const Text(
                'Memuat status absen hari ini...',
                style: TextStyle(
                  color: AppColors.muted,
                  fontWeight: FontWeight.w600,
                ),
              )
            else if (attendance == null)
              const Text(
                'Belum ada aktivitas absen hari ini.',
                style: TextStyle(
                  color: AppColors.muted,
                  fontWeight: FontWeight.w600,
                ),
              )
            else ...[
              _InfoRow(
                label: 'Karyawan',
                value: attendance!.employeeName ?? '-',
              ),
              _InfoRow(label: 'Toko', value: attendance!.storeName ?? '-'),
              _InfoRow(
                label: 'Status',
                value: _attendanceStatusLabel(attendance!),
              ),
              _InfoRow(
                label: 'Jam Masuk',
                value: _formatWibTime(attendance!.clockIn),
              ),
              _InfoRow(
                label: 'Jam Pulang',
                value: _formatWibTime(attendance!.clockOut),
              ),
              _CoordinateInfoRow(
                label: 'Koordinat',
                value: attendance!.locationCoordinates ?? '-',
              ),
            ],
          ],
        ),
      ),
    );
  }
}

String _formatWibTime(String? value) {
  if (value == null || value.isEmpty) return '-';

  final parsed = DateTime.tryParse(value);
  if (parsed != null) {
    final wib = parsed.isUtc
        ? parsed.toUtc().add(const Duration(hours: 7))
        : parsed;
    return '${_twoDigits(wib.hour)}:${_twoDigits(wib.minute)} WIB';
  }

  final parts = value.split(':');
  if (parts.length >= 2) {
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour != null && minute != null) {
      return '${_twoDigits(hour)}:${_twoDigits(minute)} WIB';
    }
  }

  return '$value WIB';
}

String _attendanceStatusLabel(Attendance attendance) {
  if (attendance.clockIn != null && attendance.clockOut == null) {
    return 'Sedang bekerja';
  }
  if (attendance.clockIn != null && attendance.clockOut != null) {
    return 'Selesai absen hari ini';
  }
  return attendance.status;
}

String _twoDigits(int value) => value.toString().padLeft(2, '0');

class _CoordinateInfoRow extends StatelessWidget {
  const _CoordinateInfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final canOpen = value.trim().isNotEmpty && value != '-';
    return _InfoRow(
      label: label,
      value: value,
      isLink: canOpen,
      onTap: canOpen ? () => _openMaps(context, value) : null,
    );
  }

  Future<void> _openMaps(BuildContext context, String coordinates) async {
    final query = Uri.encodeComponent(coordinates.trim());
    final uri = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=$query',
    );
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tidak dapat membuka Google Maps.')),
      );
    }
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.label,
    required this.value,
    this.isLink = false,
    this.onTap,
  });

  final String label;
  final String value;
  final bool isLink;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: const TextStyle(
                color: AppColors.muted,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Expanded(
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(4),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text(
                  value,
                  style: TextStyle(
                    color: isLink ? AppColors.green : AppColors.ink,
                    fontWeight: FontWeight.w800,
                    decoration: isLink ? TextDecoration.underline : null,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AttendanceTopBar extends StatelessWidget {
  const _AttendanceTopBar({required this.title});

  final String title;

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
            Expanded(
              flex: 3,
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.ink,
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            const Flexible(
              flex: 2,
              child: Align(
                alignment: Alignment.centerRight,
                child: SyncStatusIndicator(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
