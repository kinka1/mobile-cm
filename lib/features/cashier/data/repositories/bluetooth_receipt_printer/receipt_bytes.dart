part of '../bluetooth_receipt_printer.dart';

/// The Test Struk slip: a payment receipt built exactly like a real one,
/// with sample items, the [logoFormat] of the connected printer and a
/// closing that marks it as a test, so it is never taken for a sale.
Future<List<int>> sampleReceiptBytes(
  Generator generator, {
  String? operatorName,
  required ReceiptLogoFormat logoFormat,
  required DateTime printedAt,
}) {
  return _buildPaymentReceiptBytes(
    generator,
    _sampleReceiptOrder(printedAt),
    operatorName: operatorName,
    logoFormat: logoFormat,
    closing: const ['STRUK TES PRINTER', 'BUKAN BUKTI PEMBAYARAN'],
  );
}

PosOrder _sampleReceiptOrder(DateTime printedAt) {
  return PosOrder(
    id: 0,
    orderNumber: 'CONTOH',
    subtotal: 63000,
    discount: 0,
    totalAmount: 63000,
    paymentMethod: 'cash',
    paymentStatus: 'paid',
    orderStatus: 'preparing',
    amountPaid: 100000,
    changeAmount: 37000,
    createdAt: printedAt.toUtc().toIso8601String(),
    details: const [
      PosOrderItem(
        productId: 0,
        productName: 'Matcha OG',
        quantity: 2,
        unitPrice: 18000,
        subtotal: 36000,
      ),
      PosOrderItem(
        productId: 0,
        productName: 'Butterscotch',
        quantity: 1,
        unitPrice: 22000,
        subtotal: 27000,
        modifiers: [PosModifier(id: 0, name: 'Extra Shot', priceDelta: 5000)],
      ),
    ],
  );
}

/// The [logo] as printer commands in [format]; empty for
/// [ReceiptLogoFormat.none].
List<int> receiptLogoBytes(
  Generator generator,
  img.Image logo,
  ReceiptLogoFormat format,
) {
  return switch (format) {
    ReceiptLogoFormat.raster => generator.imageRaster(
      _padToByteWidth(logo),
      align: PosAlign.center,
    ),
    ReceiptLogoFormat.bitImage24 => generator.image(
      logo,
      align: PosAlign.center,
    ),
    ReceiptLogoFormat.bitImage8 => _bitImage8Bytes(generator, logo),
    ReceiptLogoFormat.none => const [],
  };
}

/// A slip with the [logo] in every [ReceiptLogoFormat.testable] format,
/// numbered from 1, so the cashier can pick the one that prints cleanly.
List<int> logoTestBytes(
  Generator generator,
  img.Image logo, {
  String? printerName,
}) {
  final name = printerName?.trim();
  return [
    ...generator.reset(),
    ...generator.text(
      'TES FORMAT LOGO',
      styles: const PosStyles(align: PosAlign.center, bold: true),
    ),
    if (name != null && name.isNotEmpty)
      ...generator.text(
        'Printer: $name',
        styles: const PosStyles(align: PosAlign.center),
      ),
    ...generator.hr(),
    for (final (index, format) in ReceiptLogoFormat.testable.indexed) ...[
      // A sample the printer misreads must not spoil the next one.
      ...generator.reset(),
      ...generator.text(
        '${index + 1}. ${format.label}',
        styles: const PosStyles(bold: true),
      ),
      ...receiptLogoBytes(generator, logo, format),
      ...generator.feed(1),
      ...generator.hr(),
    ],
    ...generator.reset(),
    ...generator.text(
      'Pilih nomor logo yang rapi',
      styles: const PosStyles(align: PosAlign.center),
    ),
    ...generator.text(
      'di menu Pengaturan aplikasi.',
      styles: const PosStyles(align: PosAlign.center),
    ),
    ...generator.feed(3),
  ];
}

/// [logo] widened on a white canvas to a multiple of 8 pixels:
/// `Generator.imageRaster` blanks any other width.
img.Image _padToByteWidth(img.Image logo) {
  final remainder = logo.width % 8;
  if (remainder == 0) return logo;
  return img.copyExpandCanvas(
    logo,
    newWidth: logo.width + 8 - remainder,
    newHeight: logo.height,
    position: img.ExpandCanvasPosition.topLeft,
    backgroundColor: img.ColorRgb8(255, 255, 255),
  );
}

/// [logo] as `ESC * 1` strips: one byte per column, top row in the high bit.
///
/// Most printers print each 8-dot row three dots tall, so the logo is
/// squashed to a third of its height to keep its shape.
List<int> _bitImage8Bytes(Generator generator, img.Image logo) {
  final rows = (logo.height / 3).round();
  final squashed = img.copyResize(
    logo,
    width: logo.width,
    height: rows < 8 ? 8 : rows,
    interpolation: img.Interpolation.average,
  );
  final width = squashed.width;
  final bytes = <int>[
    ...generator.setStyles(const PosStyles(align: PosAlign.center)),
    27, 51, 0, // ESC 3 0: no gap between strips.
  ];
  for (var top = 0; top < squashed.height; top += 8) {
    bytes.addAll([27, 42, 1, width % 256, width ~/ 256]);
    for (var x = 0; x < width; x++) {
      var column = 0;
      for (var bit = 0; bit < 8; bit++) {
        final y = top + bit;
        if (y < squashed.height && squashed.getPixel(x, y).luminance < 128) {
          column |= 0x80 >> bit;
        }
      }
      bytes.add(column);
    }
    bytes.add(10);
  }
  bytes.addAll([27, 50]); // ESC 2: default line spacing.
  return bytes;
}

Future<List<int>> _buildPaymentReceiptBytes(
  Generator generator,
  PosOrder order, {
  String? operatorName,
  required ReceiptLogoFormat logoFormat,
  List<String> closing = const ['Terima kasih'],
}) async {
  final logo = logoFormat == ReceiptLogoFormat.none
      ? null
      : await _loadReceiptLogo();
  final tableLabel = order.tableLabel?.trim();
  final customerName = order.customerName?.trim();
  return [
    ...generator.reset(),
    if (logo != null) ...receiptLogoBytes(generator, logo, logoFormat),
    ...generator.text(
      'CALON MANTOE',
      styles: const PosStyles(
        align: PosAlign.center,
        bold: true,
        height: PosTextSize.size2,
        width: PosTextSize.size2,
      ),
    ),
    ...generator.text(
      'Struk Pembayaran',
      styles: const PosStyles(align: PosAlign.center),
    ),
    ...generator.hr(),
    ...generator.text('Order: ${order.orderNumber}'),
    if (order.clientOrderNumber != null &&
        order.clientOrderNumber != order.orderNumber)
      ...generator.text('Struk: ${order.clientOrderNumber}'),
    ...generator.text('Tanggal: ${_formatDateTime(order.createdAt)}'),
    ...generator.text('Bayar: ${_paymentLabel(order.paymentMethod)}'),
    if (tableLabel != null && tableLabel.isNotEmpty)
      ...generator.text('Meja: $tableLabel'),
    if (customerName != null && customerName.isNotEmpty)
      ...generator.text('Pemesan: $customerName'),
    ...generator.text('Operator: ${_normalizeOperatorName(operatorName)}'),
    ...generator.hr(),
    for (final detail in order.details) ...[
      ...generator.text(
        '${_formatQuantity(detail.quantity)} x ${detail.productName}',
      ),
      for (final modifier in detail.modifiers)
        ...generator.text(
          '  ${modifier.name} +${_formatRupiah(modifier.priceDelta)}',
        ),
      if (detail.notes?.trim().isNotEmpty == true)
        ...generator.text('Catatan: ${detail.notes!.trim()}'),
      ...generator.text(
        _formatRupiah(detail.subtotal),
        styles: const PosStyles(align: PosAlign.right),
      ),
    ],
    ...generator.hr(),
    ..._receiptRow(generator, 'Subtotal', _formatRupiah(order.subtotal)),
    ..._receiptRow(generator, 'Diskon', '-${_formatRupiah(order.discount)}'),
    ..._receiptRow(
      generator,
      'Total',
      _formatRupiah(order.totalAmount),
      bold: true,
    ),
    ..._receiptRow(
      generator,
      'Dibayar',
      _formatRupiah(order.amountPaid ?? order.totalAmount),
    ),
    ..._receiptRow(
      generator,
      'Kembali',
      _formatRupiah(order.changeAmount ?? 0),
    ),
    ...generator.hr(),
    for (final line in closing)
      ...generator.text(line, styles: const PosStyles(align: PosAlign.center)),
    ...generator.feed(3),
  ];
}

List<int> _buildKitchenOrderBytes(Generator generator, PosOrder order) {
  final tableLabel = order.tableLabel?.trim();
  final customerName = order.customerName?.trim();
  return [
    ...generator.reset(),
    ...generator.text(
      'CALON MANTOE',
      styles: const PosStyles(
        align: PosAlign.center,
        bold: true,
        height: PosTextSize.size2,
        width: PosTextSize.size2,
      ),
    ),
    ...generator.text(
      'PESANAN DAPUR',
      styles: const PosStyles(align: PosAlign.center, bold: true),
    ),
    ...generator.hr(),
    ...generator.text('Order: ${order.orderNumber}'),
    ...generator.text('Tanggal: ${_formatDateTime(order.createdAt)}'),
    if (tableLabel != null && tableLabel.isNotEmpty)
      ...generator.text('Meja: $tableLabel'),
    if (customerName != null && customerName.isNotEmpty)
      ...generator.text('Pemesan: $customerName'),
    ...generator.hr(),
    for (final detail in order.details) ...[
      ...generator.text(
        '${_formatQuantity(detail.quantity)} x ${detail.productName}',
        styles: const PosStyles(bold: true),
      ),
      for (final modifier in detail.modifiers)
        ...generator.text('  ${modifier.name}'),
      if (detail.notes?.trim().isNotEmpty == true)
        ...generator.text('Catatan: ${detail.notes!.trim()}'),
    ],
    ...generator.hr(),
    ...generator.text(
      'Untuk Dapur',
      styles: const PosStyles(align: PosAlign.center),
    ),
    ...generator.feed(3),
  ];
}

List<int> _buildCashSummaryBytes(
  Generator generator, {
  required CashierSessionSummary summary,
  required List<PosOrder> orders,
  required List<CashMovement> cashMovements,
  CashierSession? session,
  String? operatorName,
}) {
  final soldQuantity = orders.fold<double>(
    0,
    (total, order) =>
        total +
        order.details.fold<double>(0, (sum, item) => sum + item.quantity),
  );
  final nonCashSales = summary.qrisSales + summary.transferSales;
  final cashFlowTotal = summary.openingCash + summary.cashIn - summary.cashOut;
  final cashInMovements = cashMovements
      .where((movement) => movement.type == 'cash_in')
      .toList(growable: false);
  final cashOutMovements = cashMovements
      .where((movement) => movement.type == 'cash_out')
      .toList(growable: false);
  final systemTotal = summary.cashSales + nonCashSales + cashFlowTotal;
  final actualCash = summary.closingCash ?? 0;
  final actualTotal = actualCash + nonCashSales;
  final difference = summary.cashDifference ?? actualTotal - systemTotal;
  final cashierName = _normalizeOperatorName(
    session?.employeeName?.trim().isNotEmpty == true
        ? session?.employeeName
        : operatorName,
  );

  return [
    ...generator.reset(),
    ...generator.text(
      'Calon Mantoe Taste',
      styles: const PosStyles(align: PosAlign.center, bold: true),
    ),
    ...generator.text(
      session?.storeName ?? 'Calon Mantoe',
      styles: const PosStyles(align: PosAlign.center),
    ),
    ...generator.hr(ch: '-'),
    ..._receiptRow(generator, 'Buka Kasir', _formatDateTime(summary.openedAt)),
    ..._receiptRow(generator, '', cashierName),
    ..._receiptRow(
      generator,
      'Tutup Kasir',
      summary.closedAt == null ? '-' : _formatDateTime(summary.closedAt),
    ),
    ..._receiptRow(generator, '', cashierName),
    ..._receiptRow(generator, 'Outlet', session?.storeName ?? '-'),
    ...generator.hr(ch: '-'),
    ..._receiptRow(
      generator,
      'Total Produk Terjual',
      _formatQuantity(soldQuantity),
    ),
    ..._receiptRow(generator, 'Transaksi Tersimpan', '0'),
    ...generator.hr(ch: '-'),
    ...generator.text(
      'DETAIL PENERIMAAN SISTEM',
      styles: const PosStyles(align: PosAlign.center, bold: true),
    ),
    ..._receiptRow(generator, 'Tunai', _formatRupiah(summary.cashSales)),
    ..._receiptRow(generator, 'Transfer', _formatRupiah(nonCashSales)),
    ..._receiptRow(generator, 'Arus Kas', _formatRupiah(cashFlowTotal)),
    ..._receiptRow(generator, 'Total', _formatRupiah(systemTotal), bold: true),
    ...generator.hr(ch: '-'),
    ...generator.text(
      'DETAIL PENERIMAAN AKTUAL',
      styles: const PosStyles(align: PosAlign.center, bold: true),
    ),
    ..._receiptRow(generator, 'Tunai', _formatRupiah(actualCash)),
    ..._receiptRow(generator, 'Nontunai & Web', _formatRupiah(nonCashSales)),
    ..._receiptRow(generator, 'Total', _formatRupiah(actualTotal), bold: true),
    ...generator.hr(ch: '-'),
    ..._receiptRow(
      generator,
      'Selisih',
      _formatSignedRupiah(difference),
      bold: true,
    ),
    ...generator.text('(Penerimaan aktual - Penerimaan Sistem)'),
    ...generator.hr(ch: '-'),
    ...generator.text(
      'DETAIL ARUS KAS',
      styles: const PosStyles(align: PosAlign.center, bold: true),
    ),
    ..._receiptRow(generator, 'KAS AWAL', _formatRupiah(summary.openingCash)),
    ..._receiptRow(generator, 'KAS MASUK', ''),
    if (cashInMovements.isEmpty && summary.cashIn > 0)
      ..._receiptRow(generator, 'uang masuk', _formatRupiah(summary.cashIn)),
    for (final movement in cashInMovements)
      ..._receiptRow(
        generator,
        _cashMovementReceiptLabel(movement),
        _formatRupiah(movement.amount),
      ),
    ..._receiptRow(generator, 'KAS KELUAR', ''),
    if (cashOutMovements.isEmpty && summary.cashOut > 0)
      ..._receiptRow(
        generator,
        'uang keluar',
        _formatSignedRupiah(-summary.cashOut),
      ),
    for (final movement in cashOutMovements)
      ..._receiptRow(
        generator,
        _cashMovementReceiptLabel(movement),
        _formatSignedRupiah(-movement.amount),
      ),
    ..._receiptRow(
      generator,
      'Total',
      _formatRupiah(cashFlowTotal),
      bold: true,
    ),
    ...generator.feed(3),
  ];
}

String _paymentLabel(String method) {
  return switch (method) {
    'cash' => 'Tunai',
    'qris' => 'QRIS',
    'transfer' => 'Transfer',
    _ => method,
  };
}

String _formatDateTime(String? source) {
  final date = _parseWibDate(source);
  if (date == null) return '-';
  return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year} ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')} WIB';
}

DateTime? _parseWibDate(String? source) {
  final text = source?.trim();
  if (text == null || text.isEmpty) return null;
  final date = DateTime.tryParse(text);
  if (date == null) return null;
  final hasExplicitTimezone =
      text.endsWith('Z') || RegExp(r'[+-]\d\d:?\d\d$').hasMatch(text);
  if (!hasExplicitTimezone) return date;
  return date.toUtc().add(const Duration(hours: 7));
}

String _formatQuantity(num value) {
  if (value % 1 == 0) return value.round().toString();
  return value.toStringAsFixed(2);
}

String _formatRupiah(double value) {
  final number = value.round().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < number.length; i++) {
    final position = number.length - i;
    buffer.write(number[i]);
    if (position > 1 && position % 3 == 1) {
      buffer.write('.');
    }
  }
  return 'Rp$buffer';
}

String _formatSignedRupiah(double value) {
  if (value < 0) return '-${_formatRupiah(value.abs())}';
  return _formatRupiah(value);
}

String _cashMovementReceiptLabel(CashMovement movement) {
  final description = movement.description?.trim();
  if (description != null && description.isNotEmpty) return description;
  final category = movement.category?.trim();
  if (category != null && category.isNotEmpty) return category;
  return movement.type == 'cash_in' ? 'uang masuk' : 'uang keluar';
}

List<int> _receiptRow(
  Generator generator,
  String label,
  String value, {
  bool bold = false,
}) {
  return generator.row([
    PosColumn(
      text: label,
      width: 6,
      styles: PosStyles(bold: bold),
    ),
    PosColumn(
      text: value,
      width: 6,
      styles: PosStyles(align: PosAlign.right, bold: bold),
    ),
  ]);
}

String _normalizeOperatorName(String? value) {
  final text = value?.trim();
  if (text == null || text.isEmpty) return '-';
  return text;
}

Future<img.Image?> _loadReceiptLogo() async {
  final data = await rootBundle.load('asstes/icons/logo untuk struk.jpeg');
  final decoded = img.decodeImage(data.buffer.asUint8List());
  if (decoded == null) return null;

  final cropped = _cropWhiteBorder(decoded);
  return img.copyResize(
    cropped,
    width: 120,
    interpolation: img.Interpolation.average,
  );
}

img.Image _cropWhiteBorder(img.Image source) {
  var left = source.width;
  var top = source.height;
  var right = 0;
  var bottom = 0;

  for (var y = 0; y < source.height; y++) {
    for (var x = 0; x < source.width; x++) {
      final pixel = source.getPixel(x, y);
      if (pixel.r < 245 || pixel.g < 245 || pixel.b < 245) {
        if (x < left) left = x;
        if (x > right) right = x;
        if (y < top) top = y;
        if (y > bottom) bottom = y;
      }
    }
  }

  if (right <= left || bottom <= top) return source;

  const padding = 18;
  final x = (left - padding).clamp(0, source.width - 1);
  final y = (top - padding).clamp(0, source.height - 1);
  final width = (right - left + 1 + padding * 2).clamp(1, source.width - x);
  final height = (bottom - top + 1 + padding * 2).clamp(1, source.height - y);

  return img.copyCrop(source, x: x, y: y, width: width, height: height);
}
