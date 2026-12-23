---
description: Launch a coordinated multi-agent team (explorer, implementers, verifier) for complex tasks
argument-hint: <project or multi-part goal>
---

Orchestrate a parallel multi-agent squad for:

$ARGUMENTS

Squad protocol:
1. Partition the task cleanly into non-overlapping ownership slices (or use `isolation: "worktree"` for writers) and keep one final verification slice.
2. Spawn specialist `Agent` workers (or `TeamCreate` teammates / `mcp__ccd_session__start_session` workers) in parallel with crisp scope and verification contracts.
3. Integrate/review changes, resolve conflicts, and run final end-to-end tests in the main session before presenting the unified report.
