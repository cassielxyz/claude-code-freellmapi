#!/usr/bin/env node
/**
 * Stdio-to-HTTP MCP bridge for FreeLLMAPI (/mcp).
 * Claude Desktop's claude_desktop_config.json validates stdio servers (command + args).
 * This bridge forwards newline-delimited JSON-RPC messages over stdio to FreeLLMAPI's
 * stateless HTTP POST /mcp endpoint with Bearer authentication.
 */

import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import readline from "node:readline";

const MCP_URL = process.env.FREELLMAPI_MCP_URL || "http://127.0.0.1:31415/mcp";

function resolveApiKey() {
  if (process.env.FREELLMAPI_API_KEY) return process.env.FREELLMAPI_API_KEY.trim();
  if (process.env.ANTHROPIC_API_KEY) return process.env.ANTHROPIC_API_KEY.trim();
  if (process.env.ANTHROPIC_AUTH_TOKEN) return process.env.ANTHROPIC_AUTH_TOKEN.trim();
  try {
    const settingsPath = path.join(os.homedir(), ".claude", "settings.json");
    const parsed = JSON.parse(fs.readFileSync(settingsPath, "utf8"));
    const env = parsed?.env || {};
    const token = env.ANTHROPIC_AUTH_TOKEN || env.ANTHROPIC_API_KEY;
    if (typeof token === "string" && token.trim()) return token.trim();
  } catch {
    // Fall through to null
  }
  return null;
}

const apiKey = resolveApiKey();

function writeMessage(msg) {
  process.stdout.write(`${JSON.stringify(msg)}\n`);
}

async function handleLine(line) {
  const trimmed = line.trim();
  if (!trimmed) return;

  let reqObj;
  try {
    reqObj = JSON.parse(trimmed);
  } catch (err) {
    writeMessage({
      jsonrpc: "2.0",
      id: null,
      error: { code: -32700, message: `Parse error: ${err.message}` },
    });
    return;
  }

  const isNotification = reqObj.id === undefined || reqObj.id === null;
  if (!apiKey) {
    if (!isNotification) {
      writeMessage({
        jsonrpc: "2.0",
        id: reqObj.id,
        error: {
          code: -32001,
          message: "Missing FreeLLMAPI API key (set FREELLMAPI_API_KEY or configure ~/.claude/settings.json).",
        },
      });
    }
    return;
  }

  try {
    const res = await fetch(MCP_URL, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        Accept: "application/json",
        Authorization: `Bearer ${apiKey}`,
      },
      body: JSON.stringify(reqObj),
    });

    // JSON-RPC notifications return 202 Accepted with empty body
    if (res.status === 202 || isNotification) return;

    const text = await res.text();
    if (!text.trim()) {
      writeMessage({
        jsonrpc: "2.0",
        id: reqObj.id,
        error: { code: -32603, message: `Empty response from ${MCP_URL} (HTTP ${res.status})` },
      });
      return;
    }

    const parsed = JSON.parse(text);
    writeMessage(parsed);
  } catch (err) {
    if (!isNotification) {
      writeMessage({
        jsonrpc: "2.0",
        id: reqObj.id,
        error: { code: -32603, message: `Bridge error contacting ${MCP_URL}: ${err.message}` },
      });
    }
  }
}

const rl = readline.createInterface({ input: process.stdin, crlfDelay: Infinity });
rl.on("line", (line) => {
  void handleLine(line);
});
