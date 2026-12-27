part of '../cashier_demo_page.dart';

/// Offers the logo test slip for a printer whose logo format has not been
/// checked. True means the cashier wants it printed.
Future<bool?> _showPrinterLogoOfferDialog(
  BuildContext context, {
  required String printerName,
}) {
  return showDialog<bool>(
    context: context,
    builder: (context) => _PrinterLogoDialog(
      title: 'Printer Baru Terhubung',
      message:
          'Format logo untuk printer $printerName belum dicek. Cetak 1 lembar '
          'tes untuk memilih format yang logonya rapi?',
      cancelLabel: 'Nanti',
      confirmLabel: 'Cetak Tes',
      onConfirm: () => Navigator.of(context).pop(true),
    ),
  );
}

/// Asks which numbered logo on the test slip printed cleanly; null when the
/// cashier cancels.
Future<ReceiptLogoFormat?> _showPrinterLogoChoiceDialog(BuildContext context) {
  return showDialog<ReceiptLogoFormat>(
    context: context,
    builder: (context) => const _PrinterLogoChoiceDialog(),
  );
}

class _PrinterLogoChoiceDialog extends StatefulWidget {
  const _PrinterLogoChoiceDialog();

  @override
  State<_PrinterLogoChoiceDialog> createState() =>
      _PrinterLogoChoiceDialogState();
}

class _PrinterLogoChoiceDialogState extends State<_PrinterLogoChoiceDialog> {
  ReceiptLogoFormat? _selected;

  @override
  Widget build(BuildContext context) {
    final selected = _selected;
    return _PrinterLogoDialog(
      title: 'Pilih Format Logo',
      message: 'Lihat kertas tes. Logo nomor berapa yang tercetak rapi?',
      cancelLabel: 'Batal',
      confirmLabel: 'Simpan',
      onConfirm: selected == null
          ? null
          : () => Navigator.of(context).pop(selected),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, format) in ReceiptLogoFormat.testable.indexed)
            _PrinterLogoOption(
              label: '${index + 1} · ${format.label}',
              selected: selected == format,
              onTap: () => setState(() => _selected = format),
            ),
          _PrinterLogoOption(
            label: 'Tidak ada yang rapi (cetak tanpa logo)',
            selected: selected == ReceiptLogoFormat.none,
            onTap: () => setState(() => _selected = ReceiptLogoFormat.none),
          ),
        ],
      ),
    );
  }
}

class _PrinterLogoOption extends StatelessWidget {
  const _PrinterLogoOption({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.red : AppColors.ink;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          foregroundColor: color,
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.all(16),
          side: BorderSide(
            color: selected ? AppColors.red : AppColors.line,
            width: selected ? 2 : 1,
          ),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        ),
        child: Text(
          label,
          style: TextStyle(color: color, fontWeight: FontWeight.w800),
        ),
      ),
    );
  }
}

/// Cashier modal with a title, a message, optional content and Batal-style
/// and main buttons. The main button is disabled while [onConfirm] is null.
class _PrinterLogoDialog extends StatelessWidget {
  const _PrinterLogoDialog({
    required this.title,
    required this.message,
    required this.cancelLabel,
    required this.confirmLabel,
    required this.onConfirm,
    this.child,
  });

  final String title;
  final String message;
  final String cancelLabel;
  final String confirmLabel;
  final VoidCallback? onConfirm;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final content = child;
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 520,
          maxHeight: MediaQuery.sizeOf(context).height - 48,
        ),
        child: CashierModalFrame(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: AppColors.ink,
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  message,
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontWeight: FontWeight.w600,
                    height: 1.4,
                  ),
                ),
                if (content != null) ...[const SizedBox(height: 20), content],
                const SizedBox(height: 26),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton(
                        onPressed: () => Navigator.of(context).pop(),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.surface,
                          foregroundColor: AppColors.ink,
                          padding: const EdgeInsets.all(16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        child: Text(cancelLabel),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: FilledButton(
                        onPressed: onConfirm,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.red,
                          padding: const EdgeInsets.all(16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        child: Text(confirmLabel),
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
