import assert from 'node:assert/strict';
import { test } from 'node:test';

import {
  checkClaudeToolUse,
  checkCommand,
  checkFileChange,
  checkOpencodeToolUse,
  themeChangeReminder,
} from './policy.mjs';

const feature = 'D:\\repo\\lib\\features\\cashier';

test('allows ordinary commands', () => {
  assert.equal(checkCommand('flutter test', { branch: 'main' }), null);
  assert.equal(checkCommand('git status', { branch: 'main' }), null);
  assert.equal(checkCommand('grep -rn build_runner docs', { branch: 'x' }), null);
});

test('denies build_runner', () => {
  for (const command of [
    'dart run build_runner build --delete-conflicting-outputs',
    'flutter pub run build_runner watch',
  ]) {
    assert.equal(checkCommand(command, { branch: 'x' })?.action, 'deny');
  }
});

test('denies banned packages and asks for any other new dependency', () => {
  assert.equal(
    checkCommand('flutter pub add riverpod_annotation', { branch: 'x' })?.action,
    'deny',
  );
  assert.equal(
    checkCommand('dart pub add dev:mocktail', { branch: 'x' })?.action,
    'deny',
  );
  assert.equal(
    checkCommand('flutter pub add go_router:^14.0.0', { branch: 'x' })?.action,
    'deny',
  );
  assert.equal(
    checkCommand('flutter pub add shimmer', { branch: 'x' })?.action,
    'ask',
  );
});

test('denies committing on main unless a branch is created first', () => {
  assert.equal(checkCommand('git commit -m "x"', { branch: 'main' })?.action, 'deny');
  assert.equal(checkCommand('git commit -m "x"', { branch: 'master' })?.action, 'deny');
  assert.equal(checkCommand('git commit -m "x"', { branch: 'fix/a' }), null);
  assert.equal(
    checkCommand('git switch -c fix/a && git add -A && git commit -m x', {
      branch: 'main',
    }),
    null,
  );
});

test('denies force push', () => {
  assert.equal(checkCommand('git push --force origin x', { branch: 'x' })?.action, 'deny');
  assert.equal(checkCommand('git push -f', { branch: 'x' })?.action, 'deny');
  assert.equal(checkCommand('git push origin fix/a', { branch: 'x' }), null);
});

test('denies generated dart files and codegen annotations', () => {
  assert.equal(checkFileChange(`${feature}\\application\\a.g.dart`, '')?.action, 'deny');
  assert.equal(checkFileChange('lib/x.freezed.dart', '')?.action, 'deny');
  assert.equal(
    checkFileChange('lib/features/a/application/a.dart', "part 'a.g.dart';")?.action,
    'deny',
  );
  assert.equal(
    checkFileChange(
      'lib/features/a/application/a.dart',
      '@riverpod\nclass A extends _$A {}',
    )?.action,
    'deny',
  );
  assert.equal(
    checkFileChange(
      'lib/features/cashier/presentation/pages/cashier_demo/a.dart',
      "part of '../cashier_demo_page.dart';",
    ),
    null,
  );
});

test('presentation must not reach data, ApiClient or Dio', () => {
  const page = `${feature}\\presentation\\pages\\x.dart`;
  for (const uri of [
    'package:calon_mantoe/features/cashier/data/repositories/api_cart_repository.dart',
    'package:calon_mantoe/core/network/api_client.dart',
    'package:dio/dio.dart',
  ]) {
    assert.equal(checkFileChange(page, `import '${uri}';`)?.action, 'deny', uri);
  }
  assert.equal(
    checkFileChange(
      page,
      "import 'package:calon_mantoe/core/network/api_exception.dart';\n" +
        "import 'package:calon_mantoe/features/cashier/application/cart_providers.dart';",
    ),
    null,
  );
});

test('domain imports only the Dart SDK and other domain files', () => {
  const entity = `${feature}\\domain\\entities\\x.dart`;
  assert.equal(checkFileChange(entity, "import 'package:flutter/material.dart';")?.action, 'deny');
  assert.equal(
    checkFileChange(entity, "import 'package:calon_mantoe/core/network/api_exception.dart';")
      ?.action,
    'deny',
  );
  assert.equal(checkFileChange(entity, "import '../../data/models/x_model.dart';")?.action, 'deny');
  assert.equal(
    checkFileChange(
      entity,
      "import 'dart:math';\nimport 'package:calon_mantoe/features/auth/domain/entities/auth_user.dart';\nimport 'product.dart';",
    ),
    null,
  );
});

test('known domain exception stays allowed', () => {
  assert.equal(
    checkFileChange(
      'lib/features/cashier/domain/repositories/order_repository.dart',
      "import 'package:calon_mantoe/features/cashier/data/models/create_cash_order_request.dart';",
    ),
    null,
  );
});

test('data, application and core keep their direction', () => {
  assert.equal(
    checkFileChange(
      'lib/features/a/data/repositories/r.dart',
      "import 'package:calon_mantoe/features/a/application/p.dart';",
    )?.action,
    'deny',
  );
  assert.equal(
    checkFileChange(
      'lib/features/a/application/p.dart',
      "import 'package:calon_mantoe/features/a/presentation/pages/x.dart';",
    )?.action,
    'deny',
  );
  assert.equal(
    checkFileChange(
      'lib/core/network/api_client.dart',
      "import 'package:calon_mantoe/features/auth/application/auth_providers.dart';",
    )?.action,
    'deny',
  );
  assert.equal(
    checkFileChange('test/widget_test.dart', "import 'package:dio/dio.dart';"),
    null,
  );
});

test('app colours come only from AppColors', () => {
  const page = `${feature}\\presentation\\pages\\x.dart`;
  for (const text of [
    'color: Color(0xFF123456)',
    'color: const Color(0x0F000000)',
    'color: Color.fromARGB(255, 1, 2, 3)',
    'color: Color.fromRGBO(1, 2, 3, 1)',
    'color: Colors.blue',
    'color: Colors.grey.shade300',
  ]) {
    assert.equal(checkFileChange(page, text)?.action, 'deny', text);
  }
  assert.equal(
    checkFileChange(
      page,
      'color: AppColors.red, bg: Colors.white, clear: Colors.transparent, ' +
        'shadow: Colors.black.withValues(alpha: .16), key: AppColors.keypadKey',
    ),
    null,
  );
  assert.equal(
    checkFileChange('lib/features/cashier/data/repositories/r.dart', 'Color(0xFF000000)')?.action,
    'deny',
  );
});

test('font family is set only by the theme', () => {
  assert.equal(
    checkFileChange(
      'lib/features/auth/presentation/pages/login_page.dart',
      "TextStyle(fontFamily: 'Montserrat')",
    )?.action,
    'deny',
  );
});

test('theme files may define colours and the font', () => {
  assert.equal(
    checkFileChange('D:\\repo\\lib\\app\\theme\\app_colors.dart', 'static const brand = Color(0xFFF44838);'),
    null,
  );
  assert.equal(checkFileChange('lib/app/theme/app_theme.dart', "fontFamily: 'Roboto'"), null);
  assert.equal(checkFileChange('test/widget_test.dart', 'Color(0xFF000000)'), null);
});

test('editing the theme reminds to update the design system', () => {
  assert.match(themeChangeReminder('D:\\repo\\lib\\app\\theme\\app_colors.dart'), /design system/i);
  assert.match(themeChangeReminder('lib/app/theme/app_theme.dart'), /tokens\.json/);
  assert.equal(themeChangeReminder('lib/features/a/presentation/x.dart'), null);
  assert.equal(themeChangeReminder(''), null);
});

test('pubspec edits cannot add banned packages', () => {
  assert.equal(checkFileChange('pubspec.yaml', '  freezed: ^3.0.0')?.action, 'deny');
  assert.equal(checkFileChange('pubspec.yaml', '  intl: ^0.20.3'), null);
});

test('claude tool adapter maps Bash, PowerShell, Write, Edit and MultiEdit', () => {
  const ctx = { branch: 'main' };
  assert.equal(
    checkClaudeToolUse('Bash', { command: 'git commit -m x' }, ctx)?.action,
    'deny',
  );
  assert.equal(
    checkClaudeToolUse('PowerShell', { command: 'dart run build_runner build' }, ctx)
      ?.action,
    'deny',
  );
  assert.equal(
    checkClaudeToolUse('Write', { file_path: 'lib/a.g.dart', content: '' }, ctx)?.action,
    'deny',
  );
  assert.equal(
    checkClaudeToolUse(
      'Edit',
      { file_path: 'lib/features/a/application/p.dart', old_string: 'x', new_string: '@riverpod' },
      ctx,
    )?.action,
    'deny',
  );
  assert.equal(
    checkClaudeToolUse(
      'MultiEdit',
      {
        file_path: 'lib/features/a/application/p.dart',
        edits: [{ old_string: 'a', new_string: 'b' }, { old_string: 'c', new_string: '@riverpod' }],
      },
      ctx,
    )?.action,
    'deny',
  );
  assert.equal(checkClaudeToolUse('Read', { file_path: 'lib/a.g.dart' }, ctx), null);
});

test('opencode tool adapter maps bash, write, edit, multiedit and patch', () => {
  const ctx = { branch: 'main' };
  assert.equal(
    checkOpencodeToolUse('bash', { command: 'git commit -m x' }, ctx)?.action,
    'deny',
  );
  assert.equal(
    checkOpencodeToolUse('write', { filePath: 'lib/a.g.dart', content: '' }, ctx)?.action,
    'deny',
  );
  assert.equal(
    checkOpencodeToolUse(
      'edit',
      { filePath: 'lib/features/a/application/p.dart', oldString: 'x', newString: '@riverpod' },
      ctx,
    )?.action,
    'deny',
  );
  assert.equal(
    checkOpencodeToolUse(
      'multiedit',
      {
        filePath: 'lib/features/a/application/p.dart',
        edits: [{ oldString: 'a', newString: '@riverpod' }],
      },
      ctx,
    )?.action,
    'deny',
  );
  assert.equal(
    checkOpencodeToolUse(
      'patch',
      {
        patchText: [
          '*** Begin Patch',
          '*** Update File: lib/features/a/presentation/pages/x.dart',
          '@@',
          "+import 'package:dio/dio.dart';",
          '*** End Patch',
        ].join('\n'),
      },
      ctx,
    )?.action,
    'deny',
  );
  assert.equal(
    checkOpencodeToolUse('edit', { filePath: 'README.md', newString: '@riverpod' }, ctx),
    null,
  );
});
