---
name: auto-setup-and-skills
description: Install, evaluate, or connect Claude Code skills, plugins, and external MCP apps (Canva, Figma, Notion, Linear, GitHub, Slack, Postgres) across CLI and Claude Desktop 3P while enforcing context-budget best practices. Use ONLY when explicitly asked to install/audit a skill, add a plugin, or connect an external app/service.
---

# Auto-Setup, Skill Selection & App Connectors

Use this skill whenever the user explicitly asks to install/audit a skill or plugin, design modular rules/commands, or connect an external app/service.

## 1. Community Skill Selection & Context-Budget Rules
Before installing or creating any customization, pick the lightest deterministic mechanism:

| Need | Right Mechanism | Why |
| --- | --- | --- |
| Must run 100% of the time (formatting, safety check, session handoff) | **Hook** (`SessionStart`, `PreCompact`, `SessionEnd`, narrow `PostToolUse`) | Deterministic; zero prompt tokens wasted |
| Coding rules for specific files/folders | **`.claude/rules/*.md`** with `paths:` globs | Loads *only* when touching matching files |
| Explicit user-triggered workflow (`/btw`, `/grill`, `/handoff`, `/release`) | **`commands/*.md`** or `disable-model-invocation: true` | Never hijacks casual chat or steals Level-1 intent slots |
| Multi-step domain guide (used across repos) | **`SKILL.md` (<500 lines) + `references/` + `scripts/`** | Progressive disclosure keeps Level-1 description <=140 chars |
| Simple CLI API (GitHub, git, docker, jq) | **Direct CLI** (`gh`, `npm`, etc.) over heavy MCP servers | Saves thousands of schema tokens per turn |

**Avoid known bloat traps:**
- Never enable both `document-skills@anthropic-agent-skills` and `example-skills@anthropic-agent-skills` (they bundle identical skill sets and double startup listings).
- Avoid enabling always-on `UserPromptSubmit`/`PreToolUse` Python/Bash hook plugins (e.g., `hookify`, `ralph-loop`) unless actively needed in a project.
- Keep `skillListingBudgetFraction` (`0.015`) and `skillListingMaxDescChars` (`140`) set in `~/.claude/settings.json`.

## 2. Installing Skills & Auditing Installed Packs
1. **Check local libraries & official marketplaces first**:
   - Marketplaces: `claude-plugins-official`, `knowledge-work-plugins`, `anthropic-agent-skills`.
   - Curated local pool: `$env:USERPROFILE\.agents\skills`.
   - Install cleanly:
     ```powershell
     claude plugin install <plugin>@claude-plugins-official
     ```
2. **Search and install vetted community skills via `skills.sh`**:
   ```powershell
   npx -y skills find "<topic>"
   npx -y skills add <owner/repo> --agent claude-code -y
   ```
3. **Sync to Claude Desktop (`Claude-3p`) immediately**:
   ```powershell
   powershell -ExecutionPolicy Bypass -File "c:\Users\jesow\Documents\github projects\claude config\scripts\ensure-claude-stack.ps1" -Quiet
   ```

## 3. Connecting Apps (Canva, Figma, Notion, Linear, GitHub, Custom MCP)
Use the helper script for one-step CLI + Claude Desktop 3P wiring:
```powershell
powershell -ExecutionPolicy Bypass -File "c:\Users\jesow\Documents\github projects\claude config\scripts\connect-service.ps1" -Service <name>
```
Supported presets: `github`, `canva`, `figma`, `linear`, `notion`, `slack`, `atlassian`, `supabase`, `vercel`, `cloudflare`, `stripe`, `sentry`, `postgres`, or custom `-Url` / `-Command`.
- For OAuth-backed remote apps (`canva`, `figma`, `linear`, `notion`), `connect-service.ps1` configures `mcp-remote` for Claude Desktop 3P so browser OAuth completes cleanly without `claude.ai` 1P cloud dependency.
- Never store plaintext secrets in git-tracked templates.
