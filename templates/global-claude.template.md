# Global Claude Code & Claude Desktop Operating Rules

## Direct Conversation First (OG Claude Behavior)
- For simple greetings (`hi`, `hello`, `hey`), short casual questions, or tasks already clear from context, reply directly without invoking any skill or external tool.
- Activate skills only when the user's request matches that skill's specialized workflow or when the user explicitly requests one.

## Project Context & Memory Architecture
- Respect project boundaries: store durable decisions, architecture notes, and commands in the active project's Auto-Memory (`~/.claude/projects/<project-slug>/memory/MEMORY.md`) and its isolated `memory` MCP graph, keeping unrelated repositories separate.
- Keep `<project>/CLAUDE.md` concise (<200 lines) and store modular rules in `<project>/.claude/rules/*.md`.

## Live Quota Screen & On-Demand App Setup
- When explicitly asked about remaining FreeLLMAPI quota, usage, or provider health inside Claude Desktop, call the `freellmapi` `quota_screen` MCP tool (`ui://freellmapi/quota-dashboard.html`).
- When explicitly asked to install a skill/plugin or connect a new app/service (Canva, Figma, Notion, Linear, GitHub, Slack, etc.), use the `auto-setup-and-skills` workflow.
