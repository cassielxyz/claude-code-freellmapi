# Schemas, 3P-vs-1P Differences & Windows Edge Cases

## 1. Windows `sessionStatusLine` Path Restriction (Claude Desktop)

In Claude Desktop (`index.chunk-b8spp5oy.js`), `sessionStatusLine.command` validates the Windows executable/script path strictly:
- Must start with `C:\Program Files\` or `C:\Program Files (x86)\`.
- No `args` property is supported on `sessionStatusLine`; only `{ "command": "..." }` and optional `platformOverrides`.
- No double quotes, `%`, or control characters in the command path.
- Spawning strips `PATH` to `[System32, Windows, WindowsPowerShell\v1.0]` and strips `NODE_*`, `PYTHON*`, `ELECTRON_*`, `ANTHROPIC_*`, and `CLAUDE_*`.

Therefore, `C:\Program Files\ClaudeStatusLine\claude-quota-statusline.cmd` must invoke `"C:\Program Files\nodejs\node.exe"` by absolute path and point to `scripts\freellmapi-statusline.mjs`. Writing into `C:\Program Files\` requires one-time UAC elevation (`scripts\install-desktop-statusline-admin.ps1`). Never place `sessionStatusLine` in `configLibrary` until the wrapper file exists on disk, or Desktop logs `[custom-3p]` missing-program faults.

## 2. Claude Desktop `Claude-3p` Feature Parity (`managedConfigSchemas.js`)

| Feature | 3P Scope Support | Notes |
| --- | --- | --- |
| `</>` Code Tab (`isClaudeCodeForDesktopEnabled`, `codeModeWithSandboxEnabled`) | Yes (`3p`) | Full local sessions, worktrees, diffs, MCP tools, plugins |
| Cowork / Tasks (`coworkTabEnabled`, `scheduledTasksEnabled`) | Yes (`3p`) | Local agent mode, skills, scheduled tasks |
| Multi-Agent Subagents & Agent Teams (`CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=1`) | Yes | Set `teammateMode: "in-process"` for Windows & Desktop parity |
| Auto-Memory & Auto-Dream (`autoMemoryEnabled`, `autoDreamEnabled`) | Yes | Shared `~/.claude/projects/<slug>/memory/MEMORY.md` across CLI & Desktop |
| Lifecycle Hooks (`SessionStart`, `PreCompact`) | Yes | Use Windows-native Node 24 scripts; avoid bash+jq per-prompt plugins |
| Marketplaces & Local Plugins (`allowedPluginMarketplaces`, `userPluginMarketplacesEnabled`) | Yes (`3p`) | Synced via `cowork_plugins` + `cowork_settings.json` |
| Artifacts (`artifactsEnabled`, `artifactsConnectorsEnabled`, `artifactsDesignSystemsEnabled`, etc.) | Yes (`3p`) | Slides, docs, sheets, dashboards, design systems |
| 1M Context & Model Discovery (`modelPrefer1mContext`, `modelDiscoveryEnabled`) | Yes (`3p`) | Requires `expose_cc_discovery_aliases=1` in FreeLLMAPI |
| 1P Extension Directory & `claude.ai` OAuth Connectors (`isDesktopExtensionDirectoryEnabled`) | No (`1p` only) | Replace via `mcp-remote` + `connect-service.ps1` in `claude_desktop_config.json` |
| Cloud VM / Screen Themes (`screenThemesEnabled`, `windowTitleNamesEnabled`) | No (`1p` only) | Desktop 3P runs sessions locally on the user's machine |

## 3. Preserving DPAPI Secrets in `Claude-3p`

`Claude-3p\configLibrary\<appliedId>.json` stores `inferenceGatewayApiKey` as `__sealed__:v1:...` encrypted via Windows DPAPI for the current user account. Scripts must read the existing `appliedProfile.json`, preserve `inferenceGatewayApiKey` byte-for-byte, and never overwrite it with a plaintext key or placeholder.
