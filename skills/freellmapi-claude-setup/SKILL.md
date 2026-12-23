---
name: freellmapi-claude-setup
description: Complete architecture and deterministic setup guide for running Claude Code CLI and Claude Desktop (3P Gateway Mode with DevTools) through FreeLLMAPI, including efficient coding model routing, Agent Teams multi-agent execution, per-project MEMORY.md + lifecycle hooks, automatic skill installation, MCP app connectors (GitHub, Canva, Figma, Notion, Linear, Slack), live quota status bars, and autonomous Windows startup/self-healing. Use this skill whenever an AI agent or developer needs to configure, repair, audit, or replicate a full-featured Claude Code + Claude Desktop + FreeLLMAPI environment.
---

# FreeLLMAPI + Claude Code CLI & Claude Desktop (3P) Implementation Guide

Follow this blueprint verbatim when setting up or repairing a local FreeLLMAPI unified gateway (`http://127.0.0.1:31415`) for **Claude Code CLI** (`claude`) and **Claude Desktop 3P** (`%LOCALAPPDATA%\Claude-3p`, isolated from 1P `%LOCALAPPDATA%\Claude-Data`).

For deep schema details, 3P-vs-1P feature parity notes, and Windows edge cases, read [references/schemas-and-pitfalls.md](references/schemas-and-pitfalls.md).

---

## Core Design Rules (Non-Negotiable)

1. **Never use `"auto"` as `ANTHROPIC_MODEL`**.
   Map Claude Code to canonical Anthropic family IDs (`claude-opus-4-5`, `claude-sonnet-4-5`, `claude-haiku-4-5`). Using `"auto"` triggers `[claude-code:unrecognized_model]` warnings, degrades context-window assumptions, and breaks subagent/effort tiering.
2. **Never commit secrets or DPAPI blobs**.
   Read the live `unified_api_key` at runtime from `%APPDATA%\FreeLLMAPI\freeapi.db` (`settings.unified_api_key`). Preserve the Windows DPAPI-sealed `inferenceGatewayApiKey` (`__sealed__:v1:...`) inside `Claude-3p\configLibrary\<appliedId>.json` verbatim on every update.
3. **Never keep failing or 2-RPM bottleneck models at the top of agent loops**.
   Agentic tool loops send back-to-back 35k–50k-token requests within seconds. Route primary coding slots (`opus`, `sonnet`, `default`, `haiku`) strictly to verified high-RPM tool-capable models.
4. **Ignore `.git` when syncing plugin marketplaces into Desktop `cowork_plugins`**.
   Git marks `.git/objects/pack/*` read-only on Windows, causing `shutil.copytree(..., dirs_exist_ok=True)` to throw `[Errno 13] Permission denied`. Always pass `ignore=shutil.ignore_patterns(".git")`.

---

## Step 1 — Configure FreeLLMAPI Gateway (`freeapi.db`)

Gracefully close FreeLLMAPI (`CloseMainWindow`, then `Stop-Process`), back up `freeapi.db`, `-wal`, and `-shm`, then apply:

1. **Gateway Discovery & MCP Server**:
   - `settings['expose_cc_discovery_aliases'] = '1'` (exposes `/v1/models` with 100+ `claude*` discovery aliases so Claude Desktop model discovery succeeds).
   - `settings['enable_mcp'] = '1'` (exposes `http://127.0.0.1:31415/mcp` with `web_search`, `quota_outlook`, `provider_health`, `usage_summary`, `routing_info`, etc.).
2. **Non-Pinned Coding `anthropic_model_map` (Automatic Multi-Provider Failover)**:
   ```json
   {
     "default": "auto",
     "opus": "tier:mid",
     "sonnet": "auto",
     "haiku": "tier:normal"
   }
   ```
   - Why non-pinned selectors (`"auto"`, `"tier:mid"`, `"tier:normal"`): in FreeLLMAPI (`server.mjs`), setting an exact model name pins `pinned: true` and stops failover on 429/quota exhaustion. Using `"auto"` / `"tier:mid"` / `"tier:normal"` walks your curated `fallback_config` chain seamlessly (`Gemini 3.8/3.7/3.5 Flash` if healthy -> `NVIDIA Nemotron 3.5 Lightning` -> `Poolside Laguna XS 2.1` -> `Agnes 2.5 Flash` -> `Kilo` -> `OpenRouter` -> `Cohere` -> `OVH 397B` -> `Groq GPT-OSS-120B`).
   - Exclude weak/blunt models (`supports_tools = 0`, `<128k` context, `intelligence_rank > 93`, `Qwen3.5-9B`, `gpt-oss-20b`, `Mistral-Small-24B`, `aihorde`, `typhoon`, `glm-5.3-flash`) in `fallback_config` and `profile_models` so failover never lands on an unusable weak model.

Reference manifest: `templates/freellmapi-routing.json`.

---

## Step 2 — Configure Claude Code CLI, Multi-Agents & Per-Project Memory

Populate `~/.claude/settings.json` from `templates/claude-settings.template.json`:

1. **Gateway Env & Subagent Routing**:
   - `ANTHROPIC_BASE_URL = "http://127.0.0.1:31415"`
   - `ANTHROPIC_API_KEY` & `ANTHROPIC_AUTH_TOKEN` = FreeLLMAPI `unified_api_key`
   - `ANTHROPIC_MODEL = "claude-sonnet-4-5"`, `ANTHROPIC_DEFAULT_OPUS_MODEL = "claude-opus-4-5"`, `ANTHROPIC_DEFAULT_SONNET_MODEL = "claude-sonnet-4-5"`, `ANTHROPIC_DEFAULT_HAIKU_MODEL = "claude-haiku-4-5"`
   - `CLAUDE_CODE_SUBAGENT_MODEL = "claude-haiku-4-5"`
   - `CLAUDE_CODE_AUTO_COMPACT_WINDOW = "160000"`, `CLAUDE_CODE_ENABLE_GATEWAY_MODEL_DISCOVERY = "1"`, `CLAUDE_CODE_AUTO_MODE_SERVER = "0"`
2. **Multi-Agent Support (`Agent` Subagents + Agent Teams)**:
   - Set `CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS = "1"` in `env`.
   - Set `"teammateMode": "in-process"` at top level (runs parallel lead/teammate swarms inside Windows terminals and Desktop Code sessions without needing `tmux`).
   - Enable `"fileCheckpointingEnabled": true`, `"todoFeatureEnabled": true`, `"showTurnDuration": true`, `"terminalProgressBarEnabled": true`.
3. **Per-Project Full Context & Memory Architecture**:
   - Enable native `"autoMemoryEnabled": true` and `"autoDreamEnabled": true` (`~/.claude/projects/<project-slug>/memory/MEMORY.md`).
   - Wire deterministic Windows-native Node lifecycle hooks (`scripts/project-context-hook.mjs`) on **`SessionStart`** and **`PreCompact`** ONLY (avoid heavy per-prompt or per-tool bash/jq hooks such as `remember@claude-plugins-official` on Windows because multi-process bash forks add 150–800ms overhead per turn):
     - `SessionStart` ensures `MEMORY.md`, inspects git branch/dirty tree, and injects a concise `<project-memory>` summary via `hookSpecificOutput.additionalContext`.
     - `PreCompact` writes a timestamped `precompact-handoff.md` snapshot before history truncation.
   - Route the `memory` MCP server through `scripts/project-memory-mcp.mjs`, which binds `MEMORY_FILE_PATH` dynamically to `~/.claude/projects/<encoded-cwd>/memory/knowledge-graph.jsonl` so every project keeps an isolated graph.
4. **Live Quota Status Line**:
   - Set `"statusLine": { "type": "command", "command": "node \".../scripts/freellmapi-statusline.mjs\"" }` reading `/mcp` `quota_outlook`, `provider_health`, and `usage_summary` (with 8s cache).

---

## Step 3 — Configure Claude Desktop (`Claude-3p`), DevTools, Plugins & Quota Bar

1. **Always-On DevTools & Non-Destructive 1P Isolation**:
   - Write `{"allowDevTools":true}` to `%LOCALAPPDATA%\Claude-3p\developer_settings.json`.
   - Never touch `%LOCALAPPDATA%\Claude-Data` (user's 1P profile).
2. **3P Managed Policy (`configLibrary\<appliedId>.json`)**:
   - Read `appliedId` from `configLibrary\_meta.json`.
   - Preserve `inferenceGatewayApiKey` verbatim; merge `templates/claude-desktop-3p-profile.template.json`:
     - `inferenceGatewayBaseUrl: "http://127.0.0.1:31415"`, `inferenceProvider: "gateway"`, `inferenceCredentialKind: "static"`, `inferenceStreamIdleTimeoutSec: 600`
     - `modelDiscoveryEnabled: true`, `modelPrefer1mContext: true`, `defaultModelEffort: "high"`, `alwaysStartWithDefaultModel: true`
     - `isClaudeCodeForDesktopEnabled: true`, `coworkTabEnabled: true`, `codeModeWithSandboxEnabled: true`, `disableDesktopLocalSessions: false`
     - `developerModeEnabled: true`, `autoModeEnabled: true`, `toolSearchEnabled: true`, `userPluginMarketplacesEnabled: true`, `userPluginUploadsEnabled: true`, `skillCreationEnabled: true`, `isLocalDevMcpEnabled: true`, `isDesktopExtensionEnabled: true`, `scheduledTasksEnabled: true`
     - All `artifacts*` flags (`artifactsEnabled`, `artifactsConnectorsEnabled`, `artifactsDesignSystemsEnabled`, `artifactsSlidesEnabled`, `artifactsDashboardEnabled`, `artifactsDocsEnabled`, `artifactsSheetsEnabled`, `artifactsClaudeEnabled`, `artifactsClaudeWebSearchEnabled`: `true`)
     - `allowedPluginMarketplaces`: `anthropics/claude-plugins-official`, `anthropics/knowledge-work-plugins`, `anthropics/skills`
     - `coworkEgressAllowedHosts: ["*"]`
     - `inferenceModelPricingEnabled: true`
   - **Desktop Composer Quota Line (`sessionStatusLine`)**: On Windows, Claude Desktop strictly rejects any `sessionStatusLine.command` not located inside `C:\Program Files\` or `C:\Program Files (x86)\`. Only include `"sessionStatusLine": { "command": "C:\\Program Files\\ClaudeStatusLine\\claude-quota-statusline.cmd" }` after running `scripts/install-desktop-statusline-admin.ps1` with UAC approval.
3. **Sync Marketplaces, Plugins & Skills**:
   - Install clean marketplaces and non-blocking dev/LSP/doc plugins (`code-review`, `code-simplifier`, `commit-commands`, `feature-dev`, `frontend-design`, `pr-review-toolkit`, `claude-md-management`, `claude-code-setup`, `hookify`, `skill-creator`, `ralph-loop`, `plugin-dev`, `mcp-server-dev`, `agent-sdk-dev`, `typescript-lsp`, `pyright-lsp`, `document-skills`, `example-skills`, `cowork-plugin-management`). Do **not** enable `superpowers` (forces skill invocation on simple `"hi"` chats) or `security-guidance` / `remember` (run bash/python hooks on every prompt).
   - Mirror `~/.claude/plugins/{marketplaces,cache}` (excluding `.git`), rewrite `known_marketplaces.json` and `installed_plugins.json` paths into every `Claude-3p\local-agent-mode-sessions\<acct>\<org>\cowork_plugins`, and update `cowork_settings.json` `enabledPlugins`.
   - Sync `skills/auto-setup-and-skills/SKILL.md` to `~/.claude/skills/` and `Claude-3p\...\skills-plugin\...\skills\`, and install `templates/global-claude.template.md` as `~/.claude/CLAUDE.md`.

---

## Step 4 — Connect Core & External Services (GitHub, Canva, Figma, Notion, Linear)

1. **Core Stdio/Bridge Servers** (in both `~/.claude.json` and `Claude-3p\claude_desktop_config.json`):
   - `freellmapi`: HTTP in CLI, `scripts/freellmapi-mcp-bridge.mjs` stdio bridge in Desktop (`14` tools including the `quota_screen` interactive MCP App UI at `ui://freellmapi/quota-dashboard.html`).
   - `github`: `scripts/github-mcp-bridge.mjs` (`https://api.githubcopilot.com/mcp/` authenticated dynamically via `gh auth token`, `47` tools, zero plaintext PAT stored).
   - `filesystem`, `memory` (`scripts/project-memory-mcp.mjs`), `sequential-thinking`, `context7`, `playwright`.
2. **OAuth SaaS Apps (Canva, Figma, Linear, Notion, Vercel, Supabase, Cloudflare, Stripe, Sentry)**:
   Run:
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\scripts\connect-service.ps1 -Service <name> [-TriggerOAuth]
   ```
   This installs the official marketplace plugin, adds `"type": "http"` to CLI `~/.claude.json`, adds `"npx.cmd -y mcp-remote <url>"` to Desktop `claude_desktop_config.json` (allowing browser OAuth in 3P mode), and runs `ensure-claude-stack.ps1`.

---

## Step 5 — Autonomous Background Boot & Update Self-Healing

1. Run `scripts/register-automation.ps1` to create hidden Scheduled Tasks under `\ClaudeCode\` using `wscript.exe` + `scripts/run-hidden.vbs`:
   - `FreeLLMAPI-Claude-Boot` (`AtLogOn`)
   - `FreeLLMAPI-Claude-SelfHeal` (every `10` minutes)
2. `scripts/ensure-claude-stack.ps1` only restarts FreeLLMAPI if `freeapi.db` drifted, repairs `allowDevTools`, `configLibrary`, `cowork_plugins`, `mcpServers`, `hooks`, and `skills` silently if Microsoft Store updates or config resets modify them.
3. Launch Desktop through `scripts/launch-claude-desktop.ps1` (or Desktop/Start Menu shortcut `Claude Code (FreeLLMAPI).lnk`).

---

## Step 6 — Mandatory Verification Gate

Run:
```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\verify-claude.ps1
```
Confirm all checks pass (`ExitCode = 0`):
- `/v1/models` exposes `claude-opus-4-5`, `claude-sonnet-4-5`, `claude-haiku-4-5`, and discovery aliases.
- `/mcp` and stdio bridges return tools for FreeLLMAPI (`13`), GitHub (`47`), and per-project memory (`9`).
- `claude auth status` reports `ANTHROPIC_API_KEY`; `claude mcp list` shows all 7 core servers `Connected`.
- `claude -p` executes real `Read` + `Bash` tool calls with zero `[claude-code:unrecognized_model]` warnings.
- `Claude-3p\logs\main.log` shows `allowDevTools`, `ConfigHealth { state: 'provider_answered_a_test', provider: 'gateway' }`, model discovery, and `[LocalPluginsReader]` finding all installed plugins.
- `SessionStart` and `PreCompact` hooks emit valid `hookSpecificOutput` JSON.
