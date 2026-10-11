// PreToolUse hook: blocks actions that break the rules in AGENTS.md › Constraints.
import { execSync } from 'node:child_process';

import { checkClaudeToolUse } from '../../.agents/policy/policy.mjs';

const input = JSON.parse(await readStdin());
const toolInput = input.tool_input ?? {};
const needsBranch = /\bgit\s+commit\b/.test(toolInput.command ?? '');
const verdict = checkClaudeToolUse(input.tool_name, toolInput, {
  branch: needsBranch ? currentBranch(input.cwd) : '',
});

if (verdict) {
  process.stdout.write(
    JSON.stringify({
      hookSpecificOutput: {
        hookEventName: 'PreToolUse',
        permissionDecision: verdict.action,
        permissionDecisionReason: verdict.reason,
      },
    }),
  );
}

function currentBranch(cwd) {
  try {
    return execSync('git rev-parse --abbrev-ref HEAD', {
      cwd: cwd || process.env.CLAUDE_PROJECT_DIR,
      encoding: 'utf8',
      stdio: ['ignore', 'pipe', 'ignore'],
    }).trim();
  } catch {
    return '';
  }
}

async function readStdin() {
  let data = '';
  for await (const chunk of process.stdin) data += chunk;
  return data || '{}';
}
