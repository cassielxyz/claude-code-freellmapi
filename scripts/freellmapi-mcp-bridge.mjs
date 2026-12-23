#!/usr/bin/env node
/**
 * Stdio-to-HTTP MCP bridge for FreeLLMAPI (/mcp) + Interactive Quota Dashboard MCP App.
 * Passes through all upstream FreeLLMAPI /mcp tools cleanly and adds `quota_screen`
 * backed by `ui://freellmapi/quota-dashboard.html` (`text/html;profile=mcp-app`) so
 * Claude Desktop renders a live visual quota progress & remaining-usage screen inline.
 */

import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import readline from "node:readline";

const HOME = process.env.USERPROFILE || process.env.HOME || os.homedir();
const MCP_URL = process.env.FREELLMAPI_MCP_URL || "http://127.0.0.1:31415/mcp";
const BASE_URL = MCP_URL.replace(/\/mcp\/?$/, "");
const APP_URI = "ui://freellmapi/quota-dashboard.html";

function resolveApiKey() {
  if (process.env.FREELLMAPI_API_KEY) return process.env.FREELLMAPI_API_KEY.trim();
  if (process.env.ANTHROPIC_API_KEY) return process.env.ANTHROPIC_API_KEY.trim();
  if (process.env.ANTHROPIC_AUTH_TOKEN) return process.env.ANTHROPIC_AUTH_TOKEN.trim();
  try {
    const settingsPath = path.join(HOME, ".claude", "settings.json");
    const parsed = JSON.parse(fs.readFileSync(settingsPath, "utf8"));
    const env = parsed?.env || {};
    const token = env.ANTHROPIC_AUTH_TOKEN || env.ANTHROPIC_API_KEY;
    if (typeof token === "string" && token.trim()) return token.trim();
  } catch {
    // Fall through
  }
  return null;
}

const apiKey = resolveApiKey();

function writeMessage(msg) {
  process.stdout.write(`${JSON.stringify(msg)}\n`);
}

async function callUpstream(reqObj) {
  const res = await fetch(MCP_URL, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      Accept: "application/json",
      Authorization: `Bearer ${apiKey}`,
    },
    signal: AbortSignal.timeout(8000),
    body: JSON.stringify(reqObj),
  });
  if (res.status === 202) return null;
  const text = await res.text();
  if (!text.trim()) {
    throw new Error(`Empty response from ${MCP_URL} (HTTP ${res.status})`);
  }
  return JSON.parse(text);
}

async function callUpstreamTool(name, args = {}) {
  const resp = await callUpstream({
    jsonrpc: "2.0",
    id: 9001,
    method: "tools/call",
    params: { name, arguments: args },
  });
  const txt = resp?.result?.content?.[0]?.text;
  return txt ? JSON.parse(txt) : null;
}

async function fetchMonthlyUsage() {
  try {
    const res = await fetch(`${BASE_URL}/v1/usage`, {
      headers: { Authorization: `Bearer ${apiKey}` },
      signal: AbortSignal.timeout(3000),
    });
    if (!res.ok) return null;
    return await res.json();
  } catch {
    return null;
  }
}

async function buildQuotaSnapshot() {
  const [quota, health, usage24, monthly, routing] = await Promise.all([
    callUpstreamTool("quota_outlook").catch(() => null),
    callUpstreamTool("provider_health").catch(() => null),
    callUpstreamTool("usage_summary", { hours: 24 }).catch(() => null),
    fetchMonthlyUsage(),
    callUpstreamTool("routing_info").catch(() => null),
  ]);
  return {
    generatedAt: new Date().toISOString(),
    gatewayUrl: BASE_URL,
    online: Boolean(quota || health || monthly),
    quota,
    health,
    usage24,
    monthly,
    routing,
  };
}

const QUOTA_TOOL_DEF = {
  name: "quota_screen",
  title: "FreeLLMAPI Quota & Remaining Progress Screen",
  description:
    "Open the live FreeLLMAPI Quota Progress & Remaining Usage visual dashboard inside Claude Desktop, showing per-provider health, remaining quota percentage bars, active cooldowns, 24h & monthly token/request consumption, and active model slot routing.",
  inputSchema: {
    type: "object",
    properties: {},
    additionalProperties: false,
  },
  annotations: {
    readOnlyHint: true,
    destructiveHint: false,
    idempotentHint: true,
    openWorldHint: false,
  },
  _meta: {
    ui: {
      resourceUri: APP_URI,
      visibility: ["model", "app"],
    },
    "ui/resourceUri": APP_URI,
  },
};

function renderQuotaDashboardHtml(initialSnapshot) {
  const safeJson = JSON.stringify(initialSnapshot).replace(/</g, "\\u003c");
  return `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8" />
<meta name="viewport" content="width=device-width,initial-scale=1" />
<title>FreeLLMAPI Quota Screen</title>
<style>
  :root {
    color-scheme: dark;
    --bg: #09090b;
    --panel: #111218;
    --panel-2: #161822;
    --border: #27272a;
    --text: #fafafa;
    --muted: #a1a1aa;
    --dim: #71717a;
    --green: #10b981;
    --amber: #f59e0b;
    --red: #f43f5e;
    --cyan: #06b6d4;
    --blue: #3b82f6;
    --violet: #a855f7;
  }
  * { box-sizing: border-box; }
  body {
    margin: 0;
    padding: 16px;
    background: var(--bg);
    color: var(--text);
    font-family: system-ui, -apple-system, 'Segoe UI', sans-serif;
    line-height: 1.45;
  }
  .shell {
    max-width: 920px;
    margin: 0 auto;
    border: 1px solid var(--border);
    border-radius: 14px;
    background: var(--panel);
    overflow: hidden;
  }
  .spectrum {
    height: 3px;
    background: linear-gradient(90deg, #f43f5e, #f59e0b, #10b981, #06b6d4, #3b82f6, #a855f7);
  }
  .hdr {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: 12px;
    padding: 14px 18px;
    border-bottom: 1px solid var(--border);
  }
  .title { font-size: 16px; font-weight: 650; letter-spacing: -0.02em; }
  .sub { font-size: 12px; color: var(--muted); font-family: ui-monospace, Menlo, Consolas, monospace; margin-top: 2px; }
  .btn {
    border: 1px solid var(--border);
    background: var(--panel-2);
    color: var(--text);
    border-radius: 8px;
    padding: 6px 12px;
    font-size: 12px;
    font-weight: 600;
    cursor: pointer;
  }
  .btn:hover { border-color: #3f3f46; }
  .kpis {
    display: grid;
    grid-template-columns: repeat(4, minmax(0, 1fr));
    border-bottom: 1px solid var(--border);
  }
  @media (max-width: 680px) { .kpis { grid-template-columns: repeat(2, minmax(0, 1fr)); } }
  .kpi { padding: 14px 18px; border-right: 1px solid var(--border); }
  .kpi:last-child { border-right: 0; }
  .kpi-lbl { font-size: 10.5px; color: var(--dim); font-family: ui-monospace, monospace; letter-spacing: 0.08em; text-transform: uppercase; }
  .kpi-val { font-size: 20px; font-weight: 650; margin-top: 4px; font-family: ui-monospace, monospace; }
  .kpi-sub { font-size: 11.5px; color: var(--muted); margin-top: 2px; }
  .section { padding: 16px 18px; border-bottom: 1px solid var(--border); }
  .section:last-child { border-bottom: 0; }
  .sec-title { font-size: 11.5px; color: var(--dim); font-family: ui-monospace, monospace; letter-spacing: 0.08em; text-transform: uppercase; margin-bottom: 12px; }
  .grid { display: grid; grid-template-columns: repeat(auto-fill, minmax(260px, 1fr)); gap: 10px; }
  .card {
    background: #0d0e13;
    border: 1px solid var(--border);
    border-radius: 10px;
    padding: 12px;
  }
  .row { display: flex; justify-content: space-between; align-items: center; gap: 8px; }
  .plat { font-weight: 600; font-size: 13.5px; text-transform: capitalize; }
  .pill {
    font-family: ui-monospace, monospace;
    font-size: 11px;
    padding: 2px 7px;
    border-radius: 999px;
    border: 1px solid var(--border);
    color: var(--muted);
  }
  .pill.ok { color: var(--green); border-color: rgba(16,185,129,0.4); }
  .pill.warn { color: var(--amber); border-color: rgba(245,158,11,0.4); }
  .pill.bad { color: var(--red); border-color: rgba(244,63,94,0.4); }
  .bar-wrap {
    height: 7px;
    background: #1c1e26;
    border-radius: 999px;
    overflow: hidden;
    margin: 9px 0 6px;
  }
  .bar-fill { height: 100%; border-radius: 999px; transition: width 0.25s ease; }
  .meta { font-size: 11.5px; color: var(--muted); font-family: ui-monospace, monospace; display: flex; justify-content: space-between; }
</style>
</head>
<body>
<div class="shell">
  <div class="spectrum"></div>
  <div class="hdr">
    <div>
      <div class="title">FreeLLMAPI Live Quota &amp; Pool Progress</div>
      <div class="sub" id="subtitle">Loading gateway telemetry...</div>
    </div>
    <button class="btn" id="refreshBtn" type="button">Refresh</button>
  </div>
  <div class="kpis" id="kpis"></div>
  <div class="section">
    <div class="sec-title">Provider Remaining Quota &amp; Health Pools</div>
    <div class="grid" id="providers"></div>
  </div>
  <div class="section">
    <div class="sec-title">Monthly Gateway Traffic by Provider</div>
    <div class="grid" id="monthly"></div>
  </div>
</div>
<script>
let snap = ${safeJson};
const EXCLUDED = new Set(["google", "llmkiwi", "aihorde"]);

function fmtTok(n) {
  if (!Number.isFinite(n) || n <= 0) return "0";
  if (n >= 1e6) return (n / 1e6).toFixed(2) + "M";
  if (n >= 1e3) return Math.round(n / 1e3) + "k";
  return String(n);
}

function render(data) {
  if (!data) return;
  snap = data;
  const sub = document.getElementById("subtitle");
  sub.textContent = (data.gatewayUrl || "http://127.0.0.1:31415") + "  ·  updated " + (data.generatedAt || "").replace("T", " ").slice(0, 19);

  const health = data.health || {};
  const u24 = data.usage24 || {};
  const mon = data.monthly || {};
  const pools = (data.quota && data.quota.pools) || [];

  let activePools = 0, cooldowns = 0, totalModels = 0;
  for (const [k, v] of Object.entries(health)) {
    cooldowns += Number(v && v.active_cooldowns || 0);
    if (EXCLUDED.has(k)) continue;
    if (Number(v && v.available_models || 0) > 0 && Number(v && v.keys && v.keys.healthy || 0) > 0) {
      activePools++;
      totalModels += Number(v.available_models || 0);
    }
  }

  document.getElementById("kpis").innerHTML = [
    { lbl: "Active Pools", val: activePools + " ready", sub: totalModels + " tool/chat models", col: "var(--green)" },
    { lbl: "Cooldowns", val: String(cooldowns), sub: cooldowns === 0 ? "Zero throttles active" : "Providers cooling down", col: cooldowns === 0 ? "var(--cyan)" : "var(--amber)" },
    { lbl: "24h Requests", val: String(u24.requests || 0), sub: fmtTok((u24.input_tokens || 0) + (u24.output_tokens || 0)) + " tokens (" + (u24.success_rate ?? 100) + "% ok)", col: "var(--blue)" },
    { lbl: "Monthly (" + (mon.month || "now") + ")", val: String(mon.requests || 0) + " req", sub: fmtTok(mon.tokens || 0) + " tok · resets " + ((mon.resetsAt || "").slice(0, 10) || "-"), col: "var(--violet)" },
  ].map(x => '<div class="kpi"><div class="kpi-lbl">' + x.lbl + '</div><div class="kpi-val" style="color:' + x.col + '">' + x.val + '</div><div class="kpi-sub">' + x.sub + '</div></div>').join("");

  const poolMap = new Map();
  for (const p of pools) {
    if (!p || EXCLUDED.has(p.platform)) continue;
    if (!poolMap.has(p.platform)) poolMap.set(p.platform, []);
    poolMap.get(p.platform).push(p);
  }

  const provKeys = Object.keys(health).filter(k => !EXCLUDED.has(k) && (Number(health[k].available_models || 0) > 0 || poolMap.has(k)));
  document.getElementById("providers").innerHTML = provKeys.map(plat => {
    const h = health[plat] || {};
    const list = poolMap.get(plat) || [];
    const metered = list.find(x => typeof x.remainingPct === "number");
    const zeroCount = list.filter(x => x.remaining === 0).length;
    const healthyKeys = Number(h.keys && h.keys.healthy || 0);
    const cool = Number(h.active_cooldowns || 0);

    let pct = 100, label = "Unmetered / Ready", barCol = "var(--green)", pillCls = "ok", pillText = healthyKeys + " healthy";
    if (metered) {
      pct = Math.max(0, Math.min(100, metered.remainingPct));
      label = (metered.remaining ?? "?") + " / " + (metered.limit ?? "?") + " rem (" + pct + "%)";
      barCol = pct > 50 ? "var(--green)" : pct > 15 ? "var(--amber)" : "var(--red)";
      pillCls = pct > 20 ? "ok" : "warn";
    } else if (list.length > 0 && zeroCount === list.length) {
      pct = 12;
      label = "Pool quota exhausted";
      barCol = "var(--red)";
      pillCls = "bad";
      pillText = "capped";
    } else if (zeroCount > 0) {
      pct = Math.round(((list.length - zeroCount) / list.length) * 100);
      label = (list.length - zeroCount) + "/" + list.length + " sub-pools open";
      barCol = "var(--amber)";
      pillCls = "warn";
    }
    if (cool > 0) { pillCls = "warn"; pillText = cool + " cooldown"; barCol = "var(--amber)"; }

    return '<div class="card">' +
      '<div class="row"><span class="plat">' + plat + '</span><span class="pill ' + pillCls + '">' + pillText + '</span></div>' +
      '<div class="bar-wrap"><div class="bar-fill" style="width:' + pct + '%;background:' + barCol + '"></div></div>' +
      '<div class="meta"><span>' + label + '</span><span>' + (h.available_models || 0) + ' models</span></div>' +
      '</div>';
  }).join("");

  const byPlat = (mon.byPlatform || []).slice().sort((a, b) => b.tokens - a.tokens);
  const maxTok = byPlat.reduce((m, x) => Math.max(m, x.tokens || 0), 1);
  document.getElementById("monthly").innerHTML = byPlat.map((row, idx) => {
    const pct = Math.max(4, Math.round(((row.tokens || 0) / maxTok) * 100));
    const cols = ["var(--cyan)", "var(--blue)", "var(--violet)", "var(--green)", "var(--amber)", "var(--red)"];
    return '<div class="card">' +
      '<div class="row"><span class="plat">' + row.platform + '</span><span class="pill">' + row.requests + ' req</span></div>' +
      '<div class="bar-wrap"><div class="bar-fill" style="width:' + pct + '%;background:' + cols[idx % cols.length] + '"></div></div>' +
      '<div class="meta"><span>' + fmtTok(row.tokens) + ' tokens</span><span>' + Math.round((row.tokens / (mon.tokens || 1)) * 100) + '% share</span></div>' +
      '</div>';
  }).join("") || '<div class="sub">No monthly traffic recorded yet.</div>';
}

render(snap);

// SEP-1865 MCP Apps JSON-RPC postMessage bridge
let nextId = 1;
const pending = new Map();
function sendRpc(method, params) {
  const id = nextId++;
  window.parent.postMessage({ jsonrpc: "2.0", id, method, params }, "*");
  return new Promise((res, rej) => pending.set(id, { res, rej }));
}

window.addEventListener("message", (ev) => {
  const msg = ev.data;
  if (!msg || msg.jsonrpc !== "2.0") return;
  if (msg.id && pending.has(msg.id)) {
    const { res, rej } = pending.get(msg.id);
    pending.delete(msg.id);
    if (msg.error) rej(msg.error); else res(msg.result);
    return;
  }
  if (msg.method === "ui/notifications/tool-result" && msg.params?.structuredContent) {
    render(msg.params.structuredContent);
  }
});

try {
  sendRpc("ui/initialize", {
    protocolVersion: "2025-11-21",
    appInfo: { name: "freellmapi-quota-screen", version: "1.0.0" },
    appCapabilities: { tools: {} },
  }).then(() => {
    window.parent.postMessage({ jsonrpc: "2.0", method: "ui/notifications/initialized", params: {} }, "*");
    try {
      const h = document.documentElement.scrollHeight;
      window.parent.postMessage({ jsonrpc: "2.0", method: "ui/notifications/size-changed", params: { height: h } }, "*");
    } catch {}
  }).catch(() => {});
} catch {}

document.getElementById("refreshBtn").addEventListener("click", async () => {
  const btn = document.getElementById("refreshBtn");
  btn.textContent = "Refreshing...";
  try {
    const res = await sendRpc("tools/call", { name: "quota_screen", arguments: {} });
    if (res?.structuredContent) render(res.structuredContent);
  } catch {}
  btn.textContent = "Refresh";
});
</script>
</body>
</html>`;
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
    // Handle local MCP App UI resource & quota_screen tool natively
    if (reqObj.method === "resources/list") {
      let upstream = null;
      try { upstream = await callUpstream(reqObj); } catch {}
      const resources = Array.isArray(upstream?.result?.resources) ? [...upstream.result.resources] : [];
      if (!resources.some((r) => r.uri === APP_URI)) {
        resources.unshift({
          uri: APP_URI,
          name: "FreeLLMAPI Quota & Remaining Progress Screen",
          description: "Live visual quota progress bars, pool health, and monthly token usage.",
          mimeType: "text/html;profile=mcp-app",
        });
      }
      writeMessage({ jsonrpc: "2.0", id: reqObj.id, result: { ...(upstream?.result || {}), resources } });
      return;
    }

    if (reqObj.method === "resources/read" && reqObj.params?.uri === APP_URI) {
      const snap = await buildQuotaSnapshot();
      writeMessage({
        jsonrpc: "2.0",
        id: reqObj.id,
        result: {
          contents: [
            {
              uri: APP_URI,
              mimeType: "text/html;profile=mcp-app",
              text: renderQuotaDashboardHtml(snap),
              _meta: { ui: { prefersBorder: false } },
            },
          ],
        },
      });
      return;
    }

    if (reqObj.method === "tools/list") {
      const upstream = await callUpstream(reqObj);
      const tools = Array.isArray(upstream?.result?.tools) ? [...upstream.result.tools] : [];
      if (!tools.some((t) => t.name === "quota_screen")) {
        tools.push(QUOTA_TOOL_DEF);
      }
      writeMessage({ jsonrpc: "2.0", id: reqObj.id, result: { ...(upstream?.result || {}), tools } });
      return;
    }

    if (reqObj.method === "tools/call" && reqObj.params?.name === "quota_screen") {
      const snap = await buildQuotaSnapshot();
      const mon = snap.monthly || {};
      const u24 = snap.usage24 || {};
      const summary = `FreeLLMAPI Quota Screen (${snap.generatedAt}): 24h=${u24.requests || 0} req, Month=${mon.requests || 0} req / ${mon.tokens || 0} tok (resets ${mon.resetsAt || "monthly"}).`;
      writeMessage({
        jsonrpc: "2.0",
        id: reqObj.id,
        result: {
          content: [{ type: "text", text: summary }],
          structuredContent: snap,
        },
      });
      return;
    }

    if (reqObj.method === "initialize") {
      const upstream = await callUpstream(reqObj);
      if (upstream?.result) {
        upstream.result.capabilities = {
          ...(upstream.result.capabilities || {}),
          resources: upstream.result.capabilities?.resources || {},
        };
      }
      writeMessage(upstream);
      return;
    }

    // Forward all other upstream FreeLLMAPI requests verbatim
    const upstream = await callUpstream(reqObj);
    if (isNotification || upstream === null) return;
    writeMessage(upstream);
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
