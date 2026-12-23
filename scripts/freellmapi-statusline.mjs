#!/usr/bin/env node
import fs from "node:fs";
import os from "node:os";
import path from "node:path";

const HOME = process.env.USERPROFILE || process.env.HOME || os.homedir();
const APPDATA = process.env.APPDATA || path.join(HOME, "AppData", "Roaming");
const LOCALAPPDATA = process.env.LOCALAPPDATA || path.join(HOME, "AppData", "Local");
const SETTINGS_PATH = path.join(HOME, ".claude", "settings.json");
const CACHE_PATH = path.join(LOCALAPPDATA, "Claude-3p", "freellmapi-statusline-cache.json");
const DB_PATH = path.join(APPDATA, "FreeLLMAPI", "freeapi.db");
const CACHE_TTL_MS = 8000;

const C = {
  reset: "\x1b[0m",
  green: "\x1b[32m",
  yellow: "\x1b[33m",
  red: "\x1b[31m",
  cyan: "\x1b[36m",
  blue: "\x1b[34m",
  gray: "\x1b[90m",
};

function readStdinJson() {
  try {
    if (process.stdin.isTTY) return {};
    const raw = fs.readFileSync(0, "utf8").trim();
    if (!raw) return {};
    return JSON.parse(raw);
  } catch {
    return {};
  }
}

function getToken() {
  if (process.env.ANTHROPIC_AUTH_TOKEN) return process.env.ANTHROPIC_AUTH_TOKEN;
  try {
    const s = JSON.parse(fs.readFileSync(SETTINGS_PATH, "utf8"));
    if (s?.env?.ANTHROPIC_AUTH_TOKEN) return s.env.ANTHROPIC_AUTH_TOKEN;
  } catch {}
  return "";
}

async function callMcpTool(token, name, args = {}) {
  const headers = {
    "Content-Type": "application/json",
    Accept: "application/json, text/event-stream",
  };
  if (token) headers.Authorization = `Bearer ${token}`;
  const res = await fetch("http://127.0.0.1:31415/mcp", {
    method: "POST",
    headers,
    signal: AbortSignal.timeout(1500),
    body: JSON.stringify({
      jsonrpc: "2.0",
      id: 1,
      method: "tools/call",
      params: { name, arguments: args },
    }),
  });
  if (!res.ok) throw new Error(`HTTP ${res.status}`);
  const j = await res.json();
  const txt = j?.result?.content?.[0]?.text;
  return txt ? JSON.parse(txt) : null;
}

async function getSnapshot() {
  try {
    const st = fs.statSync(CACHE_PATH);
    if (Date.now() - st.mtimeMs < CACHE_TTL_MS) {
      return JSON.parse(fs.readFileSync(CACHE_PATH, "utf8"));
    }
  } catch {}

  const token = getToken();
  const [quota, health, usage] = await Promise.all([
    callMcpTool(token, "quota_outlook"),
    callMcpTool(token, "provider_health"),
    callMcpTool(token, "usage_summary", { hours: 24 }),
  ]);

  const snap = { ts: Date.now(), online: true, quota, health, usage };
  try {
    fs.mkdirSync(path.dirname(CACHE_PATH), { recursive: true });
    fs.writeFileSync(CACHE_PATH, JSON.stringify(snap));
  } catch {}
  return snap;
}

function fmtTokens(n) {
  if (!Number.isFinite(n) || n <= 0) return "0";
  if (n >= 1_000_000) return `${(n / 1_000_000).toFixed(1)}M`;
  if (n >= 1_000) return `${Math.round(n / 1_000)}k`;
  return String(n);
}

function formatLine(input, snap) {
  const modelName =
    input?.model?.display_name || input?.model?.id || "FreeLLMAPI";
  const costUsd = input?.cost?.total_cost_usd;
  const costPart =
    typeof costUsd === "number" && Number.isFinite(costUsd)
      ? ` | Est: $${costUsd.toFixed(2)}`
      : "";

  if (!snap || !snap.online) {
    const dbExists = fs.existsSync(DB_PATH);
    return `${C.red}FreeLLMAPI: OFFLINE${C.reset}${dbExists ? " (auto-start paused)" : ""} | Model: ${modelName}${costPart}`;
  }

  const health = snap.health || {};
  const excluded = new Set(["google", "llmkiwi", "aihorde"]);
  let readyProviders = 0;
  let totalCooldowns = 0;
  let activeModels = 0;

  for (const [plat, info] of Object.entries(health)) {
    totalCooldowns += Number(info?.active_cooldowns || 0);
    if (excluded.has(plat)) continue;
    if (Number(info?.available_models || 0) > 0 && (info?.keys?.healthy || 0) > 0) {
      readyProviders += 1;
      activeModels += Number(info.available_models || 0);
    }
  }

  const pools = snap.quota?.pools || [];
  const meterParts = [];
  const knownPct = pools.filter(
    (p) => typeof p?.remainingPct === "number" && !excluded.has(p.platform)
  );
  for (const p of knownPct.slice(0, 2)) {
    meterParts.push(`${p.platform}:${p.remainingPct}%`);
  }

  const exhausted = pools.filter(
    (p) =>
      p &&
      typeof p.remaining === "number" &&
      p.remaining === 0 &&
      ["openrouter", "ovh"].includes(p.platform)
  ).length;

  const unlimitedOrUnmetered = pools.filter(
    (p) =>
      p &&
      !excluded.has(p.platform) &&
      ["nvidia", "cohere", "kilo", "openrouter", "ovh"].includes(p.platform) &&
      p.remaining !== 0
  ).length;

  const usage = snap.usage || {};
  const req24 = Number(usage.requests || 0);
  const tok24 = Number(usage.input_tokens || 0) + Number(usage.output_tokens || 0);

  const gwBadge =
    readyProviders > 0
      ? `${C.green}FreeLLMAPI: OK${C.reset}`
      : `${C.yellow}FreeLLMAPI: DEGRADED${C.reset}`;
  const quotaStr =
    meterParts.length > 0
      ? `Quota ${meterParts.join(", ")} (+${readyProviders} pools)`
      : `Quota: ${readyProviders} active providers (${unlimitedOrUnmetered} pools ready${exhausted ? `, ${exhausted} capped` : ""})`;
  const coolStr =
    totalCooldowns > 0
      ? `${C.yellow}Cooldowns:${totalCooldowns}${C.reset}`
      : `${C.cyan}Cooldowns:0${C.reset}`;

  return `${gwBadge} | ${C.blue}${modelName}${C.reset} | ${quotaStr} | ${coolStr} | 24h: ${req24} req/${fmtTokens(tok24)} tok${costPart}`;
}

const input = readStdinJson();
try {
  const snap = await getSnapshot();
  process.stdout.write(formatLine(input, snap) + "\n");
} catch {
  process.stdout.write(formatLine(input, null) + "\n");
}
