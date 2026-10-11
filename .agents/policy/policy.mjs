// Shared guard rules for AI agents working on calon_mantoe.
// Used by the Claude Code hook (.claude/hooks/guard.mjs) and the opencode
// plugin (.opencode/plugin/guard.ts). The human-readable version of these
// rules lives in AGENTS.md › Constraints; keep both in sync.
//
// Every check returns null when the action is fine, or
// { action: 'deny' | 'ask', reason } when it is not.

const SEE = ' (AGENTS.md › Constraints)';
const DESIGN_SYSTEM_URL = 'https://claude.ai/artifact/6773ZKEuC1iQwwz6twm5Xf';

const CODEGEN =
  'This project does not use code generation: providers, models and copyWith are hand-written.';
const BANNED_PACKAGES = {
  build_runner: CODEGEN,
  riverpod_generator: CODEGEN,
  riverpod_annotation: CODEGEN,
  riverpod_lint: CODEGEN,
  custom_lint: CODEGEN,
  freezed: CODEGEN,
  freezed_annotation: CODEGEN,
  json_serializable: CODEGEN,
  json_annotation: CODEGEN,
  mockito: 'Tests use hand-written _Fake* classes in test/widget_test.dart, not a mocking package.',
  mocktail: 'Tests use hand-written _Fake* classes in test/widget_test.dart, not a mocking package.',
  go_router: 'Navigation is the CashierScreen enum in CashierDemoPage; no router package.',
  auto_route: 'Navigation is the CashierScreen enum in CashierDemoPage; no router package.',
  beamer: 'Navigation is the CashierScreen enum in CashierDemoPage; no router package.',
  get: 'State management is Riverpod only.',
  provider: 'State management is Riverpod only.',
  bloc: 'State management is Riverpod only.',
  flutter_bloc: 'State management is Riverpod only.',
  mobx: 'State management is Riverpod only.',
  flutter_mobx: 'State management is Riverpod only.',
};

const KNOWN_LAYER_EXCEPTIONS = [
  {
    file: 'lib/features/cashier/domain/repositories/order_repository.dart',
    uri: 'package:calon_mantoe/features/cashier/data/models/create_cash_order_request.dart',
  },
];

const deny = (reason) => ({ action: 'deny', reason: reason + SEE });
const ask = (reason) => ({ action: 'ask', reason: reason + SEE });

export function checkCommand(command, { branch = '' } = {}) {
  if (/\b(?:dart|flutter)\s+(?:pub\s+)?run\s+build_runner\b/.test(command)) {
    return deny(`Do not run build_runner. ${CODEGEN}`);
  }

  for (const match of command.matchAll(/\b(?:dart|flutter)\s+pub\s+add\s+([^;&|\n]*)/g)) {
    const packages = match[1]
      .split(/\s+/)
      .filter((word) => word && !word.startsWith('-'))
      .map((word) => word.replace(/^(?:dev|override):/, '').split(':')[0]);
    const banned = packages.find((name) => BANNED_PACKAGES[name]);
    if (banned) return deny(`Package "${banned}" is not allowed. ${BANNED_PACKAGES[banned]}`);
    return ask(`Adding dependencies (${packages.join(', ')}) needs the user's approval.`);
  }

  if (/\bgit\s+push\b[^;&|\n]*\s(?:--force(?:-with-lease)?|-f)\b/.test(command)) {
    return deny('Force push is not allowed.');
  }

  const branchesFirst = /\bgit\s+(?:switch\s+(?:-c|-C|--create)|checkout\s+-b)\s/.test(command);
  if (/\bgit\s+commit\b/.test(command) && ['main', 'master'].includes(branch) && !branchesFirst) {
    return deny(
      `Do not commit directly to ${branch}. Create a branch first (git switch -c <type>/<topic>).`,
    );
  }

  return null;
}

export function checkFileChange(filePath, newText = '') {
  const path = filePath.replace(/\\/g, '/');

  if (/\.(?:g|freezed)\.dart$/.test(path)) {
    return deny(`Do not create generated files (${path.split('/').pop()}). ${CODEGEN}`);
  }

  if (/(?:^|\/)pubspec\.yaml$/.test(path)) {
    for (const match of newText.matchAll(/^\s+([a-z0-9_]+)\s*:/gm)) {
      if (BANNED_PACKAGES[match[1]]) {
        return deny(`Package "${match[1]}" is not allowed. ${BANNED_PACKAGES[match[1]]}`);
      }
    }
    return null;
  }

  if (!path.endsWith('.dart')) return null;

  if (/^\s*part\s+['"][^'"]+\.(?:g|freezed)\.dart['"]/m.test(newText)) {
    return deny(`Do not add part directives for generated files. ${CODEGEN}`);
  }
  if (/@(?:riverpod|Riverpod|freezed|Freezed|JsonSerializable)\b/.test(newText)) {
    return deny(`Do not use codegen annotations (@riverpod, @freezed, @JsonSerializable). ${CODEGEN}`);
  }

  return checkDesignRules(path, newText) ?? checkLayering(path, newText);
}

function checkLayering(path, newText) {
  const feature = path.match(/(?:^|\/)(lib\/features\/[^/]+\/(domain|data|application|presentation)\/.*)$/);
  const core = path.match(/(?:^|\/)(lib\/core\/.*)$/);
  if (!feature && !core) return null;

  const relativePath = (feature ?? core)[1];
  const layer = feature ? feature[2] : 'core';
  const uris = [...newText.matchAll(/^\s*(?:import|export)\s+['"]([^'"]+)['"]/gm)].map((m) => m[1]);

  for (const uri of uris) {
    const exception = KNOWN_LAYER_EXCEPTIONS.some(
      (item) => item.file === relativePath && item.uri === uri,
    );
    if (exception) continue;
    const reason = layerViolation(layer, uri);
    if (reason) return deny(`${relativePath}: ${reason} ("${uri}").`);
  }
  return null;
}

function layerViolation(layer, uri) {
  const isPackage = uri.startsWith('package:');
  const isRelative = !isPackage && !uri.startsWith('dart:');

  switch (layer) {
    case 'presentation':
      if (/\/data\//.test(uri) || /^\.\.?\/.*\bdata\//.test(uri)) {
        return 'presentation must not import the data layer; go through an application provider';
      }
      if (/core\/network\/api_client\.dart$/.test(uri) || uri.startsWith('package:dio/')) {
        return 'presentation must not touch ApiClient or Dio; only repositories in data/ may';
      }
      return null;
    case 'domain':
      if (isPackage && !/^package:calon_mantoe\/features\/[^/]+\/domain\//.test(uri)) {
        return 'domain may import only the Dart SDK and other domain files';
      }
      if (isRelative && /(?:^|\/)(?:data|application|presentation|core)\//.test(uri)) {
        return 'domain may import only the Dart SDK and other domain files';
      }
      return null;
    case 'data':
      return /\/(?:application|presentation)\//.test(uri)
        ? 'data must not import application or presentation'
        : null;
    case 'application':
      return /\/presentation\//.test(uri) ? 'application must not import presentation' : null;
    case 'core':
      return /^package:calon_mantoe\/features\//.test(uri) || /(?:^|\/)features\//.test(uri)
        ? 'core must not depend on features'
        : null;
    default:
      return null;
  }
}

export function checkClaudeToolUse(toolName, input = {}, ctx = {}) {
  switch (toolName) {
    case 'Bash':
    case 'PowerShell':
      return checkCommand(input.command ?? '', ctx);
    case 'Write':
      return checkFileChange(input.file_path ?? '', input.content ?? '');
    case 'Edit':
      return checkFileChange(input.file_path ?? '', input.new_string ?? '');
    case 'MultiEdit':
      return checkFileChange(
        input.file_path ?? '',
        (input.edits ?? []).map((edit) => edit.new_string ?? '').join('\n'),
      );
    default:
      return null;
  }
}

export function checkOpencodeToolUse(tool, args = {}, ctx = {}) {
  switch (tool) {
    case 'bash':
      return checkCommand(args.command ?? '', ctx);
    case 'write':
      return checkFileChange(args.filePath ?? '', args.content ?? '');
    case 'edit':
      return checkFileChange(args.filePath ?? '', args.newString ?? '');
    case 'multiedit':
      return checkFileChange(
        args.filePath ?? '',
        (args.edits ?? []).map((edit) => edit.newString ?? '').join('\n'),
      );
    case 'patch':
    case 'apply_patch':
      return checkPatch(args.patchText ?? args.patch ?? '');
    default:
      return null;
  }
}

function checkPatch(patchText) {
  const files = [];
  for (const line of patchText.split(/\r?\n/)) {
    const header = line.match(/^\*\*\* (?:Add|Update) File: (.+)$/);
    if (header) files.push({ path: header[1].trim(), added: [] });
    else if (line.startsWith('+') && files.length) files.at(-1).added.push(line.slice(1));
  }
  for (const file of files) {
    const verdict = checkFileChange(file.path, file.added.join('\n'));
    if (verdict) return verdict;
  }
  return null;
}

const THEME_DIR = /(?:^|\/)lib\/app\/theme\//;

function checkDesignRules(path, newText) {
  if (!/(?:^|\/)lib\//.test(path) || THEME_DIR.test(path)) return null;

  const literal = newText.match(/(?<![A-Za-z_])Color(?:\.from(?:ARGB|RGBO))?\(/);
  const material = newText.match(/(?<![A-Za-z_])Colors\.(?!(?:white|transparent|black)\b)[A-Za-z]\w*/);
  const color = literal?.[0] ?? material?.[0];
  if (color) {
    return deny(
      `Colours come from AppColors (lib/app/theme/app_colors.dart) so the app and the design system stay in sync. ` +
        `Add a named constant there and the matching design-system token instead of "${color}".`,
    );
  }
  if (/\bfontFamily\s*:/.test(newText)) {
    return deny('The font family is set once in AppTheme (Roboto); do not set fontFamily in widgets.');
  }
  return null;
}

export function themeChangeReminder(filePath) {
  if (!THEME_DIR.test(filePath.replace(/\\/g, '/'))) return null;
  return (
    'lib/app/theme changed. Update the matching tokens in the Calon Mantoe POS design system ' +
    `(project/tokens.json, ${DESIGN_SYSTEM_URL}) and AGENTS.md › Design system in the same change.`
  );
}
