import 'package:calon_mantoe/features/cashier/data/repositories/bluetooth_receipt_printer.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/receipt_logo_format.dart';
import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';
import 'package:flutter_test/flutter_test.dart';

const _escStar = [0x1B, 0x2A];
const _escStar8 = [0x1B, 0x2A, 1];
const _gsV0 = [0x1D, 0x76, 0x30];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Generator generator;

  setUp(() async {
    generator = Generator(PaperSize.mm58, await CapabilityProfile.load());
  });

  Future<List<int>> sample(ReceiptLogoFormat format) => sampleReceiptBytes(
    generator,
    operatorName: 'Rina',
    logoFormat: format,
    // 14:05 WIB.
    printedAt: DateTime.utc(2026, 12, 27, 7, 5),
  );

  test('the test receipt is a payment receipt marked as a test', () async {
    final text = String.fromCharCodes(await sample(ReceiptLogoFormat.raster));

    expect(text, contains('Struk Pembayaran'));
    expect(text, contains('Order: CONTOH'));
    expect(text, contains('Tanggal: 27/12/2026 14:05 WIB'));
    expect(text, contains('Bayar: Tunai'));
    expect(text, contains('Operator: Rina'));
    expect(text, contains('2 x Matcha OG'));
    expect(text, contains('1 x Butterscotch'));
    expect(text, contains('  Extra Shot +Rp5.000'));
    expect(text, contains('Rp63.000'));
    expect(text, contains('Rp100.000'));
    expect(text, contains('Rp37.000'));
    expect(text, contains('STRUK TES PRINTER'));
    expect(text, contains('BUKAN BUKTI PEMBAYARAN'));
    expect(text, isNot(contains('Terima kasih')));
  });

  test('the test receipt prints the logo in the given format', () async {
    final bytes = await sample(ReceiptLogoFormat.bitImage8);

    expect(_indexOf(bytes, _escStar8), isNot(-1));
    expect(_indexOf(bytes, _gsV0), -1);
  });

  test('the test receipt has no image without a logo', () async {
    final bytes = await sample(ReceiptLogoFormat.none);

    expect(_indexOf(bytes, _escStar), -1);
    expect(_indexOf(bytes, _gsV0), -1);
    expect(String.fromCharCodes(bytes), contains('STRUK TES PRINTER'));
  });
}

int _indexOf(List<int> bytes, List<int> pattern) {
  for (var i = 0; i <= bytes.length - pattern.length; i++) {
    var match = true;
    for (var j = 0; j < pattern.length; j++) {
      if (bytes[i + j] != pattern[j]) {
        match = false;
        break;
      }
    }
    if (match) return i;
  }
  return -1;
}
