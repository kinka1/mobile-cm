/// How the logo on the payment receipt is sent to the thermal printer.
///
/// Printers do not report which image command they understand, and one they
/// misread prints as random characters. The cashier therefore picks, once
/// per printer, the format whose logo prints cleanly on a test slip.
enum ReceiptLogoFormat {
  /// `GS v 0`: the image command most 58 mm printers understand.
  raster('raster', 'Raster'),

  /// `ESC * 33`: 24-dot column image.
  bitImage24('bit_image_24', 'Gambar 24 titik'),

  /// `ESC * 1`: 8-dot column image, the oldest image command.
  bitImage8('bit_image_8', 'Gambar 8 titik'),

  /// The receipt is printed without a logo.
  none('none', 'Tanpa logo');

  const ReceiptLogoFormat(this.storageValue, this.label);

  /// Value kept in local storage.
  final String storageValue;

  /// Name shown to the cashier.
  final String label;

  /// Used for a printer whose format has not been checked yet.
  static const fallback = ReceiptLogoFormat.raster;

  /// Formats printed on the logo test slip, numbered 1, 2, 3 in this order.
  static const testable = [raster, bitImage24, bitImage8];

  /// The format stored as [value], or null when [value] is not one.
  static ReceiptLogoFormat? fromStorage(String? value) {
    for (final format in values) {
      if (format.storageValue == value) return format;
    }
    return null;
  }
}
