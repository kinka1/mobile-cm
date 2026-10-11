// Blocks agent actions that break AGENTS.md › Constraints, and reminds the agent
// to sync the design system when the app theme changes.
// The rules live in .agents/policy/policy.mjs, shared with the Claude Code hooks.
import type { Plugin } from "@opencode-ai/plugin"

import { checkOpencodeToolUse, themeChangeReminder } from "../../.agents/policy/policy.mjs"

const editedPaths = (tool: string, args: any): string[] => {
  if (["write", "edit", "multiedit"].includes(tool)) return [args.filePath ?? ""]
  if (tool === "patch" || tool === "apply_patch") {
    const text: string = args.patchText ?? args.patch ?? ""
    return [...text.matchAll(/^\*\*\* (?:Add|Update) File: (.+)$/gm)].map((match) => match[1].trim())
  }
  return []
}

export const ProjectGuard: Plugin = async ({ $, directory }) => {
  const currentBranch = async () => {
    try {
      return (await $`git -C ${directory} rev-parse --abbrev-ref HEAD`.quiet().text()).trim()
    } catch {
      return ""
    }
  }

  return {
    "tool.execute.before": async (input, output) => {
      const args = output.args ?? {}
      const needsBranch = input.tool === "bash" && /\bgit\s+commit\b/.test(args.command ?? "")
      const verdict = checkOpencodeToolUse(input.tool, args, {
        branch: needsBranch ? await currentBranch() : "",
      })
      // "ask" verdicts are left to opencode.json permissions, which can prompt the user.
      if (verdict?.action === "deny") throw new Error(verdict.reason)
    },
    "tool.execute.after": async (input, output) => {
      const reminder = editedPaths(input.tool, input.args ?? {})
        .map((path) => themeChangeReminder(path))
        .find(Boolean)
      if (reminder) output.output = `${output.output}\n\n${reminder}`
    },
  }
}
