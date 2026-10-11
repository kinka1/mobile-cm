// PostToolUse hook: formats a Dart file right after an agent writes it, and
// reminds the agent to sync the design system when the app theme changed.
import { execSync } from 'node:child_process';

import { themeChangeReminder } from '../../.agents/policy/policy.mjs';

let data = '';
for await (const chunk of process.stdin) data += chunk;
const input = JSON.parse(data || '{}');
const file = input.tool_input?.file_path ?? '';

if (file.endsWith('.dart') && !file.includes('"')) {
  try {
    execSync(`dart format "${file}"`, { stdio: 'ignore' });
  } catch {
    // Syntax errors surface in the Stop gate (flutter analyze); don't block the edit.
  }
}

const reminder = themeChangeReminder(file);
if (reminder) {
  process.stdout.write(
    JSON.stringify({
      hookSpecificOutput: { hookEventName: 'PostToolUse', additionalContext: reminder },
    }),
  );
}
