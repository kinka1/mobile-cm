import 'package:calon_mantoe/core/database/local_database.dart';
import 'package:calon_mantoe/features/cashier/data/local/local_printer_logo_format_repository.dart';
import 'package:calon_mantoe/features/cashier/domain/entities/receipt_logo_format.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_database.dart';

void main() {
  late LocalDatabase database;
  late LocalPrinterLogoFormatRepository repository;

  setUp(() async {
    database = await openTestDatabase();
    repository = LocalPrinterLogoFormatRepository(database.kv);
  });

  test('unknown printer has no format', () async {
    expect(await repository.formatFor('AA:AA'), isNull);
  });

  test('format is saved per printer', () async {
    await repository.saveFormat('AA:AA', ReceiptLogoFormat.bitImage8);
    await repository.saveFormat('BB:BB', ReceiptLogoFormat.raster);

    expect(await repository.formatFor('AA:AA'), ReceiptLogoFormat.bitImage8);
    expect(await repository.formatFor('BB:BB'), ReceiptLogoFormat.raster);
  });

  test('saving again replaces the format', () async {
    await repository.saveFormat('AA:AA', ReceiptLogoFormat.bitImage8);
    await repository.saveFormat('AA:AA', ReceiptLogoFormat.none);

    expect(await repository.formatFor('AA:AA'), ReceiptLogoFormat.none);
  });

  test('last printer key round-trips', () async {
    expect(await repository.lastPrinterKey(), isNull);

    await repository.saveLastPrinterKey('AA:AA');

    expect(await repository.lastPrinterKey(), 'AA:AA');
  });
}
