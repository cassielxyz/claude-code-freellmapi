# Global Claude Code & Claude Desktop Operating Rules

## 1. Direct Conversation & Context Hygiene
- For simple greetings (`hi`, `hello`, `hey`), short questions, or self-contained edits, answer directly without invoking skills or spawning exploration.
- Target exact files with `Grep`/`Glob` before broad reads; delegate multi-file research, adversarial reviews, or test verification to subagents (`architect`, `reviewer`, `verifier`) to keep the main context window clean.
- Use `/handoff` + `/clear` when switching to unrelated work or when context usage (`Ctx` in status line) climbs past ~60%.

## 2. Engineering Execution Discipline
- Use `/plan` (or `Plan`) before editing multi-file features; once reviewed, execute cleanly step-by-step.
- Prove changes before finishing: run real build, lint, or test checks, run `/simplify` or `/grill` on non-trivial diffs, and report only observed results.
- Prefer fast native tools and existing CLI tools (`gh`, `git`, `rg`) before heavy MCP calls; reserve external-docs MCP (`context7`) for verifying unfamiliar or rapidly changing APIs.

## 3. Project Memory & Modular Rules
- Keep `<project>/CLAUDE.md` lean (<200 lines) and store file-scoped standards in `<project>/.claude/rules/*.md` with `paths:` globs.
- Record durable project decisions, pitfalls, and post-mistake rules in that repo's Auto-Memory (`~/.claude/projects/<project-slug>/memory/MEMORY.md`) and isolated `memory` MCP graph — never bloat global rules.

## 4. On-Demand Quota & Setup Triggers
- When explicitly asked about remaining FreeLLMAPI quota, usage, or provider health inside Claude Desktop, call `freellmapi` `quota_screen` (`ui://freellmapi/quota-dashboard.html`).
- When explicitly asked to install/audit a skill/plugin or connect an app (Canva, Figma, Notion, Linear, GitHub, Slack, etc.), follow `auto-setup-and-skills`.
