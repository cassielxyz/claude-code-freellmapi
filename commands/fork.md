---
description: Fork the current task into an isolated Git worktree branch/session to test an alternative safely
argument-hint: <experiment or alternative approach>
---

Fork an isolated exploration branch without touching the current checkout:

$ARGUMENTS

Steps:
1. If `mcp__ccd_session__start_session` is available (Claude Desktop), start a forked side session (`context: "fork"`, `use_worktree: true`, `initiation: "user_asked"`) with a crisp goal and success criteria.
2. Otherwise (CLI), spawn a background `Agent` with `isolation: "worktree"` (`run_in_background: true`) to implement and test the alternative safely in its own worktree.
3. Confirm the active main working tree stays untouched while the fork runs.
