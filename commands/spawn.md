---
description: Spawn an isolated parallel session or background worker for an independent task
argument-hint: <task description>
---

Launch an isolated parallel worker for the requested task:

$ARGUMENTS

Execution strategy:
1. If `mcp__ccd_session__start_session` is available (Claude Desktop), decide whether the task needs code edits (`use_worktree: true`) or is read-only (`use_worktree: false`), write a complete self-contained brief naming exact files/goals/done criteria, and start the session with `initiation: "user_asked"`.
2. Otherwise (Claude Code CLI / subagent mode), launch a background `Agent` (`run_in_background: true`, using `isolation: "worktree"` if editing files) with explicit file ownership and verification requirements.
3. Confirm the spawned worker/session ID cleanly and summarize what it owns so work continues in parallel.
