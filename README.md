<div align="left">
  <img src="assets/hero-banner.svg" alt="Claude Code and FreeLLMAPI 3P Unified Runtime Banner" width="100%" />
</div>

<br />

<table>
  <tr>
    <td width="58%" valign="top">
      <h2>Unified Gateway Runtime for Claude Code CLI &amp; Desktop (3P)</h2>
      <p>
        Reproducible Windows configuration running <strong>Claude Code CLI</strong> and
        <strong>Claude Desktop (Third-Party 3P Mode + DevTools)</strong> through a local
        <strong>FreeLLMAPI</strong> router (<code>http://127.0.0.1:31415</code>) — engineered
        to match original Anthropic ergonomics without model recognition faults, 2-RPM agent deadlocks,
        or cross-project memory bleed.
      </p>
      <p>
        Built around deterministic coding-slot routing, <code>in-process</code> Agent Teams,
        isolated per-project memory hooks, preinstalled official marketplaces, external MCP bridges,
        live quota telemetry, and non-destructive background self-healing.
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

Mapping `ANTHROPIC_MODEL` to `"auto"` triggers `[claude-code:unrecognized_model]` warnings and disables slot intelligence. Each canonical family alias resolves directly in `templates/freellmapi-routing.json` to an empirically verified high-RPM tool-calling upstream:

| Claude Family Slot | Upstream Target | Provider | RPM / Context | Verified Role |
| :--- | :--- | :--- | :--- | :--- |
| `claude-sonnet-4-5` (`default`) | `nvidia/nemotron-3.5-lightning-30b-a3b` | NVIDIA NIM | `40 RPM` / `1M` | Primary coding loop, thinking + tool use |
| `claude-opus-4-5` | `poolside/laguna-xs-2.1` | NVIDIA NIM | `40 RPM` / `262k` | Deep multi-file coding without 2-RPM 429 bursts |
| `claude-haiku-4-5` (Subagents) | `north-mini-code-1-0` | Cohere | `20 RPM` / `256k` | Fast background subagents, titles, summaries |
| Fallback Chain (`#3` – `#10`) | `openrouter/nemotron:free`, `kilo-auto/free`, `command-a-plus-05-2026`, `Qwen3.5-397B-A17B` | Multi-provider | `131k – 1M` | Resilient tool-capable spillover |

> Broken or 2-RPM/slow models (`google`, `llmkiwi`, `aihorde`, `groq`, `typhoon`, `z-ai/glm-5.3-flash`, `Qwen3.6-27B`, `Qwen3.8-27B`) are automatically disabled or deprioritized (`+1000`).

---

<a id="multi-agent-and-og-desktop-parity"></a>

## Multi-Agent & Claude Desktop (3P) Parity

Claude Desktop 3P (`Claude-3p`) enables full local agent parity while separating third-party gateway state from Anthropic's first-party cloud (`Claude-Data`):

- **Subagents & Agent Teams**: Native `Agent` background workers (`CLAUDE_CODE_SUBAGENT_MODEL=claude-haiku-4-5`) plus `CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=1` (`teammateMode: "in-process"`) run multi-agent teams across both CLI and Desktop `</>` sessions without tmux.
- **Desktop Workspace Features**: `</>` Code sessions, Git worktrees, side sessions, Cowork tasks, Artifacts (`artifacts*` flags), `modelPrefer1mContext`, `defaultModelEffort: "high"`, and `Scheduled` tasks are all enabled.
- **1P-Only Scope Note**: Features tied strictly to `claude.ai` cloud accounts in Anthropic's schema (`isDesktopExtensionDirectoryEnabled`, `disableConnectorSignInInApp`, cloud `claude.ai/code` VMs, and screen themes) do not run in 3P gateway mode; remote SaaS connectors use local `mcp-remote` OAuth bridges instead.

---

## Per-Project Memory & Automatic Skill Installation

1. **Zero Cross-Project Context Bleed**:
   - **Auto-Memory & Auto-Dream** store structured notes per repository in `~/.claude/projects/<project-slug>/memory/MEMORY.md`.
   - **Lifecycle Hooks** (`scripts/project-context-hook.mjs`) execute natively on Node.js (`SessionStart` and `PreCompact` only, avoiding slow per-prompt bash forks on Windows) to inject active repo state and snapshot branch context before compaction.
   - **Isolated Knowledge Graph** (`scripts/project-memory-mcp.mjs`) binds `@modelcontextprotocol/server-memory` dynamically to each project's `knowledge-graph.jsonl`.
2. **Prompt-Driven Skill & App Installation**:
   - Bundled skill packs (`document-skills`, `example-skills`, `superpowers`, `cowork-plugin-management`, `code-review`, `feature-dev`, `pr-review-toolkit`, `typescript-lsp`, `pyright-lsp`) plus `skills/auto-setup-and-skills/SKILL.md` and `templates/global-claude.template.md` allow Claude to install skills (`claude plugin install`, `npx -y skills add ...`, `~/.agents/skills`) and external services cleanly on request.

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
| `skills/freellmapi-claude-setup/` | Agent-ready implementation skill and Windows/3P schema reference |
| `skills/auto-setup-and-skills/` | Prompt-driven skill, plugin, and connector auto-installer |
| `templates/` | Secret-free JSON/Markdown templates and routing manifest (`freellmapi-routing.json`) |
| `scripts/configure-claude.ps1` | Full idempotent setup for FreeLLMAPI, CLI, Desktop 3P, plugins, and tasks |
| `scripts/ensure-claude-stack.ps1` | Silent boot and 10-minute drift repair (non-destructive) |
| `scripts/verify-claude.ps1` | 8-stage end-to-end verification suite |
| `scripts/freellmapi-mcp-bridge.mjs` | Stdio-to-HTTP MCP bridge for FreeLLMAPI (`13` tools) |
| `scripts/github-mcp-bridge.mjs` | Tokenless stdio-to-HTTP bridge for GitHub Copilot MCP (`gh auth token`) |
| `scripts/project-memory-mcp.mjs` | Per-project isolated knowledge graph launcher |
| `scripts/project-context-hook.mjs` | Fast Node 24 `SessionStart` and `PreCompact` context hooks |
| `scripts/freellmapi-statusline.mjs` | Live gateway quota, provider pool, 24h usage, and cost line |
| `scripts/connect-service.ps1` | One-command connector setup for Canva, Figma, Notion, Linear, Slack, etc. |
| `scripts/launch-claude-desktop.ps1` | Ensures FreeLLMAPI and DevTools are active before opening Claude Desktop |
| `scripts/install-desktop-statusline-admin.ps1` | Installs `C:\Program Files\ClaudeStatusLine\claude-quota-statusline.cmd` |
| `scripts/register-automation.ps1` | Registers `\ClaudeCode\` boot/heal tasks and Desktop/Start Menu shortcuts |

</details>
