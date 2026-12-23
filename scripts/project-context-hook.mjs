#!/usr/bin/env node
import { execFileSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";

const HOME = process.env.USERPROFILE || process.env.HOME || os.homedir();
const CLAUDE_DIR = path.join(HOME, ".claude");

function readStdin() {
  try {
    if (process.stdin.isTTY) return {};
    const raw = fs.readFileSync(0, "utf8").trim();
    return raw ? JSON.parse(raw) : {};
  } catch {
    return {};
  }
}

function encodeProjectSlug(dir) {
  return path.resolve(dir).replace(/[:\\/ ]/g, "-");
}

function isRealProject(dir) {
  if (!dir) return false;
  const r = path.resolve(dir).toLowerCase();
  const h = path.resolve(HOME).toLowerCase();
  if (r === h || r.endsWith("\\system32") || r === "c:\\" || r === "c:\\windows") {
    return false;
  }
  return fs.existsSync(r);
}

function gitSnapshot(cwd) {
  try {
    const branch = execFileSync("git", ["rev-parse", "--abbrev-ref", "HEAD"], {
      cwd,
      encoding: "utf8",
      timeout: 1200,
      stdio: ["ignore", "pipe", "ignore"],
      windowsHide: true,
    }).trim();
    const status = execFileSync("git", ["status", "-s"], {
      cwd,
      encoding: "utf8",
      timeout: 1200,
      stdio: ["ignore", "pipe", "ignore"],
      windowsHide: true,
    })
      .split(/\r?\n/)
      .filter(Boolean);
    return { branch, dirtyCount: status.length, dirtySample: status.slice(0, 8) };
  } catch {
    return null;
  }
}

function ensureMemoryFile(memFile, projectPath) {
  if (!fs.existsSync(memFile)) {
    fs.mkdirSync(path.dirname(memFile), { recursive: true });
    const name = path.basename(projectPath) || projectPath;
    fs.writeFileSync(
      memFile,
      `# ${name} — Project Memory\n\n- Project Root: \`${projectPath}\`\n\n## Architecture & Conventions\n\n## Key Decisions & Pitfalls\n`,
      "utf8"
    );
  }
}

function readHeadLines(filePath, maxLines = 45, maxChars = 2200) {
  try {
    const raw = fs.readFileSync(filePath, "utf8");
    const lines = raw.split(/\r?\n/).slice(0, maxLines).join("\n");
    return lines.length > maxChars ? lines.slice(0, maxChars) + "\n..." : lines;
  } catch {
    return "";
  }
}

const payload = readStdin();
const eventName = payload.hook_event_name || process.argv[2] || "SessionStart";
const cwd = payload.cwd || process.env.CLAUDE_PROJECT_DIR || process.cwd();

if (!isRealProject(cwd)) {
  process.exit(0);
}

const slug = encodeProjectSlug(cwd);
const memDir = path.join(CLAUDE_DIR, "projects", slug, "memory");
const memFile = path.join(memDir, "MEMORY.md");
const handoffFile = path.join(memDir, "precompact-handoff.md");
const graphFile = path.join(memDir, "knowledge-graph.jsonl");

ensureMemoryFile(memFile, cwd);
const git = gitSnapshot(cwd);

if (eventName === "PreCompact" || eventName === "SessionEnd") {
  const now = new Date().toISOString();
  const label = eventName === "PreCompact" ? "Pre-Compact Handoff" : "Last Session Snapshot";
  const lines = [
    `# ${label}`,
    `- Captured: ${now}`,
    `- Project: \`${cwd}\``,
    git ? `- Git branch: \`${git.branch}\` (${git.dirtyCount} modified files)` : `- Git: non-git workspace`,
  ];
  if (git && git.dirtySample.length > 0) {
    lines.push("- Working tree:", ...git.dirtySample.map((s) => `  - \`${s}\``));
  }
  fs.mkdirSync(memDir, { recursive: true });
  fs.writeFileSync(handoffFile, lines.join("\n") + "\n", "utf8");

  if (eventName === "PreCompact") {
    const out = {
      hookSpecificOutput: {
        hookEventName: "PreCompact",
        additionalContext: `Context compaction triggered for project "${path.basename(cwd)}". Snapshot saved to ${handoffFile}. Preserve confirmed architectural decisions, active file paths, and next steps in ${memFile} and this project's memory graph (${graphFile}).`,
      },
    };
    process.stdout.write(JSON.stringify(out) + "\n");
  }
  process.exit(0);
}

if (eventName === "SessionStart") {
  const parts = [
    `[Project Context Memory] Active project: ${cwd}`,
    `- Auto-Memory file: ${memFile}`,
    `- Isolated knowledge graph: ${graphFile}`,
  ];
  if (git) {
    parts.push(`- Git: branch \`${git.branch}\`, ${git.dirtyCount} uncommitted change(s)`);
  }
  const hasLocalClaudeMd = fs.existsSync(path.join(cwd, "CLAUDE.md"));
  if (hasLocalClaudeMd) {
    parts.push(`- Local CLAUDE.md present: ${path.join(cwd, "CLAUDE.md")}`);
  }
  const memText = readHeadLines(memFile, 35, 1600).trim();
  if (memText) {
    parts.push(`- MEMORY.md summary:\n${memText}`);
  }
  const handoffText = readHeadLines(handoffFile, 15, 700).trim();
  if (handoffText) {
    parts.push(`- Last pre-compact state:\n${handoffText}`);
  }

  const out = {
    hookSpecificOutput: {
      hookEventName: "SessionStart",
      additionalContext: parts.join("\n"),
    },
  };
  process.stdout.write(JSON.stringify(out) + "\n");
  process.exit(0);
}
