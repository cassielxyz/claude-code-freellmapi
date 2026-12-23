<div align="left">
  <img src="assets/hero-banner.svg" alt="Claude Code and FreeLLMAPI 3P Unified Runtime Banner" width="100%" />
</div>

<p align="left">
  <a href="https://github.com/cassielxyz/claude-code-freellmapi/releases"><img src="https://img.shields.io/badge/Release-v1.0.6-F43F5E?style=flat-square" alt="Release v1.0.6" /></a>
  <a href="#model-routing"><img src="https://img.shields.io/badge/Gateway-FreeLLMAPI_31415-F59E0B?style=flat-square" alt="FreeLLMAPI Gateway" /></a>
  <a href="#multi-agent-and-og-desktop-parity"><img src="https://img.shields.io/badge/Multi--Agent-Agent_Teams_%2B_Subagents-10B981?style=flat-square" alt="Multi-Agent Teams" /></a>
  <a href="#architecture"><img src="https://img.shields.io/badge/Desktop-Claude_3P_%2B_DevTools-06B6D4?style=flat-square" alt="Claude Desktop 3P" /></a>
  <a href="skills/freellmapi-claude-setup/SKILL.md"><img src="https://img.shields.io/badge/Agent_Skill-SKILL.md-3B82F6?style=flat-square" alt="Agent Skill" /></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-A855F7?style=flat-square" alt="MIT License" /></a>
</p>

<br />

<table>
  <tr>
    <td width="58%" valign="top">
      <h2>Zero-Cost Claude Desktop &amp; Claude Code Setup Skill for FreeLLMAPI</h2>
      <p>
        This project is both a complete automated setup toolkit and an interactive
        <strong>AI Agent Skill</strong> (<code>SKILL.md</code>) for running the full
        <strong>Claude Desktop</strong> and <strong>Claude Code</strong> workspace at
        <strong>zero subscription cost</strong> using <strong>FreeLLMAPI</strong> or
        any compatible gateway (such as <strong>Universal Bridge</strong>) with free-tier
        provider keys (Gemini, NVIDIA NIM, Cohere, OpenRouter, Kilo, Agnes, OVH, Groq).
      </p>
      <p>
        When invoked, the skill interviews you using your agent's built-in recommendation
        prompts (which API software/repo to connect, Turbo Mode vs. Smart Auto-Approve vs.
        Manual, routing tiering, and connectors), reads the chosen gateway's README to adapt
        configuration automatically, and wires DevTools, <code>/btw</code>, <code>/spawn</code>,
        <code>/fork</code>, <code>/handoff</code>, <code>/diff</code>, <code>/turbo</code>,
        <code>/team</code>, <code>/plan</code>, <code>/quota</code>, specialist subagents,
        multi-agent teams, per-project memory, 20 official plugins, MCP app connectors, live
        quota &amp; context-window dashboards, and autonomous Windows background startup.
      </p>
      <p>
        <a href="#quickstart">Quickstart</a> &nbsp;&middot;&nbsp;
        <a href="#architecture">Architecture</a> &nbsp;&middot;&nbsp;
        <a href="#model-routing">Model Routing</a> &nbsp;&middot;&nbsp;
        <a href="#multi-agent-and-og-desktop-parity">Multi-Agent &amp; Desktop Parity</a> &nbsp;&middot;&nbsp;
        <a href="skills/freellmapi-claude-setup/SKILL.md">Agent Skill Spec</a>
      </p>
    </td>
    <td width="42%" valign="middle">
      <img src="assets/prism-gateway.jpg" alt="Smoked-glass optical prism splitting unified gateway beam into parallel spectrum lanes" width="100%" />
    </td>
  </tr>
</table>

---

<a id="architecture"></a>

## Architecture

<img src="assets/architecture.svg" alt="System topology diagram linking Claude Desktop 3P, Claude Code CLI, FreeLLMAPI Router, Per-Project Memory, Connectors, and Self-Healing Tasks" width="100%" />

<br />

| Layer | Implementation | Purpose |
| :--- | :--- | :--- |
| **Gateway & Discovery** | `freeapi.db` (`expose_cc_discovery_aliases=1`, `enable_mcp=1`) | Exposes `claude*` model aliases and 13 MCP gateway/quota tools on `127.0.0.1:31415` |
| **Desktop 3P Isolation** | `%LOCALAPPDATA%\Claude-3p` (`developer_settings.json`, `configLibrary`) | Enables DevTools, Code tab, Cowork, Artifacts, and 1M preference while preserving DPAPI keys and 1P `Claude-Data` |
| **Multi-Agent Teams** | `CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=1`, `teammateMode="in-process"` | Runs parallel subagents (`haiku-4-5`) and collaborative lead/teammate swarms inside CLI and Desktop |
| **Per-Project Memory** | `autoMemoryEnabled`, `autoDreamEnabled`, Node `SessionStart` / `PreCompact` hooks, `project-memory-mcp.mjs` | Scopes `MEMORY.md`, pre-compact handoffs, and knowledge graphs cleanly per project directory |
| **Skills & Connectors** | 3 Marketplaces, 22+ official plugins, `github-mcp-bridge.mjs`, `connect-service.ps1` | Preinstalls core tools and connects Canva, Figma, Notion, Linear, Slack, and GitHub |
| **Autonomous Lifecycle** | `ensure-claude-stack.ps1`, `run-hidden.vbs`, `\ClaudeCode\*` Scheduled Tasks | Starts FreeLLMAPI silently at logon and heals drifted configs every 10 minutes and after app updates |

---

<a id="model-routing"></a>

## Coding Model Routing

<img src="assets/routing-spectrum.svg" alt="Four-tier coding model routing and fallback matrix" width="100%" />

<br />

Mapping `ANTHROPIC_MODEL` in Claude to `"auto"` breaks slot tiering, while pinning `anthropic_model_map` to a single upstream stops cross-model failover if that provider hits its quota. Instead, `templates/freellmapi-routing.json` keeps Claude CLI on canonical family IDs while setting FreeLLMAPI's `anthropic_model_map` to non-pinned selectors (`default/opus/sonnet: "auto"`, `haiku: "tier:normal"`) backed by a strict verified coding & vision chain (`23` models across Gemini, Groq `qwen3.8-27b`, NVIDIA, Agnes, Kilo, OpenRouter, Cohere `command-a-plus`, and OVH) so screenshot/Playwright sessions never deadlock on non-vision `Large` models:

| Tier / Selector | Active Upstream Chain | Quota / Context | Purpose |
| :--- | :--- | :--- | :--- |
| **Gemini Priority (`#1 – #6`)** | `gemini-3.8-flash` &rarr; `3.7` &rarr; `3.6` &rarr; `3.5` &rarr; `3-flash-preview` &rarr; `3.5-flash-lite` | `10–15 RPM` / `1M` | Vision + tools; auto-activates whenever a free-tier Google AI Studio key is healthy |
| **Opus / Sonnet (`auto`)** | `groq/qwen3.8-27b` (vision) &rarr; `nemotron-3.5-lightning` &rarr; `laguna-xs-2.1` &rarr; `agnes-2.5-flash` (vision) &rarr; `cohere/command-a-plus` (vision) &rarr; `kilo/openrouter/free` (vision) &rarr; `nemotron-ultra-550b` | `20–40 RPM` / `131k–1M` | High-throughput coding + vision failover without getting trapped in non-vision tiers |
| **Opus Large Pool** | `laguna-xs-2.1` &rarr; `agnes-2.5-flash` &rarr; `nemotron-3-ultra-550b` &rarr; `Qwen3.5-397B` | `262k–1M` | Heavyweight text reasoning & architecture spillover |
| **Haiku (`tier:normal`)** | `north-mini-code-1-0` &rarr; `nemotron-3.5-lightning` &rarr; `command-a-plus` &rarr; `groq/gpt-oss-120b` | `20–30 RPM` / `1000 RPD` | Fast subagents, summaries, and high-RPD failover |

> Blunt and weak fallback models (`supports_tools = 0`, `<128k` context, `intelligence_rank > 93`, `Qwen3.5-9B`, `gpt-oss-20b`, `Mistral-Small-24B`, `aihorde`, `typhoon`, `z-ai/glm-5.3-flash`) are disabled in `fallback_config` and `profile_models` so quota exhaustion always fails over to another strong coding model.

---

<a id="multi-agent-and-og-desktop-parity"></a>

## Multi-Agent & Claude Desktop (3P) Parity

Claude Desktop 3P (`Claude-3p`) enables full local agent parity while separating third-party gateway state from Anthropic's first-party cloud (`Claude-Data`):

- **Subagents & Agent Teams**: Native `Agent` background workers (`CLAUDE_CODE_SUBAGENT_MODEL=claude-haiku-4-5`), 4 synced specialist subagents (`architect`, `implementer`, `reviewer`, `verifier` in `agents/`), plus `CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=1` (`teammateMode: "in-process"`) run multi-agent teams across both CLI and Desktop `</>` sessions without tmux.
- **Turbo Mode & Community Slash Workflows**: Enables `bypassPermissions`, `skipDangerousModePermissionPrompt`, `allowUncheckedShellCommands`, `alwaysThinkingEnabled`, `respectGitignore`, `skipWebFetchPreflight`, `ENABLE_TOOL_SEARCH=true`, `skillListingBudgetFraction=0.015`, and `Claude-3p` account bypass gates (`config.json`), alongside synced slash commands (`/btw`, `/spawn`, `/fork`, `/handoff`, `/diff`, `/grill`, `/skill-audit`, `/turbo`, `/team`, `/plan`, `/quota`) and `Concise Engineer` output style (`output-styles/`).
- **Lean, Deduplicated Plugin Footprint**: Keeps all 3 official marketplaces cached while uninstalling high-bloat/per-tool hook packs (`example-skills` — 12 sample skills overlapping `frontend-design`/`skill-creator` — plus `hookify` and `ralph-loop`) so both CLI and Desktop (`CCD`) run strictly the 16 lean core plugins without Python/Bash hook forks on every turn.
- **Desktop Workspace Features**: `</>` Code sessions, Git worktrees, side sessions, `desktopHome`, Artifacts (`artifacts*` flags), `modelPrefer1mContext`, `defaultModelEffort: "high"`, prompt suggestions, project coordinator, and `Scheduled` tasks are all enabled.
- **1P-Only Scope Note**: Features tied strictly to `claude.ai` cloud accounts in Anthropic's schema (`isDesktopExtensionDirectoryEnabled`, `disableConnectorSignInInApp`, cloud `claude.ai/code` VMs, and screen themes) do not run in 3P gateway mode; remote SaaS connectors use local `mcp-remote` OAuth bridges instead.

---

## Per-Project Memory & Automatic Skill Installation

1. **Zero Cross-Project Context Bleed**:
   - **Auto-Memory & Auto-Dream** store structured notes per repository in `~/.claude/projects/<project-slug>/memory/MEMORY.md`.
   - **Lifecycle Hooks** (`scripts/project-context-hook.mjs`) execute natively on Node.js (`SessionStart`, `PreCompact`, and `SessionEnd`, avoiding slow per-prompt bash forks on Windows) to inject active repo state and snapshot branch context before compaction and on session close.
   - **Isolated Knowledge Graph** (`scripts/project-memory-mcp.mjs`) binds `@modelcontextprotocol/server-memory` dynamically to each project's `knowledge-graph.jsonl`.
2. **Prompt-Driven Skill & App Installation**:
   - Lean bundled skill & plugin packs (`document-skills`, `cowork-plugin-management`, `code-review`, `code-simplifier`, `commit-commands`, `feature-dev`, `frontend-design`, `pr-review-toolkit`, `typescript-lsp`, `pyright-lsp`) plus `skills/auto-setup-and-skills/SKILL.md` and `templates/global-claude.template.md` allow Claude to install skills (`claude plugin install`, `npx -y skills add ...`, `~/.agents/skills`) and external services cleanly on request.

---

<a id="quickstart"></a>

## Quickstart

Clone or open the repository and apply the full configuration (automatic timestamped backups are created before any file write):

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\configure-claude.ps1 -RestartApps
```

**Optional — Connect OAuth SaaS Apps (Canva, Figma, Notion, Linear, Slack, etc.)**:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\connect-service.ps1 -Service canva -TriggerOAuth
```

*(GitHub MCP via `scripts/github-mcp-bridge.mjs` connects automatically using your active `gh auth token` session with no stored PAT.)*

**Optional — View Live Quota Progress Screen Inside Claude Desktop**:

Ask Claude in Desktop (`</>` Code or Chat): `"show my FreeLLMAPI quota"` — `freellmapi` invokes the interactive **`quota_screen` MCP App (`ui://freellmapi/quota-dashboard.html`)** with live provider progress bars, cooldowns, and monthly `/v1/usage` traffic.

**Optional — Enable Native Desktop Composer Quota Line (`sessionStatusLine`)**:

Windows requires Desktop's `sessionStatusLine` executable to reside under `C:\Program Files\`. Run the elevated helper once and approve the UAC prompt, then relaunch Claude Desktop:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\install-desktop-statusline-admin.ps1
```

**Verify Everything End-to-End**:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\verify-claude.ps1
```

---

## Install the Reusable Agent Skill

Any AI coding agent can read or install the complete reproducible specification directly from this repository:

- Specification: [`skills/freellmapi-claude-setup/SKILL.md`](skills/freellmapi-claude-setup/SKILL.md)
- Reference & Pitfalls: [`skills/freellmapi-claude-setup/references/schemas-and-pitfalls.md`](skills/freellmapi-claude-setup/references/schemas-and-pitfalls.md)

```powershell
npx -y skills add cassielxyz/claude-code-freellmapi --skill freellmapi-claude-setup -y
```

---

<details>
<summary>Repository Layout</summary>

| Path | Role |
| :--- | :--- |
| `assets/` | Custom SVG hero, topology diagram, routing spectrum, and prism showcase |
| `agents/` | Persistent specialist subagents (`architect`, `implementer`, `reviewer`, `verifier`) |
| `commands/` | Integrated `/btw`, `/spawn`, `/fork`, `/handoff`, `/diff`, `/turbo`, `/team`, `/plan`, and `/quota` slash modes |
| `output-styles/` | Selectable custom output styles (`/output-style concise-engineer`) |
| `skills/freellmapi-claude-setup/` | Interactive agent-ready skill (gateway interview + README adaptation) and 3P schema reference |
| `skills/auto-setup-and-skills/` | Prompt-driven skill, plugin, and connector auto-installer |
| `templates/` | Secret-free JSON/Markdown templates and routing manifest (`freellmapi-routing.json`) |
| `scripts/configure-claude.ps1` | Full idempotent setup for FreeLLMAPI, CLI, Desktop 3P, plugins, and tasks |
| `scripts/ensure-claude-stack.ps1` | Silent boot and 10-minute drift repair (non-destructive) |
| `scripts/verify-claude.ps1` | 8-stage end-to-end verification suite |
| `scripts/freellmapi-mcp-bridge.mjs` | Stdio-to-HTTP MCP bridge + `quota_screen` interactive UI (`14` tools) |
| `scripts/github-mcp-bridge.mjs` | Tokenless stdio-to-HTTP bridge for GitHub Copilot MCP (`gh auth token`) |
| `scripts/project-memory-mcp.mjs` | Per-project isolated knowledge graph launcher |
| `scripts/project-context-hook.mjs` | Fast Node 24 `SessionStart` and `PreCompact` context hooks |
| `scripts/freellmapi-statusline.mjs` | Live gateway quota, provider pool, 24h usage, and cost line |
| `scripts/connect-service.ps1` | One-command connector setup for Canva, Figma, Notion, Linear, Slack, etc. |
| `scripts/launch-claude-desktop.ps1` | Ensures FreeLLMAPI and DevTools are active before opening Claude Desktop |
| `scripts/install-desktop-statusline-admin.ps1` | Installs `C:\Program Files\ClaudeStatusLine\claude-quota-statusline.cmd` |
| `scripts/register-automation.ps1` | Registers `\ClaudeCode\` boot/heal tasks and Desktop/Start Menu shortcuts |

</details>

---

<a id="freellmapi-software-setup"></a>

## FreeLLMAPI Software Setup (Official Upstream)

This repository configures Claude Code CLI and Claude Desktop (`Claude-3p`) to talk to **FreeLLMAPI**, built by **Tashfeen Ahmed**. Before running `configure-claude.ps1`, install FreeLLMAPI from its official channels:

- **Official Website**: [https://freellmapi.co/](https://freellmapi.co/)
- **Official GitHub Repository**: [https://github.com/tashfeenahmed/freellmapi](https://github.com/tashfeenahmed/freellmapi)
- **Official Releases**: [https://github.com/tashfeenahmed/freellmapi/releases](https://github.com/tashfeenahmed/freellmapi/releases)

<img src="assets/freellmapi-footer.svg" alt="FreeLLMAPI Official Setup Workflow Diagram" width="100%" />

<br />

1. **Install FreeLLMAPI**:
   - **Windows (Recommended)**: Install **FreeLLMAPI** from the Microsoft Store or download the Windows `.exe` installer from the [Official GitHub Releases](https://github.com/tashfeenahmed/freellmapi/releases).
   - **macOS**: Download the matching `.dmg` (`arm64` for Apple Silicon or `x64` for Intel) from [GitHub Releases](https://github.com/tashfeenahmed/freellmapi/releases).
   - **Docker / Headless (macOS, Linux, Windows WSL)**:
     ```bash
     curl -fsSL https://freellmapi.co/install.sh | bash
     ```
2. **Launch & Add Free Provider Keys**:
   - Open FreeLLMAPI (runs quietly in the system tray on port `31415` in the Desktop app, or `3001` in containerized setups).
   - Open the FreeLLMAPI Dashboard, go to **Keys / Credentials**, and enter free-tier keys for coding-capable providers such as **NVIDIA NIM**, **Cohere**, **OpenRouter**, **Kilo**, and **OVH**. Keys stay encrypted locally inside `%APPDATA%\FreeLLMAPI\freeapi.db`.
3. **Connect Claude Code & Claude Desktop**:
   - Run `.\scripts\configure-claude.ps1 -RestartApps` from this repository. It automatically reads your local FreeLLMAPI key, tunes coding slot routing, installs marketplaces and MCP connectors, enables DevTools, and registers autonomous startup/self-heal tasks.

---

<a id="disclaimer-and-dmca"></a>

## Disclaimer & DMCA Notice

### Disclaimer
- **Independent Configuration Project**: This repository is an independent, open-source configuration, routing, automation, and skills toolkit. It is **not** affiliated with, endorsed by, or sponsored by Anthropic, Claude, FreeLLMAPI, NVIDIA, Cohere, GitHub, Canva, Figma, Notion, Linear, or any upstream model or SaaS provider.
- **No Warranties or Guarantees**: All scripts, routing manifests, hooks, and skills are provided `"AS IS"` under the [MIT License](LICENSE). Upstream provider quotas, free-tier rate limits, model availability, and third-party application updates are controlled solely by their respective owners and may change at any time.
- **User Responsibility & Compliance**: Users are responsible for supplying their own valid accounts/API keys and complying with each provider's Terms of Service, acceptable use policies, and local laws. This project contains **zero** API keys, proprietary binaries, or credential bypass mechanisms.

### DMCA & Intellectual Property Notice
- This repository distributes only original MIT-licensed configuration templates, PowerShell/Node.js automation scripts, custom vector/generated artwork, and documentation (`SKILL.md`). No proprietary Anthropic or third-party application binaries, installers, or copyrighted assets are hosted or redistributed here.
- If you believe any content, documentation snippet, or reference in this repository infringes your copyright or trademark rights, please open a detailed notice via [GitHub Issues](https://github.com/cassielxyz/claude-code-freellmapi/issues) identifying the specific file URL, your ownership claim, and contact details so it can be reviewed and removed or attributed promptly.

