---
description: Run in full-speed autonomous Turbo mode with parallel subagents and end-to-end verification
argument-hint: <task or goal>
---

Execute the user's request end-to-end in full-speed **Turbo mode**:

$ARGUMENTS

Workflow:
1. Batch independent discovery (`Read`, `Glob`, `Grep`, parallel `Agent` explorers) on the first turn.
2. Plan concrete non-overlapping edits, then apply changes directly without stopping on minor choices unless an irreversible external action or missing secret is blocked.
3. Dispatch independent implementation/verification subtasks in parallel when multiple files or components are involved.
4. Run real build, lint, or test checks after the final edit and report only observed results, file paths, and command outcomes.
