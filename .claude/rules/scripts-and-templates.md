---
paths:
  - "scripts/**"
  - "templates/**"
  - "commands/**"
---

# Repo Safety & Windows Portability Rules

- Never write live API keys, tokens, or DPAPI blobs (`__sealed__:v1:...`) into `templates/` or `scripts/`.
- Keep PowerShell scripts Windows PowerShell 5.1 compatible (no `&&`/`||`, no bash-only commands).
- When copying plugin marketplaces or caches into `Claude-3p`, always ignore `.git` so read-only packfiles never fail with `Errno 13`.
- Avoid adding blocking per-prompt or per-tool Python/Bash hooks; keep automated hooks fast (`SessionStart`, `PreCompact`, `SessionEnd` in Node.js).
