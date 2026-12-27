import 'package:calon_mantoe/core/database/local_database.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/receipt_logo_format.dart';
import 'package:calon_mantoe/features/cashier/domain/repositories/printer_logo_format_repository.dart';

/// [PrinterLogoFormatRepository] in the local `kv` table.
class LocalPrinterLogoFormatRepository implements PrinterLogoFormatRepository {
  LocalPrinterLogoFormatRepository(this._kv);

  static const _formatPrefix = 'printer_logo_format:';
  static const _lastPrinterKey = 'printer_logo_last_printer';

  final KeyValueStore _kv;

  @override
  Future<ReceiptLogoFormat?> formatFor(String printerKey) async {
    return ReceiptLogoFormat.fromStorage(
      await _kv.read('$_formatPrefix$printerKey'),
    );
  }

  @override
  Future<void> saveFormat(String printerKey, ReceiptLogoFormat format) {
    return _kv.write('$_formatPrefix$printerKey', format.storageValue);
  }

  @override
  Future<String?> lastPrinterKey() => _kv.read(_lastPrinterKey);

  @override
  Future<void> saveLastPrinterKey(String printerKey) {
    return _kv.write(_lastPrinterKey, printerKey);
  }
}
