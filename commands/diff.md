---
description: Review current git diff, uncommitted files, and key hunks (or open the Desktop Diff pane)
allowed-tools: Bash, Read
---

Review current repository changes cleanly:

$ARGUMENTS

Steps:
1. If running inside Claude Desktop and `mcp__ccd_view__show_pane` is available, call it to surface the Diff view when appropriate.
2. Run `git status -s` and `git diff --stat` (plus `git diff --staged --stat`).
3. Summarize modified files, line deltas, and any potential risks or leftover debug code concisely.
