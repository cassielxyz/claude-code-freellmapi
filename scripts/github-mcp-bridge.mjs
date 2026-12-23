#!/usr/bin/env node
import { execFileSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import readline from "node:readline";

const MCP_URL = process.env.GITHUB_MCP_URL || "https://api.githubcopilot.com/mcp/";

function resolveGitHubToken() {
  if (process.env.GITHUB_PERSONAL_ACCESS_TOKEN) {
    return process.env.GITHUB_PERSONAL_ACCESS_TOKEN.trim();
  }
  if (process.env.GH_TOKEN) {
    return process.env.GH_TOKEN.trim();
  }
  const candidates = [
    "C:\\Program Files\\GitHub CLI\\gh.exe",
    "gh",
  ];
  for (const bin of candidates) {
    try {
      if (bin.includes("\\") && !fs.existsSync(bin)) continue;
      const out = execFileSync(bin, ["auth", "token"], {
        encoding: "utf8",
        timeout: 4000,
        windowsHide: true,
      }).trim();
      if (out) return out;
    } catch {}
  }
  return "";
}

const token = resolveGitHubToken();
let sessionId = null;

function send(obj) {
  process.stdout.write(JSON.stringify(obj) + "\n");
}

function parseSseOrJson(text) {
  const trimmed = text.trim();
  if (!trimmed) return [];
  if (trimmed.startsWith("{") || trimmed.startsWith("[")) {
    try {
      return [JSON.parse(trimmed)];
    } catch {}
  }
  const msgs = [];
  let dataLines = [];
  for (const line of text.split(/\r?\n/)) {
    if (line.startsWith("data:")) {
      dataLines.push(line.slice(5).trimStart());
    } else if (line.trim() === "" && dataLines.length > 0) {
      const payload = dataLines.join("\n").trim();
      dataLines = [];
      if (payload && payload !== "[DONE]") {
        try {
          msgs.push(JSON.parse(payload));
        } catch {}
      }
    }
  }
  if (dataLines.length > 0) {
    const payload = dataLines.join("\n").trim();
    if (payload && payload !== "[DONE]") {
      try {
        msgs.push(JSON.parse(payload));
      } catch {}
    }
  }
  return msgs;
}

async function handleMessage(msg) {
  const isNotification = msg.id === undefined || msg.id === null;
  if (!token) {
    if (!isNotification) {
      send({
        jsonrpc: "2.0",
        id: msg.id,
        error: {
          code: -32001,
          message: "GitHub token unavailable. Run `gh auth login` or set GITHUB_PERSONAL_ACCESS_TOKEN.",
        },
      });
    }
    return;
  }

  const headers = {
    "Content-Type": "application/json",
    Accept: "application/json, text/event-stream",
    Authorization: `Bearer ${token}`,
    "User-Agent": "claude-desktop-github-bridge/1.0",
  };
  if (sessionId) headers["mcp-session-id"] = sessionId;

  try {
    const res = await fetch(MCP_URL, {
      method: "POST",
      headers,
      body: JSON.stringify(msg),
    });

    const sid = res.headers.get("mcp-session-id");
    if (sid) sessionId = sid;
    if (isNotification || res.status === 202 || res.status === 204) return;

    const text = await res.text();
    if (!res.ok) {
      send({
        jsonrpc: "2.0",
        id: msg.id,
        error: {
          code: -32000,
          message: `GitHub MCP HTTP ${res.status}: ${text.slice(0, 300)}`,
        },
      });
      return;
    }

    const parsed = parseSseOrJson(text);
    for (const item of parsed) send(item);
  } catch (err) {
    if (!isNotification) {
      send({
        jsonrpc: "2.0",
        id: msg.id,
        error: {
          code: -32000,
          message: err?.message || String(err),
        },
      });
    }
  }
}

const rl = readline.createInterface({ input: process.stdin, crlfDelay: Infinity });
rl.on("line", (line) => {
  const trimmed = line.trim();
  if (!trimmed) return;
  try {
    const msg = JSON.parse(trimmed);
    void handleMessage(msg);
  } catch {}
});
