# CLAUDE.md

@AGENTS.md

## Claude Code specifics

- `AGENTS.md` above is the full project context and constraints. This section only adds what is specific to Claude Code.
- **Project skills:** Claude Code does not auto-discover the skills in `.agents/skills/`, so read them yourself:
  - Read `.agents/skills/flutter-clean-riverpod-generator/SKILL.md` before any Flutter code change.
  - Read `.agents/skills/flutter-cashier-ui-from-examples/SKILL.md` before any cashier UI change.
  - When the user writes `gunakan skill <name>`, read that `SKILL.md` first.
- **Design system:** before UI work, read the design system with the Artifact tool (`action: "read"`, the URL in AGENTS.md §9, `path: "project/README.md"`, then the component's `README.md`). If the read is refused, rely on the summary in AGENTS.md §9 and say so.
- **Hooks:** `.claude/settings.json` wires the hooks described in AGENTS.md §7.
  - A `PreToolUse` block, or a `Stop` "Quality gate failed", is a rule violation to fix, not something to work around.
  - Dart files are auto-formatted after each edit, so re-read a file before editing it again if an edit fails to match.
- **opencode-only instructions** in AGENTS.md (`customize-opencode`, `/flutter-ui`) do not apply here.
- **Language:** reply to the user in Indonesian. Code identifiers and commands stay as they are.
