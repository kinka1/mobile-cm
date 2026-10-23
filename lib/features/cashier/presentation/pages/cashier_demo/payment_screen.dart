part of '../cashier_demo_page.dart';

enum _PaymentMethod {
  cash('cash', 'Tunai', Icons.payments_outlined),
  transfer('transfer', 'Transfer', Icons.account_balance_outlined),
  qris('qris', 'QRIS', Icons.qr_code_2_outlined);

  const _PaymentMethod(this.value, this.label, this.icon);

  final String value;
  final String label;
  final IconData icon;
}

enum _DiscountType {
  amount('Nominal'),
  percent('Persen');

  const _DiscountType(this.label);

  final String label;
}

enum _OrderType {
  takeaway('takeaway', 'Takeaway'),
  dineInCashier('dine_in_cashier', 'Dine-In Kasir');

  const _OrderType(this.value, this.label);

  final String value;
  final String label;
}

class PaymentScreen extends ConsumerStatefulWidget {
  const PaymentScreen({super.key, required this.onBack, required this.onPaid});

  final VoidCallback onBack;
  final ValueChanged<PosOrder> onPaid;

  @override
  ConsumerState<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends ConsumerState<PaymentScreen> {
  final _discountController = TextEditingController();
  final _cashPaidController = TextEditingController();
  final _tableLabelController = TextEditingController();
  final _customerNameController = TextEditingController();
  _PaymentMethod _method = _PaymentMethod.cash;
  _DiscountType _discountType = _DiscountType.amount;
  _OrderType _orderType = _OrderType.takeaway;
  var _isSubmittingPayment = false;

  @override
  void dispose() {
    _discountController.dispose();
    _cashPaidController.dispose();
    _tableLabelController.dispose();
    _customerNameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cart = ref.watch(cartControllerProvider);
    // Only the input is read here; OrderTotals does the maths, so what is
    // shown is what the order stores.
    final subtotal = OrderTotals.subtotalOf(cart.items);
    final percent = _discountType == _DiscountType.percent;
    final typedPercent = percent
        ? _parsePercent(_discountController.text)
        : 0.0;
    final percentInvalid = typedPercent == null;
    final discountInput = percent
        ? typedPercent ?? 0
        : _parseMoney(_discountController.text);
    final discount = _discountType == _DiscountType.percent
        ? subtotal * discountInput / 100
        : discountInput;
    final cashPaid = _parseMoney(_cashPaidController.text);
    final totals = OrderTotals.preview(
      items: cart.items,
      discount: discount,
      paymentMethod: _method.value,
      amountPaid: _method == _PaymentMethod.cash ? cashPaid : null,
    );
    final change = totals.changeAmount ?? 0;
    final canSubmit =
        !cart.isEmpty &&
        !cart.isCheckingOut &&
        !cart.isSaving &&
        !_isSubmittingPayment &&
        discount >= 0 &&
        discount <= subtotal &&
        !percentInvalid &&
        (_discountType != _DiscountType.percent || discountInput <= 100) &&
        !totals.isUnderpaid;

    return Column(
      children: [
        _TopBar(title: 'Pembayaran', back: true, onBack: widget.onBack),
        Expanded(
          child: cart.isEmpty
              ? const _CenteredMessage(message: 'Keranjang masih kosong.')
              : ListView(
                  padding: const EdgeInsets.all(24),
                  children: [
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 900),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Ringkasan Pesanan', style: _Styles.title),
                            const SizedBox(height: 16),
                            _PaymentSummaryCard(totals: totals),
                            const SizedBox(height: 22),
                            for (final item in cart.items)
                              _OrderItemSummary(
                                name: item.displayName,
                                quantity: item.quantity,
                                subtotal: item.subtotal,
                                notes: item.notes,
                                modifiers: item.modifiers,
                              ),
                            const SizedBox(height: 26),
                            Text('Tipe Pesanan', style: _Styles.heading),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 10,
                              runSpacing: 10,
                              children: [
                                for (final type in _OrderType.values)
                                  ChoiceChip(
                                    label: Text(type.label),
                                    selected: type == _orderType,
                                    selectedColor: AppColors.red.withValues(
                                      alpha: .1,
                                    ),
                                    labelStyle: TextStyle(
                                      color: type == _orderType
                                          ? AppColors.red
                                          : AppColors.ink,
                                      fontWeight: FontWeight.w800,
                                    ),
                                    side: BorderSide(
                                      color: type == _orderType
                                          ? AppColors.red
                                          : AppColors.line,
                                    ),
                                    onSelected: (_) => setState(() {
                                      _orderType = type;
                                      if (type != _OrderType.dineInCashier) {
                                        _tableLabelController.clear();
                                      }
                                    }),
                                  ),
                              ],
                            ),
                            if (_orderType == _OrderType.dineInCashier) ...[
                              const SizedBox(height: 12),
                              TextField(
                                controller: _tableLabelController,
                                textInputAction: TextInputAction.next,
                                maxLength: TextLimits.tableLabel,
                                onChanged: (_) => setState(() {}),
                                decoration: const InputDecoration(
                                  hintText: 'Label meja, contoh: Meja 01',
                                  border: OutlineInputBorder(),
                                  counterText: '',
                                ),
                              ),
                            ],
                            const SizedBox(height: 12),
                            TextField(
                              controller: _customerNameController,
                              maxLength: TextLimits.customerName,
                              onChanged: (_) => setState(() {}),
                              decoration: const InputDecoration(
                                hintText: 'Nama customer (opsional)',
                                border: OutlineInputBorder(),
                                counterText: '',
                              ),
                            ),
                            const SizedBox(height: 26),
                            Text('Diskon Opsional', style: _Styles.heading),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 10,
                              runSpacing: 10,
                              children: [
                                for (final type in _DiscountType.values)
                                  ChoiceChip(
                                    label: Text(type.label),
                                    selected: type == _discountType,
                                    selectedColor: AppColors.red.withValues(
                                      alpha: .1,
                                    ),
                                    labelStyle: TextStyle(
                                      color: type == _discountType
                                          ? AppColors.red
                                          : AppColors.ink,
                                      fontWeight: FontWeight.w800,
                                    ),
                                    side: BorderSide(
                                      color: type == _discountType
                                          ? AppColors.red
                                          : AppColors.line,
                                    ),
                                    onSelected: (_) => setState(() {
                                      _discountType = type;
                                      _discountController.clear();
                                    }),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            TextField(
                              controller: _discountController,
                              keyboardType:
                                  _discountType == _DiscountType.percent
                                  ? const TextInputType.numberWithOptions(
                                      decimal: true,
                                    )
                                  : TextInputType.number,
                              inputFormatters: [
                                FilteringTextInputFormatter.allow(
                                  RegExp(r'[0-9.,]'),
                                ),
                              ],
                              onChanged: (_) => setState(() {}),
                              decoration: InputDecoration(
                                hintText: _discountType == _DiscountType.percent
                                    ? 'Persentase diskon'
                                    : 'Nominal diskon',
                                suffixText:
                                    _discountType == _DiscountType.percent
                                    ? '%'
                                    : null,
                                border: const OutlineInputBorder(),
                              ),
                            ),
                            if (_discountType == _DiscountType.amount &&
                                discount > subtotal) ...[
                              const SizedBox(height: 8),
                              const Text(
                                'Diskon tidak boleh melebihi subtotal.',
                                style: TextStyle(
                                  color: AppColors.red,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                            if (percentInvalid) ...[
                              const SizedBox(height: 8),
                              const Text(
                                'Format persen tidak valid. Contoh: 7,5',
                                style: TextStyle(
                                  color: AppColors.red,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                            if (_discountType == _DiscountType.percent &&
                                discountInput > 100) ...[
                              const SizedBox(height: 8),
                              const Text(
                                'Diskon persen tidak boleh lebih dari 100%.',
                                style: TextStyle(
                                  color: AppColors.red,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                            if (totals.discount > 0) ...[
                              const SizedBox(height: 8),
                              Text(
                                'Diskon dihitung: ${_formatRupiah(totals.discount.toDouble())}',
                                style: const TextStyle(
                                  color: AppColors.muted,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                            const SizedBox(height: 26),
                            Text('Metode Pembayaran', style: _Styles.heading),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 12,
                              runSpacing: 12,
                              children: [
                                for (final method in _PaymentMethod.values)
                                  _PaymentMethodChip(
                                    method: method,
                                    selected: method == _method,
                                    onTap: () => setState(() {
                                      _method = method;
                                      if (method != _PaymentMethod.cash) {
                                        _cashPaidController.clear();
                                      }
                                    }),
                                  ),
                              ],
                            ),
                            if (_method == _PaymentMethod.cash) ...[
                              const SizedBox(height: 24),
                              Text('Uang Diterima', style: _Styles.heading),
                              const SizedBox(height: 10),
                              TextField(
                                controller: _cashPaidController,
                                keyboardType: TextInputType.number,
                                onChanged: (_) => setState(() {}),
                                decoration: const InputDecoration(
                                  hintText: 'Nominal uang diterima',
                                  border: OutlineInputBorder(),
                                ),
                              ),
                              const SizedBox(height: 12),
                              _InfoRow(
                                label: 'Kembalian',
                                value: totals.isUnderpaid
                                    ? 'Pembayaran kurang'
                                    : _formatRupiah(change.toDouble()),
                                bold: true,
                              ),
                            ],
                            const SizedBox(height: 30),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton(
                                onPressed: canSubmit
                                    ? () => _submit(
                                        orderType: _orderType.value,
                                        tableLabel: _tableLabelController.text,
                                        customerName:
                                            _customerNameController.text,
                                        discount: totals.discount.toDouble(),
                                        amountPaid: cashPaid,
                                      )
                                    : null,
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppColors.red,
                                  padding: const EdgeInsets.all(18),
                                ),
                                child:
                                    cart.isCheckingOut || _isSubmittingPayment
                                    ? const SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(
                                          color: Colors.white,
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : Text(
                                        'Simpan Pembayaran ${_method.label}',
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

  Future<void> _submit({
    required String orderType,
    String? tableLabel,
    String? customerName,
    required double discount,
    required double amountPaid,
  }) async {
    if (_isSubmittingPayment) return;

    setState(() => _isSubmittingPayment = true);
    try {
      final order = await ref
          .read(cartControllerProvider.notifier)
          .checkout(
            orderType: orderType,
            paymentMethod: _method.value,
            amountPaid: amountPaid,
            discount: discount,
            tableLabel: tableLabel,
            customerName: customerName,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Pembayaran ${_method.label} berhasil')),
      );
      widget.onPaid(order);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
      setState(() => _isSubmittingPayment = false);
    }
  }
}

class _PaymentSummaryCard extends StatelessWidget {
  const _PaymentSummaryCard({required this.totals});

  final OrderTotals totals;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        children: [
          _InfoRow(
            label: 'Subtotal',
            value: _formatRupiah(totals.subtotal.toDouble()),
          ),
          _InfoRow(
            label: 'Diskon',
            value: '-${_formatRupiah(totals.discount.toDouble())}',
          ),
          const Divider(color: AppColors.line),
          _InfoRow(
            label: 'Total Bayar',
            value: _formatRupiah(totals.total.toDouble()),
            bold: true,
          ),
        ],
      ),
    );
  }
}

class _PaymentMethodChip extends StatelessWidget {
  const _PaymentMethodChip({
    required this.method,
    required this.selected,
    required this.onTap,
  });

  final _PaymentMethod method;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: 190,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        decoration: BoxDecoration(
          color: selected ? AppColors.red.withValues(alpha: .08) : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: selected ? AppColors.red : AppColors.line),
        ),
        child: Row(
          children: [
            Icon(method.icon, color: selected ? AppColors.red : AppColors.ink),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                method.label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: selected ? AppColors.red : AppColors.ink,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
