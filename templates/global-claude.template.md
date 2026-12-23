# Global Claude Code & Claude Desktop Operating Rules

## Project Context & Memory Architecture
- Always respect project boundaries: store durable decisions, architecture notes, and commands in the active project's Auto-Memory (`~/.claude/projects/<project-slug>/memory/MEMORY.md`) and its isolated `memory` MCP graph, never mixing unrelated repositories.
- Keep `<project>/CLAUDE.md` concise (<200 lines). Put modular guidelines in `<project>/.claude/rules/*.md`.
- After major architectural discoveries or bug fixes, update the active project's `MEMORY.md` before ending or compacting long sessions.

## Live Quota & Usage Screen
- When asked about remaining quota, FreeLLMAPI provider limits, usage progress, or gateway health inside Claude Desktop or CLI, call the `freellmapi` MCP `quota_screen` tool (`ui://freellmapi/quota-dashboard.html`) so Claude Desktop renders the visual quota progress screen inline alongside exact numbers.

## Automatic Skill & Tool Installation
- When asked to install a skill, support a new framework/workflow, or connect an external app/service (Canva, Figma, Notion, Linear, GitHub, Slack, Postgres, etc.), use the `auto-setup-and-skills` skill:
  1. Check official marketplaces (`claude-plugins-official`, `knowledge-work-plugins`, `anthropic-agent-skills`) or install with `claude plugin install <plugin>@<marketplace>`.
  2. Check `$env:USERPROFILE\.agents\skills` or discover/install with `npx -y skills find <query>` / `npx -y skills add <owner/repo> --agent claude-code -y`.
  3. Connect external apps across both CLI and Claude Desktop 3P using `c:\Users\jesow\Documents\github projects\claude config\scripts\connect-service.ps1 -Service <name>`.
  4. Sync Desktop (`Claude-3p`) cleanly with `c:\Users\jesow\Documents\github projects\claude config\scripts\ensure-claude-stack.ps1 -Quiet`.
