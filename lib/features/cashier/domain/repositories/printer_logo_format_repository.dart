import 'package:calon_mantoe/features/cashier/domain/entities/receipt_logo_format.dart';

/// The receipt logo format chosen for each printer, kept on this device.
/// A printer is identified by its Bluetooth address.
abstract class PrinterLogoFormatRepository {
  /// The format saved for [printerKey], or null when that printer has not
  /// been checked.
  Future<ReceiptLogoFormat?> formatFor(String printerKey);

  Future<void> saveFormat(String printerKey, ReceiptLogoFormat format);

  /// The printer connected last, for a connection that reports no address.
  Future<String?> lastPrinterKey();

  Future<void> saveLastPrinterKey(String printerKey);
}
