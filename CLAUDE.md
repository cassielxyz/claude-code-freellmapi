# Claude Code + FreeLLMAPI Unified Gateway Configuration

This repository manages the local configuration, routing manifest, MCP bridge, and verification suite for running **Claude Code CLI** and **Claude Desktop (3P gateway mode)** through **FreeLLMAPI** (`http://127.0.0.1:31415`).

## Rules for Agents Working in This Repo
- Never commit live API keys, DPAPI-sealed blobs, `freeapi.db`, or generated user config files (`settings.json`, `claude_desktop_config.json`, `configLibrary/`).
- Keep all templates in `templates/` secret-free using placeholders (`${FREELLMAPI_API_KEY}`, `${DPAPI_SEALED_API_KEY}`, `${BRIDGE_SCRIPT_PATH}`, `${STATUSLINE_SCRIPT_PATH}`).
- After modifying any template, routing manifest, or script, run `powershell -ExecutionPolicy Bypass -File scripts/verify-claude.ps1` (or `scripts/ensure-claude-stack.ps1`) to verify gateway models, MCP tools, CLI tool execution, scheduled automation, and Desktop 3P logs.
