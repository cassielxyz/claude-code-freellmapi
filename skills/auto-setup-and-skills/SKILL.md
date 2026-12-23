---
name: auto-setup-and-skills
description: Install, discover, or connect new Claude Code skills, marketplace plugins, or external app MCP servers (Canva, Figma, Notion, Linear, GitHub, Slack, Postgres) across CLI and Claude Desktop 3P. Use ONLY when the user explicitly asks to install a skill, add a plugin, or connect an external app/service. Do NOT invoke for greetings, normal coding tasks, or general chat.
---

# Auto-Setup, Skills & App Connectors

Use this skill whenever the user asks to:
- Connect an app or service (e.g., Canva, Figma, Notion, Linear, Slack, GitHub, Supabase, Vercel, Stripe, Postgres, custom URLs)
- Install, find, or add a skill, plugin, or MCP server by prompt
- Set up a project's Claude Code memory/rules cleanly

## 1. Installing Skills Automatically
1. **Check local preinstalled & marketplace catalogs first**:
   - Official marketplaces already configured: `claude-plugins-official`, `knowledge-work-plugins`, `anthropic-agent-skills`.
   - Local curated skills library: `$env:USERPROFILE\.agents\skills`.
   - Search marketplace plugins or install directly:
     ```powershell
     claude plugin install <plugin>@claude-plugins-official
     ```
2. **Search and install community skills via `skills.sh` CLI**:
   ```powershell
   npx -y skills find "<topic>"
   npx -y skills add <owner/repo> --agent claude-code -y
   ```
3. **Sync to Claude Desktop (`Claude-3p`) immediately**:
   Always run after adding plugins, skills, or MCP servers:
   ```powershell
   powershell -ExecutionPolicy Bypass -File "c:\Users\jesow\Documents\github projects\claude config\scripts\ensure-claude-stack.ps1" -Quiet
   ```

## 2. Connecting Apps (Canva, Figma, Notion, Linear, GitHub, Custom MCP)
Use the helper script for one-step CLI + Claude Desktop 3P wiring:
```powershell
powershell -ExecutionPolicy Bypass -File "c:\Users\jesow\Documents\github projects\claude config\scripts\connect-service.ps1" -Service <name>
```
Supported presets: `github`, `canva`, `figma`, `linear`, `notion`, `slack`, `atlassian`, `supabase`, `vercel`, `cloudflare`, `stripe`, `sentry`, `postgres`, or custom `-Url` / `-Command`.
- For OAuth-backed remote apps (`canva`, `figma`, `linear`, `notion`), `connect-service.ps1` installs the official plugin AND configures `mcp-remote` for Claude Desktop 3P so browser OAuth completes cleanly without `claude.ai` 1P cloud dependency.
- Tell the user when a browser OAuth popup needs their one-time account sign-in approval, and never store plaintext secrets in git-tracked templates.

## 3. Per-Project Full Context & Memory Discipline
- Keep each project's `CLAUDE.md` lean (<200 lines) with build/test commands, architecture map, and repo-specific constraints; put modular topic rules in `.claude/rules/*.md`.
- Persist durable learnings, pitfall fixes, and architectural decisions to that project's Auto-Memory (`~/.claude/projects/<project-slug>/memory/MEMORY.md`) and its isolated `memory` MCP graph (`knowledge-graph.jsonl`) rather than a shared global file.
