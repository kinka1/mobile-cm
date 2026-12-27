import 'package:calon_mantoe/core/database/local_database.dart';
import 'package:calon_mantoe/core/permissions/startup_permissions.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_database.dart';

void main() {
  late LocalDatabase db;
  late int requests;
  Object? failure;

  setUp(() async {
    db = await openTestDatabase();
    requests = 0;
    failure = null;
  });

  StartupPermissions permissions() => StartupPermissions(
    kv: db.kv,
    request: () async {
      requests++;
      final error = failure;
      if (error != null) throw error;
    },
  );

  test('the first launch asks for the permissions once', () async {
    await permissions().requestOnFirstLaunch();
    await permissions().requestOnFirstLaunch();

    expect(requests, 1);
  });

  test('a request that failed is made again at the next launch', () async {
    failure = PlatformException(code: 'no_activity');
    await permissions().requestOnFirstLaunch();

    failure = null;
    await permissions().requestOnFirstLaunch();
    await permissions().requestOnFirstLaunch();

    expect(requests, 2);
  });
}
