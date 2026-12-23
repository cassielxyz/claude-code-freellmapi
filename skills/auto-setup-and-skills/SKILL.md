---
name: auto-setup-and-skills
description: ONLY when explicitly asked to install/audit skills, plugins, or MCP apps (Canva, Figma, Notion, Linear, GitHub) on Windows.
---

# Auto-Setup, Skill Selection & App Connectors (Windows 10/11)

> **OS Scope:** Windows 10/11 PowerShell 5.1 (`powershell -ExecutionPolicy Bypass`). Run commands from the cloned `<repo-root>` directory.

Use this skill ONLY when the user explicitly asks to install/audit a skill or plugin, structure `.claude/rules/`, or connect an external app/service.

## 1. Community Skill Selection & Context-Budget Rules
Pick the lightest deterministic mechanism before installing or creating any customization:

| Need | Right Mechanism | Why |
| --- | --- | --- |
| Must run 100% of the time (handoff, safety check) | **Hook** (`SessionStart`, `PreCompact`, `SessionEnd`) | Deterministic; zero system-prompt bloat |
| Coding standards for specific files/folders | **`.claude/rules/*.md`** with `paths:` globs | Loads *only* when touching matching files |
| Explicit user-triggered workflow (`/grill`, `/handoff`) | **`commands/*.md`** or `disable-model-invocation: true` | Never hijacks casual chat or Level-1 intent slots (skill-metadata budget) |
| Multi-step cross-repo procedural guide | **`SKILL.md` (<500 lines) + `references/` + `scripts/`** | Progressive disclosure keeps Level-1 description <=140 chars |
| Simple CLI API (`gh`, `git`, `rg`, `npm`) | **Direct CLI** over heavy MCP schemas | Avoids thousands of per-turn schema tokens |

**Avoid known bloat traps:**
- Do **not** install/enable `example-skills@anthropic-agent-skills` alongside `document-skills@anthropic-agent-skills` + `claude-plugins-official` (`document-skills` already provides the 4 core Office/PDF skills `xlsx`/`docx`/`pptx`/`pdf`, whereas `example-skills` adds 12 sample skills that inflate Level-1 listings and overlap on `frontend-design` / `skill-creator`).
- Avoid always-on per-prompt/per-tool Python/Bash hook plugins (`hookify`, `ralph-loop`) unless actively needed; Claude Desktop Code sessions load all plugins in `cowork_plugins/installed_plugins.json`, so unused hook plugins should be uninstalled (`claude plugin uninstall`).
- Keep `skillListingBudgetFraction: 0.015` and `skillListingMaxDescChars: 140` configured in `~/.claude/settings.json`.

## 2. Installing Skills & Auditing Installed Packs
1. **Check local libraries & official marketplaces first** (from `<repo-root>`):
   - Marketplaces: `claude-plugins-official`, `knowledge-work-plugins`, `anthropic-agent-skills`.
   - Curated local skill pool (if present on disk, check `Test-Path "$env:USERPROFILE\.agents\skills"`): `$env:USERPROFILE\.agents\skills`.
   - Install or uninstall a plugin cleanly:
     ```powershell
     claude plugin install <plugin>@claude-plugins-official
     ```
2. **Search and install vetted community skills via `skills.sh`**:
   ```powershell
   npx -y skills find "<topic>"
   npx -y skills add <owner/repo> --agent claude-code -y
   ```
3. **Sync to Claude Desktop (`Claude-3p`) and apply**:
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\scripts\ensure-claude-stack.ps1 -Quiet
   ```
   Open a new Code session for newly synced skills, or restart Claude Desktop completely (`Quit` from tray / `-RestartApps`) to reload new `cowork_plugins` plugins cleanly.

## 3. Connecting Apps (Canva, Figma, Notion, Linear, GitHub, Custom MCP)
Run from `<repo-root>`:
```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\connect-service.ps1 -Service <name> [-TriggerOAuth]
```
- **Supported `-Service` presets (`12`)**:
  - **10 Remote OAuth apps** (installs official plugin + HTTP for CLI + `npx.cmd -y mcp-remote <url>` browser OAuth proxy for Desktop 3P): `canva`, `figma`, `linear`, `notion`, `atlassian`, `vercel`, `supabase`, `cloudflare`, `stripe`, `sentry`.
  - **Tokenless GitHub (`github`)**: wires `scripts/github-mcp-bridge.mjs` using `gh auth token` (requires `gh auth login`).
  - **Plugin-only (`slack`)**: installs `slack@claude-plugins-official` without writing `mcpServers`.
- **Custom Stdio / HTTP Servers** (e.g., Postgres or custom URL):
  ```powershell
  powershell -ExecutionPolicy Bypass -File .\scripts\connect-service.ps1 -Service postgres -Command npx.cmd -CommandArgs "-y,@modelcontextprotocol/server-postgres,<connection-string>"
  ```
  *(Pass `-Url <https://...>` for custom remote MCP servers.)*
- Pass `-TriggerOAuth` only when the user is present at an interactive browser to complete sign-in, and restart Claude Desktop after adding new `mcpServers` in `claude_desktop_config.json`. Never store plaintext secrets in git-tracked templates.
