# Contributing

Contributions that improve coding model routing, cross-project memory hooks, Windows/Desktop 3P reliability, or official connector presets are welcome.

## Guidelines

1. **Never commit secrets or user-specific runtime state**:
   - No live `freellmapi-*` tokens, GitHub PATs, `.db` files, `.bak*` snapshots, or DPAPI `__sealed__:v1:` blobs.
   - Always parameterize secrets with placeholders (`${FREELLMAPI_API_KEY}`, `${DPAPI_SEALED_API_KEY}`).
2. **Verify locally before opening a PR**:
   - Validate `.mjs` syntax (`node --check scripts/<file>.mjs`) and JSON syntax in `templates/`.
   - On Windows with FreeLLMAPI and Claude Code installed, run `.\scripts\verify-claude.ps1` and ensure exit code `0`.
3. **Keep README visual assets emoji-free**:
   - Use custom SVGs under `assets/` rather than emojis or unverified external images.
