#!/usr/bin/env node
import { spawn } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";

const HOME = process.env.USERPROFILE || process.env.HOME || os.homedir();
const CLAUDE_DIR = path.join(HOME, ".claude");
const SERVER_ENTRY = path.join(
  CLAUDE_DIR,
  "mcp-servers",
  "node_modules",
  "@modelcontextprotocol",
  "server-memory",
  "dist",
  "index.js"
);

function encodeProjectSlug(cwd) {
  return path.resolve(cwd).replace(/[:\\/ ]/g, "-");
}

function isProjectDirectory(cwd) {
  if (!cwd) return false;
  const resolved = path.resolve(cwd).toLowerCase();
  const homeLower = path.resolve(HOME).toLowerCase();
  if (resolved === homeLower) return false;
  if (
    resolved.endsWith("\\system32") ||
    resolved === "c:\\" ||
    resolved === "c:\\windows" ||
    resolved.includes("\\windowsapps\\") ||
    resolved.includes("\\appdata\\local\\programs\\")
  ) {
    return false;
  }
  return true;
}

function resolveMemoryPath() {
  if (process.env.CLAUDE_PROJECT_MEMORY_OVERRIDE) {
    return process.env.CLAUDE_PROJECT_MEMORY_OVERRIDE;
  }
  const cwd = process.env.CLAUDE_PROJECT_DIR || process.cwd();
  if (isProjectDirectory(cwd)) {
    const slug = encodeProjectSlug(cwd);
    const memDir = path.join(CLAUDE_DIR, "projects", slug, "memory");
    fs.mkdirSync(memDir, { recursive: true });
    return path.join(memDir, "knowledge-graph.jsonl");
  }
  return path.join(CLAUDE_DIR, "mcp-memory.jsonl");
}

const memPath = resolveMemoryPath();
fs.mkdirSync(path.dirname(memPath), { recursive: true });

const child = spawn(process.execPath, [SERVER_ENTRY], {
  stdio: "inherit",
  env: {
    ...process.env,
    MEMORY_FILE_PATH: memPath,
  },
  windowsHide: true,
});

child.on("exit", (code, signal) => {
  if (signal) process.kill(process.pid, signal);
  process.exit(code ?? 0);
});
