---
description: Audit active skills, plugins, MCP servers, hooks, and CLAUDE.md bloat using community budget best practices
allowed-tools: Bash, Read, Glob, Grep
---

Perform a fast **Skill Selection & Context Budget Audit** for the current workspace and user profile:

1. Check `$HOME/.claude/settings.json` (`enabledPlugins`, `skillListingBudgetFraction`, `skillListingMaxDescChars`, `hooks`), `$HOME/.claude/CLAUDE.md` line count, local `CLAUDE.md` (<200 lines), `.claude/rules/`, `.mcp.json`, `$HOME/.claude/commands/`, and `$HOME/.claude/agents/`.
2. Detect common community anti-patterns:
   - Duplicate skill packs enabled at once (e.g., `example-skills` alongside `document-skills`)
   - Always-on `PreToolUse` / `PostToolUse` / `UserPromptSubmit` Python/Bash hook plugins (e.g., `hookify`, `ralph-loop`) slowing every turn
   - Oversized `CLAUDE.md` (>200 lines) or missing `.claude/rules/` `paths:` scoping
   - Unused high-schema MCP servers better replaced by lightweight CLI commands
   - Heavy workflows missing `disable-model-invocation: true` or progressive disclosure (`references/`)
3. Output a compact breakdown of current overhead + exact recommended actions to prune or modularize without breaking workflows.
