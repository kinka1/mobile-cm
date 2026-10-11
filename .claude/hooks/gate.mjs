// Stop hook: the quality gate from AGENTS.md (format, analyze, test).
// Runs only when Dart sources changed, and only once per set of changes that
// already passed, so ordinary questions don't pay for a test run.
import { execSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';

let data = '';
for await (const chunk of process.stdin) data += chunk;
const input = JSON.parse(data || '{}');
if (input.stop_hook_active) process.exit(0);

const root = process.env.CLAUDE_PROJECT_DIR || input.cwd || process.cwd();
const scope = '-- lib test pubspec.yaml analysis_options.yaml';
const run = (command) =>
  execSync(command, {
    cwd: root,
    encoding: 'utf8',
    stdio: ['ignore', 'pipe', 'pipe'],
    maxBuffer: 64 * 1024 * 1024,
  });

let status;
try {
  status = run(`git status --porcelain --untracked-files=all ${scope}`);
} catch {
  process.exit(0);
}
if (!status.trim()) process.exit(0);

const stamp = join(root, '.dart_tool', 'agent-gate.ok');
const fingerprint = fingerprintOf(status);
if (existsSync(stamp) && readFileSync(stamp, 'utf8') === fingerprint) process.exit(0);

const steps = [
  ['dart format', 'dart format --output=none --set-exit-if-changed lib test'],
  ['flutter analyze', 'flutter analyze --no-pub'],
  ['flutter test', 'flutter test --no-pub'],
];
for (const [name, command] of steps) {
  try {
    run(command);
  } catch (error) {
    const output = `${error.stdout ?? ''}${error.stderr ?? ''}`.trim().split('\n').slice(-60).join('\n');
    process.stdout.write(
      JSON.stringify({
        decision: 'block',
        reason:
          `Quality gate failed at "${name}" (AGENTS.md › Quality gate). ` +
          `Fix it before finishing${name === 'dart format' ? ' (run: dart format .)' : ''}:\n${output}`,
      }),
    );
    process.exit(0);
  }
}

writeFileSync(stamp, fingerprint);
process.stdout.write(
  JSON.stringify({ systemMessage: 'Gate kualitas lulus: format, analyze, test.' }),
);

function fingerprintOf(statusText) {
  const hash = createHash('sha1').update(statusText).update(run(`git diff HEAD ${scope}`));
  for (const line of statusText.split('\n')) {
    if (!line.startsWith('?? ')) continue;
    const file = join(root, line.slice(3).trim().replace(/^"|"$/g, ''));
    if (existsSync(file)) hash.update(readFileSync(file));
  }
  return hash.digest('hex');
}
