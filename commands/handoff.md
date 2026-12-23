---
description: Save a structured Done / In Progress / Next / Gotchas session handoff into project memory before /clear
allowed-tools: Read, Write, Edit, Bash
---

Capture a crisp session handoff before resetting context with `/clear`:

Optional notes: $ARGUMENTS

Steps:
1. Check `git status -s` and active branch.
2. Locate this project's memory folder (`~/.claude/projects/<encoded-cwd>/memory/`).
3. Write or update `HANDOFF.md` (and update `MEMORY.md` summary if durable decisions were made) with:
   - **Done**: Verified completed changes and file paths
   - **In Progress**: Uncommitted work or open checks
   - **Next**: Exact next 1–3 concrete steps
   - **Gotchas**: Observed pitfalls or constraints to avoid repeating
4. Reply with the handoff summary and the exact file link so the next clean session can resume immediately.
