part of '../cashier_demo_page.dart';

class _ReceiptCard extends StatelessWidget {
  const _ReceiptCard({required this.order, required this.operatorName});

  final PosOrder order;
  final String operatorName;

  @override
  Widget build(BuildContext context) {
    final subtotal = order.subtotal > 0
        ? order.subtotal
        : order.details.fold<double>(0, (total, item) => total + item.subtotal);
    final amountPaid = order.amountPaid ?? order.totalAmount;
    final changeAmount = order.changeAmount ?? amountPaid - order.totalAmount;
    final tableLabel = order.tableLabel?.trim();
    final customerName = order.customerName?.trim();

    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: AppColors.line),
        borderRadius: BorderRadius.circular(10),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .06),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Image.asset(
              'asstes/icons/logo untuk struk.jpeg',
              width: 74,
              height: 74,
              fit: BoxFit.contain,
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'CALON MANTOE',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.ink,
              fontSize: 22,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Struk Pembayaran',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.muted,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 22),
          _ReceiptLine(label: 'Order', value: order.orderNumber),
          if (order.clientOrderNumber != null &&
              order.clientOrderNumber != order.orderNumber)
            _ReceiptLine(label: 'Struk', value: order.clientOrderNumber!),
          _ReceiptLine(
            label: 'Tanggal',
            value: _formatDateTime(order.createdAt),
          ),
          _ReceiptLine(
            label: 'Pembayaran',
            value: _paymentLabel(order.paymentMethod),
          ),
          if (tableLabel != null && tableLabel.isNotEmpty)
            _ReceiptLine(label: 'Meja', value: tableLabel),
          if (customerName != null && customerName.isNotEmpty)
            _ReceiptLine(label: 'Pemesan', value: customerName),
          _ReceiptLine(label: 'Operator', value: operatorName),
          const Divider(height: 28, color: AppColors.line),
          for (final detail in order.details)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          '${_formatQuantity(detail.quantity)} x ${detail.productName}',
                          style: const TextStyle(
                            color: AppColors.ink,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Text(
                        _formatRupiah(detail.subtotal),
                        style: const TextStyle(
                          color: AppColors.ink,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  if (detail.modifiers.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    for (final modifier in detail.modifiers)
                      Text(
                        '${modifier.name} +${_formatRupiah(modifier.priceDelta)}',
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                  ],
                  if (detail.notes?.trim().isNotEmpty == true) ...[
                    const SizedBox(height: 3),
                    Text(
                      'Catatan: ${detail.notes!.trim()}',
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          const Divider(height: 28, color: AppColors.line),
          _ReceiptLine(label: 'Subtotal', value: _formatRupiah(subtotal)),
          _ReceiptLine(
            label: 'Diskon',
            value: '-${_formatRupiah(order.discount)}',
          ),
          _ReceiptLine(
            label: 'Total',
            value: _formatRupiah(order.totalAmount),
            bold: true,
          ),
          _ReceiptLine(label: 'Dibayar', value: _formatRupiah(amountPaid)),
          _ReceiptLine(
            label: 'Kembalian',
            value: _formatRupiah(changeAmount < 0 ? 0 : changeAmount),
          ),
          const SizedBox(height: 26),
          const Text(
            'Terima kasih',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.muted,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _ReceiptLine extends StatelessWidget {
  const _ReceiptLine({
    required this.label,
    required this.value,
    this.bold = false,
  });

  final String label;
  final String value;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: AppColors.ink,
                fontWeight: bold ? FontWeight.w900 : FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                color: AppColors.ink,
                fontWeight: bold ? FontWeight.w900 : FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
