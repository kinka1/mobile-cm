part of '../cashier_demo_page.dart';

class _DateHeader extends StatelessWidget {
  const _DateHeader({required this.date, this.amount});

  final String date;
  final String? amount;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 64,
      color: AppColors.surface,
      padding: const EdgeInsets.symmetric(horizontal: 28),
      alignment: Alignment.center,
      child: Row(
        children: [
          Text(
            date,
            style: const TextStyle(
              color: AppColors.ink,
              fontWeight: FontWeight.w700,
            ),
          ),
          const Spacer(),
          if (amount != null)
            Text(
              amount!,
              style: const TextStyle(
                color: AppColors.red,
                fontWeight: FontWeight.w800,
              ),
            ),
        ],
      ),
    );
  }
}

class _TransactionTile extends StatelessWidget {
  const _TransactionTile({
    required this.onTap,
    required this.code,
    required this.method,
    required this.amount,
    required this.time,
  });

  final VoidCallback onTap;
  final String code;
  final String method;
  final String amount;
  final String time;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 12),
      leading: const Icon(Icons.receipt_long_outlined, color: AppColors.ink),
      title: Text(code, style: _Styles.heading),
      subtitle: Text(method, style: const TextStyle(color: AppColors.ink)),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(amount, style: _Styles.heading),
              Text(time, style: const TextStyle(color: AppColors.muted)),
            ],
          ),
          const SizedBox(width: 24),
          const Icon(Icons.chevron_right),
        ],
      ),
    );
  }
}

class _CashHistoryTile extends StatelessWidget {
  const _CashHistoryTile({
    required this.name,
    required this.status,
    required this.time,
    this.onTap,
  });

  final String name;
  final String status;
  final String time;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 188, vertical: 14),
      leading: const Icon(Icons.badge_outlined),
      title: Text(name, style: _Styles.heading),
      subtitle: Text(status, style: const TextStyle(color: AppColors.muted)),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(time, style: const TextStyle(color: AppColors.muted)),
          const SizedBox(width: 18),
          const Icon(Icons.chevron_right),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({this.title, this.subtitle, required this.children});

  final String? title;
  final String? subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.surface, width: 10)),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title != null) Text(title!, style: _Styles.title),
                if (subtitle != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    subtitle!,
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                if (title != null || subtitle != null)
                  const SizedBox(height: 18),
                ...children,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value, this.bold = false});

  final String label;
  final String value;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: AppColors.ink,
                fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                color: AppColors.ink,
                fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
                height: 1.55,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OrderItemSummary extends StatelessWidget {
  const _OrderItemSummary({
    required this.name,
    required this.quantity,
    required this.subtotal,
    required this.modifiers,
    this.notes,
  });

  final String name;
  final int quantity;
  final double subtotal;
  final List<PosModifier> modifiers;
  final String? notes;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _InfoRow(
            label: '$name x ${_formatQuantity(quantity)}',
            value: _formatRupiah(subtotal),
          ),
          if (modifiers.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                modifiers
                    .map(
                      (modifier) =>
                          '${modifier.name} +${_formatRupiah(modifier.priceDelta)}',
                    )
                    .join(', '),
                style: const TextStyle(
                  color: AppColors.muted,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          if (notes?.trim().isNotEmpty == true)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Catatan: ${notes!.trim()}',
                style: const TextStyle(
                  color: AppColors.muted,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _WideOutlineButton extends StatelessWidget {
  const _WideOutlineButton({required this.label, this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: SizedBox(
        width: double.infinity,
        child: OutlinedButton(
          onPressed: onPressed,
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.all(18),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          child: Text(
            label,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
      ),
    );
  }
}

class _TwoLineTitle extends StatelessWidget {
  const _TwoLineTitle({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: _Styles.heading),
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: const TextStyle(
            color: AppColors.ink,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

class _RupiahInputFormatter extends TextInputFormatter {
  const _RupiahInputFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return TextEditingValue.empty;

    final formatted = _formatRupiahDigits(digits);
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}

String _formatRupiahDigits(String digits) {
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    final position = digits.length - i;
    buffer.write(digits[i]);
    if (position > 1 && position % 3 == 1) buffer.write('.');
  }
  return buffer.toString();
}

class _Styles {
  static const title = TextStyle(
    color: AppColors.ink,
    fontSize: 21,
    fontWeight: FontWeight.w800,
  );
  static const heading = TextStyle(
    color: AppColors.ink,
    fontSize: 16,
    fontWeight: FontWeight.w800,
  );
}
