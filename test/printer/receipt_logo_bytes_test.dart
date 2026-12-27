import 'package:calon_mantoe/features/cashier/data/repositories/bluetooth_receipt_printer.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/receipt_logo_format.dart';
import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

const _escStar = [0x1B, 0x2A];
const _escStar24 = [0x1B, 0x2A, 33];
const _escStar8 = [0x1B, 0x2A, 1];
const _gsV0 = [0x1D, 0x76, 0x30];
const _escInit = [0x1B, 0x40];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Generator generator;

  setUp(() async {
    generator = Generator(PaperSize.mm58, await CapabilityProfile.load());
  });

  test('raster logo uses GS v 0 and no ESC *', () {
    final bytes = receiptLogoBytes(
      generator,
      _logo(),
      ReceiptLogoFormat.raster,
    );

    // GS v 0, m=0, 3 bytes wide (24 px), 30 rows.
    expect(_indexOf(bytes, [..._gsV0, 0, 3, 0, 30, 0]), isNot(-1));
    expect(_indexOf(bytes, _escStar), -1);
  });

  test('raster logo pads a width that is not a multiple of 8', () {
    final bytes = receiptLogoBytes(
      generator,
      _logo(width: 20),
      ReceiptLogoFormat.raster,
    );

    final header = _indexOf(bytes, [..._gsV0, 0, 3, 0, 30, 0]);
    expect(header, isNot(-1));
    final data = bytes.sublist(header + 8);
    expect(data, hasLength(3 * 30));
    expect(data.any((byte) => byte != 0), isTrue);
  });

  test('24-dot logo uses ESC * 33', () {
    final bytes = receiptLogoBytes(
      generator,
      _logo(),
      ReceiptLogoFormat.bitImage24,
    );

    // ESC * 33 with 24 columns: the logo width.
    expect(_indexOf(bytes, [..._escStar24, 24, 0]), isNot(-1));
    expect(_indexOf(bytes, _gsV0), -1);
  });

  test('8-dot logo uses ESC * 1 with one byte per column', () {
    final bytes = receiptLogoBytes(
      generator,
      _logo(),
      ReceiptLogoFormat.bitImage8,
    );

    // 30 rows squashed to 10, so two strips of 8 rows.
    const header = [..._escStar8, 24, 0];
    final strips = <int>[];
    for (var at = _indexOf(bytes, header); at != -1;) {
      strips.add(at);
      at = _indexOf(bytes, header, at + 1);
    }
    expect(strips, hasLength(2));
    for (final strip in strips) {
      final end = strip + header.length + 24;
      expect(bytes[end], 0x0A, reason: 'one byte per column, then LF');
    }
    final firstStrip = bytes.sublist(strips.first + 5, strips.first + 5 + 24);
    expect(firstStrip.any((byte) => byte != 0), isTrue);
    expect(_indexOf(bytes, _escStar24), -1);
    expect(_indexOf(bytes, _gsV0), -1);
  });

  test('no-logo format sends no bytes', () {
    expect(
      receiptLogoBytes(generator, _logo(), ReceiptLogoFormat.none),
      isEmpty,
    );
  });

  test('logo test slip numbers the three formats in testable order', () {
    final bytes = logoTestBytes(generator, _logo(), printerName: 'RPP02N');

    expect(_indexOf(bytes, 'Printer: RPP02N'.codeUnits), isNot(-1));
    final labels = [
      '1. Raster',
      '2. Gambar 24 titik',
      '3. Gambar 8 titik',
    ].map((label) => label.codeUnits).toList();
    const images = [_gsV0, _escStar24, _escStar8];
    expect(ReceiptLogoFormat.testable, [
      ReceiptLogoFormat.raster,
      ReceiptLogoFormat.bitImage24,
      ReceiptLogoFormat.bitImage8,
    ]);

    var previous = _indexOf(bytes, 'TES FORMAT LOGO'.codeUnits);
    expect(previous, isNot(-1));
    for (var i = 0; i < labels.length; i++) {
      final label = _indexOf(bytes, labels[i], previous);
      expect(label, isNot(-1), reason: 'label ${i + 1} after the previous');
      final reset = _indexOf(bytes, _escInit, previous);
      expect(reset, lessThan(label), reason: 'ESC @ before sample ${i + 1}');
      final image = _indexOf(bytes, images[i], label);
      expect(image, isNot(-1), reason: 'sample ${i + 1} image after label');
      previous = image;
    }
  });
}

/// A [width]×[height] white logo with a black block in the middle.
img.Image _logo({int width = 24, int height = 30}) {
  final logo = img.Image(width: width, height: height);
  img.fill(logo, color: img.ColorRgb8(255, 255, 255));
  img.fillRect(
    logo,
    x1: 4,
    y1: 6,
    x2: width - 5,
    y2: height - 7,
    color: img.ColorRgb8(0, 0, 0),
  );
  return logo;
}

int _indexOf(List<int> haystack, List<int> needle, [int start = 0]) {
  for (var i = start; i <= haystack.length - needle.length; i++) {
    var match = true;
    for (var j = 0; j < needle.length; j++) {
      if (haystack[i + j] != needle[j]) {
        match = false;
        break;
      }
    }
    if (match) return i;
  }
  return -1;
}
