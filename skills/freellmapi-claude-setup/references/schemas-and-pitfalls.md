# Schemas, 3P-vs-1P Differences & Windows Edge Cases

## 1. Windows `sessionStatusLine` Path Restriction (Claude Desktop)

In Claude Desktop (`index.chunk-b8spp5oy.js`), `sessionStatusLine.command` validates the Windows executable/script path strictly:
- Must start with `C:\Program Files\` or `C:\Program Files (x86)\`.
- No `args` property is supported on `sessionStatusLine`; only `{ "command": "..." }` and optional `platformOverrides`.
- No double quotes, `%`, or control characters in the command path.
- Spawning strips `PATH` to `[System32, Windows, WindowsPowerShell\v1.0]` and strips `NODE_*`, `PYTHON*`, `ELECTRON_*`, `ANTHROPIC_*`, and `CLAUDE_*`.

Therefore, `C:\Program Files\ClaudeStatusLine\claude-quota-statusline.cmd` must invoke `node.exe` by absolute path and point to `scripts\freellmapi-statusline.mjs`. Writing into `C:\Program Files\` requires one-time UAC elevation (`scripts\install-desktop-statusline-admin.ps1`). Never place `sessionStatusLine` in `configLibrary` until the wrapper file exists on disk, or Desktop logs `[custom-3p]` missing-program faults.

## 2. Claude Desktop `Claude-3p` Feature Parity (`managedConfigSchemas.js`)

| Feature | 3P Scope Support | Notes |
| --- | --- | --- |
| `</>` Code Tab (`isClaudeCodeForDesktopEnabled`, `codeModeWithSandboxEnabled`) | Yes (`3p`) | Full local sessions, worktrees, diffs, MCP tools, plugins |
| Desktop Home & Tasks (`desktopHome: "standard"`, `scheduledTasksEnabled`) | Yes (`3p`) | Enum (`"standard"`, `"simple"`, `"no-vm"`, `"off"`); replaces deprecated `coworkTabEnabled` (ignored by builds after `4.4212`) |
| Multi-Agent Subagents & Agent Teams (`CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=1`) | Yes | Set `teammateMode: "in-process"` for Windows & Desktop parity |
| Auto-Memory & Auto-Dream (`autoMemoryEnabled`, `autoDreamEnabled`) | Yes (`3p` Code tab) | Desktop `</>` Code sessions share `~/.claude/projects/<slug>/memory/MEMORY.md` with CLI; Cowork sessions isolate `autoMemoryHostDir` inside `Claude-3p\local-agent-mode-sessions\` |
| Lifecycle Hooks (`SessionStart`, `PreCompact`, `SessionEnd`) | Yes | Use Windows-native Node scripts; avoid per-tool Python/Bash hook plugins |
| Marketplaces & Local Plugins (`allowedPluginMarketplaces`, `userPluginMarketplacesEnabled`) | Yes (`3p`) | Desktop `</>` Code (`CCD`) loads all entries in `cowork_plugins/installed_plugins.json` regardless of `cowork_settings.json` `enabledPlugins`; uninstall unwanted plugins (`claude plugin uninstall`) rather than relying only on `enabledPlugins` |
| Artifacts (`artifactsEnabled`, `artifactsConnectorsEnabled`, `artifactsDesignSystemsEnabled`, etc.) | Yes (`3p`) | Slides, docs, sheets, dashboards, design systems |
| 1M Context & Model Discovery (`modelPrefer1mContext`, `modelDiscoveryEnabled`) | Yes (`3p`) | Requires `expose_cc_discovery_aliases=1` in FreeLLMAPI |
| 1P Extension Directory & `claude.ai` OAuth Connectors (`isDesktopExtensionDirectoryEnabled`) | No (`1p` only) | Replace via `mcp-remote` + `connect-service.ps1` in `claude_desktop_config.json` |
| Cloud VM / Screen Themes (`screenThemesEnabled`, `windowTitleNamesEnabled`) | No (`1p` only) | Desktop 3P runs sessions locally on the user's machine |

## 3. Preserving DPAPI Secrets in `Claude-3p`

`Claude-3p\configLibrary\<appliedId>.json` stores `inferenceGatewayApiKey` as `__sealed__:v1:...` encrypted via Windows DPAPI for the current user account. Scripts must read the existing `appliedProfile.json`, preserve `inferenceGatewayApiKey` byte-for-byte, and never overwrite it with a plaintext key or placeholder.
