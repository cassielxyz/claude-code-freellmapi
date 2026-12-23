---
description: Adversarial "Grill Me" review of current changes for edge cases, security, dead code, and test proof before committing
allowed-tools: Bash, Read, Glob, Grep, Agent
---

Act as a demanding staff engineer and **grill the implementation ruthlessly** before committing or opening a PR:

Focus area (optional): $ARGUMENTS

Audit steps:
1. Run `git status -s` and `git diff` (staged + unstaged) — read every modified hunk and surrounding callers.
2. Hunt specifically for:
   - Silent failure paths, unhandled errors, race conditions, or OS/Windows path bugs
   - Security leaks (secrets, unvalidated paths, shell injection, broken permissions)
   - Duplicated logic, over-engineered abstractions (flag where `/simplify` applies), or dead code
   - Unverified claims — demand real build, lint, or test runs proving every fixed edge case
3. Output concrete `file:line` issues ordered by severity, state what passed/failed when tested, and ask targeted design questions if anything remains ambiguous.
