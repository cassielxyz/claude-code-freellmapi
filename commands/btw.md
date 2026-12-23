---
description: Ask a quick side question without altering files or interrupting the main task
argument-hint: <question>
allowed-tools: Read, Glob, Grep, Agent
---

Answer the user's side question directly and concisely **without editing files, running state-changing commands, or derailing the current task**.

Side question:
$ARGUMENTS

Rules:
1. Do NOT write, edit, or delete files, and do NOT switch git branches or run mutating commands.
2. If you need codebase context, inspect quickly with `Read`/`Glob`/`Grep` or one read-only `Explore` subagent.
3. Give a crisp, direct answer, then end with one short line confirming the active workspace/task state was left untouched.
