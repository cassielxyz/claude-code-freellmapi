---
name: freellmapi-claude-setup
description: Interactive Windows 10/11 setup for Claude Code & Desktop 3P via FreeLLMAPI or custom gateways: routing, Turbo, slash modes & MCP.
---

# Unified API Gateway + Claude Code CLI & Claude Desktop (3P) Setup Guide

> **Platform Scope:** **Windows 10/11** (`PowerShell 5.1+`). Run all repository commands from the cloned repository root (`<repo-root>`).

Deep schema details, `3P`-vs-`1P` parity notes, and Windows edge cases live in [references/schemas-and-pitfalls.md](references/schemas-and-pitfalls.md).

## Quick Glossary
- **`3P` vs `1P`**: First-party (`1P`) uses `claude.ai` cloud auth under `%LOCALAPPDATA%\Claude-Data`. Third-party (`3P`) connects Claude Desktop to your local gateway (`%LOCALAPPDATA%\Claude-3p`) without touching `1P` data.
- **`DPAPI` (`__sealed__:v1:...`)**: Windows Data Protection API encryption used by `Claude-3p\configLibrary\<appliedId>.json` to seal `inferenceGatewayApiKey` for the current Windows user.
- **`mcp-remote`**: Local `npx.cmd` stdio-to-HTTP proxy that lets Desktop `3P` complete browser OAuth for remote SaaS MCP servers (`Canva`, `Figma`, `Linear`, `Notion`, etc.).
- **`cowork_plugins`**: Per-org plugin mirror directory inside `%LOCALAPPDATA%\Claude-3p\local-agent-mode-sessions\`. Desktop `</>` Code sessions load installed plugins listed here.
- **`UAC` status-line wrapper**: Windows User Account Control elevation needed once to place `claude-quota-statusline.cmd` inside `C:\Program Files\ClaudeStatusLine\`, because Desktop's `sessionStatusLine` refuses paths outside `Program Files`.
- **`MCP App UI` (`ui://...`)**: Interactive HTML widget resource (SEP-1865 MCP Apps extension) rendered inline in Claude Desktop when `quota_screen` runs.
- **`Level-1` listing budget**: Token/char budget reserved at session start for skill names and short descriptions (`skillListingBudgetFraction` / `skillListingMaxDescChars`).

---

## Step 0 — Mandatory Interactive Onboarding Interview (Before Editing Files)

Unless the user already specified all choices explicitly, **STOP and ask structured setup questions FIRST** using your host agent's **built-in interactive question & recommendation tool** (e.g., `AskUserQuestion`, `ask_question`, or numbered choices if no question tool exists), putting `(Recommended)` first with concise trade-offs:

1. **API Software / Gateway Selection** *(single select)*:
   - **`FreeLLMAPI (Recommended)`** — Local proxy (`http://127.0.0.1:31415`) with SQLite routing (`freeapi.db`), `/v1/models` discovery, and MCP `quota_screen`.
   - **`Universal Bridge / LiteLLM / OpenRouter Proxy / Ollama`** — Alternative unified bridge.
   - **`Other custom API software (specify Name + GitHub Repo URL)`** — Any other gateway repo or local binary.
2. **Permission & Execution Mode ("Turbo Mode")** *(single select)*:
   - **`Turbo Mode — bypassPermissions + allowUncheckedShellCommands (Recommended for trusted workspaces)`** — Runs edits and shell scripts (including `$HOME` / loop variables) without confirmation prompts.
   - **`Smart Auto-Approve — acceptEdits + scoped allowlist`** — Auto-approves file edits (`defaultMode: "acceptEdits"`) and safe local commands while prompting on unknown shell changes.
   - **`Manual — default prompts (Strictest)`** — Prompts on shell commands and edits (`defaultMode: "default"`).
3. **Model Routing & Failover Strategy** *(single select)*:
   - **`Curated Multi-Provider Auto-Failover (Recommended)`** — Maps `opus`/`sonnet`/`haiku` to verified coding tiers (`auto`, `tier:mid`, `tier:normal`) with Gemini Flash priority when healthy.
   - **`Fixed Primary Model / Custom Gateway Mapping`** — Maps slots directly from the user's chosen models or custom gateway README.
4. **Workspace Features, Slash Modes & Connectors Bundle** *(multi-select)*:
   - **`Claude Desktop 3P + DevTools + Agent Teams (Recommended)`** — `%LOCALAPPDATA%\Claude-3p`, `allowDevTools`, `teammateMode: "in-process"`, `desktopHome: "standard"`, `promptSuggestionEnabled`, `projectCoordinatorEnabled`, `duetEnabled`.
   - **`Integrated Slash Modes & Specialist Subagents`** — Syncs 11 slash commands (`/btw`, `/diff`, `/fork`, `/grill`, `/handoff`, `/plan`, `/quota`, `/skill-audit`, `/spawn`, `/team`, `/turbo`), 4 subagents (`architect`, `implementer`, `reviewer`, `verifier`), and `concise-engineer` output style.
   - **`Per-Project Memory & Node Hooks`** — `autoMemoryEnabled`, `autoDreamEnabled`, fast `SessionStart`/`PreCompact`/`SessionEnd` Node hooks, and isolated `knowledge-graph.jsonl`.
   - **`Live Quota UI & Status Bar`** — `quota_screen` MCP App UI + CLI `statusLine` + optional UAC `C:\Program Files\ClaudeStatusLine` Desktop bar.
   - **`Autonomous Background Boot & Self-Heal Tasks`** — Hidden `\ClaudeCode\*` Scheduled Tasks.
   - **`SaaS & Repo Connectors`** — `github-mcp-bridge.mjs` + optional `connect-service.ps1` OAuth connectors.

> **CRITICAL ADAPTATION RULE — Non-FreeLLMAPI Gateways ("Universal Bridge" / Custom Repo):**
> If the user picks anything other than **FreeLLMAPI**, ask for the **software name and GitHub repo URL (or local path)**, fetch/read its **official README**, and extract:
> 1. Whether it exposes an **Anthropic `/v1/messages`-compatible** endpoint and exact base URL (`http://127.0.0.1:<port>` or path suffix).
> 2. Auth header (`x-api-key` vs `Authorization: Bearer` vs none) and local credential source.
> 3. Supported `/v1/models` format (`CLAUDE_CODE_ENABLE_GATEWAY_MODEL_DISCOVERY` `"1"` vs `"0"`) and target model IDs for `opus`/`sonnet`/`haiku`.
> 4. Whether `/mcp` telemetry exists (omit `freellmapi` MCP & `freellmapi-statusline.mjs` if not).
> 5. **Do NOT run FreeLLMAPI DB edits (`-SkipFreeLLMAPI`)**: pass `-SkipFreeLLMAPI` to `.\scripts\configure-claude.ps1` (which writes `gatewayType: "custom"` to `~/.claude/setup-profile.json` so `ensure-claude-stack.ps1` will never overwrite your custom `ANTHROPIC_BASE_URL`, model slots, or gateway process). Register the custom bridge's own start command if using boot tasks.

---

## Step 0.5 — Pre-Flight Prerequisites & First-Run Bootstrap

Verify these prerequisites before running setup scripts:
1. **Runtime tools on `PATH`**:
   - `node` (`>=18`, resolved dynamically on `PATH` or `C:\Program Files\nodejs\node.exe`) & `npm` / `npx.cmd`
   - Real `python` with `sqlite3` (`python -c "import sqlite3"` — disable Microsoft Store python alias if it intercepts `python`)
   - `git`, `claude` (Claude Code CLI), and `gh` authenticated (`gh auth status` -> `gh auth login` if using `github` MCP)
2. **Gateway installed & seeded** (for FreeLLMAPI): Install FreeLLMAPI, launch it once so `%APPDATA%\FreeLLMAPI\freeapi.db` is created, and add at least **1** healthy free-tier coding key (e.g., Gemini AI Studio, NVIDIA NIM, OpenRouter, Cohere, Groq, Kilo).
3. **Cold-start Claude Desktop `Claude-3p` (fresh machines only)**:
   If `%LOCALAPPDATA%\Claude-3p\configLibrary\_meta.json` or `inferenceGatewayApiKey` (`__sealed__:v1:...`) does not exist yet:
   - Ensure `%LOCALAPPDATA%\Claude-3p\claude_desktop_config.json` contains `{"deploymentMode": "3p"}` and `developer_settings.json` contains `{"allowDevTools": true}`.
   - Launch Claude Desktop once and complete the initial 3P Gateway URL + API key screen so Desktop creates `configLibrary\<appliedId>.json`, seals `inferenceGatewayApiKey` via DPAPI, and creates `local-agent-mode-sessions`.
4. **Optional UAC Desktop StatusLine Prerequisite**: Only if running interactively with Admin UAC approval available, run `.\scripts\install-desktop-statusline-admin.ps1` before expecting `sessionStatusLine` in `configLibrary`; in headless/non-admin environments, skip it cleanly.

---

## Core Design Rules (Non-Negotiable)

1. **Never use `"auto"` as `ANTHROPIC_MODEL`**. Keep canonical Anthropic IDs (`claude-opus-4-5`, `claude-sonnet-4-5`, `claude-haiku-4-5`) to avoid `[claude-code:unrecognized_model]` warnings and preserve tiering.
2. **Never commit secrets or DPAPI blobs**. Read `unified_api_key` at runtime from `freeapi.db` and preserve `__sealed__:v1:...` byte-for-byte in `configLibrary\<appliedId>.json`.
3. **Quit Claude Desktop cleanly before mutating `config.json` / `configLibrary`**. Electron caches `config.json` in memory; `.\scripts\configure-claude.ps1 -RestartApps` stops Desktop before updating `Claude-3p` and relaunches cleanly.
4. **Ignore `.git` when copying marketplaces**. Git sets `.git/objects/pack/*` read-only on Windows (`ignore=shutil.ignore_patterns(".git")`).

---

## Step 1 — Run Unified Configurator & Configure Gateway (`freeapi.db`)

From `<repo-root>`, the primary turnkey installer runs all CLI, plugin, MCP, Desktop 3P, hook, and Scheduled Task steps respecting Step 0 choices:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\configure-claude.ps1 -PermissionMode bypassPermissions -RestartApps
```
*(Use `-PermissionMode acceptEdits` or `default` if chosen in Step 0; add `-SkipFreeLLMAPI` for Universal Bridge/custom gateways; `-ProjectsDir <path>` to set the `filesystem` MCP workspace root.)*

What Step 1 applies to `freeapi.db` (gracefully closing FreeLLMAPI first):
- `expose_cc_discovery_aliases = '1'` (exposes `/v1/models` with `10+` `claude*` discovery aliases) and `enable_mcp = '1'` (`13` upstream `/mcp` tools).
- Non-pinned `anthropic_model_map`: `{"default":"auto","opus":"auto","sonnet":"auto","haiku":"tier:normal"}` (so `Opus`/`Sonnet` fail over cleanly across `Frontier`, `Large`, and vision-capable `Medium` pools on 429/vision requests without ever hitting `no vision support` deadlocks).
- Whitelist routing: `configure-claude.ps1` disables all `models` rows first (`enabled = 0`), then enables only the curated `geminiPriorityChain` + `priorityChain` entries from `templates/freellmapi-routing.json` (`23` verified high-intelligence tool & vision models across Google, Groq, NVIDIA, Agnes, Kilo, OpenRouter, Cohere, OVH) so uncurated weak/blunt models cannot sneak in at priority 0.

---

## Step 2 — Claude Code CLI Settings, Multi-Agents, Memory & Modes

`templates/claude-settings.template.json` configures `~/.claude/settings.json`:
1. **Gateway Env**: `ANTHROPIC_BASE_URL=http://127.0.0.1:31415`, `ANTHROPIC_API_KEY`/`ANTHROPIC_AUTH_TOKEN`, canonical model slots (`claude-sonnet-4-5`, `claude-opus-4-5`, `claude-haiku-4-5`), `CLAUDE_CODE_SUBAGENT_MODEL=claude-haiku-4-5`, `CLAUDE_CODE_AUTO_COMPACT_WINDOW=160000`, `CLAUDE_CODE_ENABLE_GATEWAY_MODEL_DISCOVERY=1`, `CLAUDE_CODE_AUTO_MODE_SERVER=0`, `ENABLE_TOOL_SEARCH=true`.
2. **Quality, Budget & Multi-Agent**: `alwaysThinkingEnabled: true`, `respectGitignore: true`, `enableAllProjectMcpServers: true`, `showClearContextOnPlanAccept: true`, `promptSuggestionEnabled: true`, `awaySummaryEnabled: true`, `skipWebFetchPreflight: true`, `skillListingBudgetFraction: 0.015`, `skillListingMaxDescChars: 140`, `bashOutputMaxChars: 20000`, `cleanupPeriodDays: 30`, `CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=1`, `teammateMode: "in-process"`.
3. **Per-Project Memory & 3 Node Hooks**: `autoMemoryEnabled: true`, `autoDreamEnabled: true`, plus `scripts/project-context-hook.mjs` on **`SessionStart`**, **`PreCompact`**, and **`SessionEnd`** (`SessionStart`/`PreCompact` emit `hookSpecificOutput`; `SessionEnd` writes `# Last Session Snapshot` to `precompact-handoff.md` with no stdout). `scripts/project-memory-mcp.mjs` binds per-project `knowledge-graph.jsonl` (falling back to `~/.claude/mcp-memory.jsonl` for non-project dirs such as `%USERPROFILE%`, `C:\Windows`, `System32`, or `WindowsApps`).
4. **Live Status Line**: `"node \"<repo-root>/scripts/freellmapi-statusline.mjs\""` showing gateway health, model, `Ctx:<pct>%`, `git:<branch>`, quota bar, cooldowns, and 24h/monthly usage.
5. **Permissions & Custom Modes**: Applies Step 0 `permissions.defaultMode` (`bypassPermissions` + `skipDangerousModePermissionPrompt: true`, or `acceptEdits` + scoped `allow` rules / `default`), and syncs all **11** slash commands (`btw`, `diff`, `fork`, `grill`, `handoff`, `plan`, `quota`, `skill-audit`, `spawn`, `team`, `turbo`) -> `~/.claude/commands/`, **4** agents (`architect`, `implementer`, `reviewer`, `verifier`) -> `~/.claude/agents/`, and `output-styles/concise-engineer.md` -> `~/.claude/output-styles/` (optional `/output-style concise-engineer`).

---

## Step 3 — Claude Desktop (`Claude-3p`) Profile, Plugins & Skills

1. **DevTools & Turbo Account Unlock**: `developer_settings.json` gets `{"allowDevTools": true}` (isolated from `Claude-Data`). While Desktop is closed, `config.json` gets `bypassPermissionsModeEnabled`, `bypassPermissionsOptInByAccount[uuid]`, and `bypassPermissionsGateByAccount[uuid]` matching Step 0 `permissionMode`.
2. **3P Managed Profile (`configLibrary\<appliedId>.json`)**: Preserves DPAPI `inferenceGatewayApiKey`, removes deprecated `coworkTabEnabled`, and applies `templates/claude-desktop-3p-profile.template.json` (`desktopHome: "standard"`, `isClaudeCodeForDesktopEnabled: true`, `codeModeWithSandboxEnabled: true`, `codeDefaultPermissionMode`, `disableBypassPermissionsMode: false`, `allowUncheckedShellCommands`, `skipWebFetchPreflight: true`, `modelDiscoveryEnabled: true`, `modelPrefer1mContext: true`, `defaultModelEffort: "high"`, `promptSuggestionEnabled: true`, `projectCoordinatorEnabled: true`, `duetEnabled: true`, `workAcrossAppsEnabled: true`, `keepAwakeEnabled: true`, all `artifacts*` flags, `allowedPluginMarketplaces`, `coworkEgressAllowedHosts: ["*"]`, optional `sessionStatusLine` only if `C:\Program Files\ClaudeStatusLine\claude-quota-statusline.cmd` exists).
3. **Lean Plugins & Skills Sync**: Installs official marketplaces (`claude-plugins-official`, `knowledge-work-plugins`, `anthropic-agent-skills`) and enables 16 core coding/LSP/doc plugins. Keeps `hookify`, `ralph-loop`, `superpowers`, `security-guidance`, `explanatory-output-style`, `remember`, and `example-skills` uninstalled/disabled (`document-skills` already provides the 4 Office/PDF skills cleanly, whereas `example-skills` adds 12 sample skills and `hookify`/`ralph-loop` fork Python/Bash hooks on every tool/stop in Desktop `CCD`). Mirrors `~/.claude/plugins/{marketplaces,cache}` (excluding `.git`), `known_marketplaces.json`, `installed_plugins.json`, `cowork_settings.json`, `skills/*`, and `global-claude.template.md`.

---

## Step 4 — Core & External App Connectors

1. **Core MCP Servers (`templates/claude-desktop-config.template.json`)**: `freellmapi` (HTTP `/mcp`: `13` tools in CLI; `scripts/freellmapi-mcp-bridge.mjs` stdio: `14` tools with `quota_screen` in Desktop), `github` (`scripts/github-mcp-bridge.mjs`, `47` tools), `memory` (`scripts/project-memory-mcp.mjs`, `9` tools), plus local `npx`/installed `~/.claude/mcp-servers/node_modules` packages (`filesystem`, `sequential-thinking`, `context7`, `playwright`).
2. **Additional SaaS & Custom Apps**:
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\scripts\connect-service.ps1 -Service <name> [-TriggerOAuth] [-Url <url>] [-Command <cmd>] [-CommandArgs <args>] [-Plugin <id>]
   ```
   Presets include `canva`, `figma`, `linear`, `notion`, `atlassian`, `vercel`, `supabase`, `cloudflare`, `stripe`, `sentry`, `github`, and `slack` (`slack` is plugin-only). Pass `-TriggerOAuth` only when completing interactive browser login, then restart Claude Desktop.

---

## Step 5 — Autonomous Boot & Drift Self-Healing

`.\scripts\register-automation.ps1` registers hidden `\ClaudeCode\FreeLLMAPI-Claude-Boot` (`AtLogOn`) and `\ClaudeCode\FreeLLMAPI-Claude-SelfHeal` (every `10` min) via `wscript.exe` + `scripts/run-hidden.vbs`, honoring `~/.claude/setup-profile.json` and only touching `Claude-3p\config.json` when Desktop is closed. Launch Desktop via `.\scripts\launch-claude-desktop.ps1` or the Desktop shortcut.

---

## Step 6 — Mandatory Verification Gate

Ensure Claude Desktop has been launched at least once after configuration, then run:
```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\verify-claude.ps1
```
Confirm all 8 checks pass (`ExitCode = 0`):
- `/v1/models` exposes `claude-opus-4-5`, `claude-sonnet-4-5`, `claude-haiku-4-5`, and `10+` `claude*` aliases.
- `/mcp` (`13` tools) and Desktop stdio bridges work (`freellmapi`: `14` tools with `quota_screen`, `github`: `47`, `memory`: `9`).
- `claude auth status` reports `ANTHROPIC_API_KEY`; `claude mcp list` shows all 7 core servers `Connected`; `claude -p` executes `Read` + `Bash` cleanly with zero `unrecognized_model` warnings.
- `developer_settings.json` confirms `allowDevTools: true`; `configLibrary` confirms `desktopHome: "standard"`, `skipWebFetchPreflight: true`, and `coworkTabEnabled` absent; `main.log` shows `ConfigHealth recomputed`, `Model discovery:`, `inference apiHost=`, and `[LocalPluginsReader]` with `hookify`/`ralph-loop`/`example-skills` absent from `cowork_plugins/installed_plugins.json`.
- `~/.claude/commands/{btw,diff,fork,grill,handoff,plan,quota,skill-audit,spawn,team,turbo}.md`, `~/.claude/agents/{architect,implementer,reviewer,verifier}.md`, and `~/.claude/output-styles/concise-engineer.md` exist.
- `SessionStart`, `PreCompact`, and `SessionEnd` hooks pass verification.
