import 'package:calon_mantoe/core/database/local_database.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final localDatabaseProvider = Provider<LocalDatabase>(
  (ref) => LocalDatabase.file(),
);

final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);
