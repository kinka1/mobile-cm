import 'package:calon_mantoe/core/database/local_database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Opens a fresh, isolated in-memory [LocalDatabase] for tests.
Future<LocalDatabase> openTestDatabase() async {
  sqfliteFfiInit();
  return LocalDatabase(
    () => databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: LocalDatabase.schemaVersion,
        singleInstance: false,
        onConfigure: LocalDatabase.configure,
        onCreate: LocalDatabase.createSchema,
      ),
    ),
  );
}
