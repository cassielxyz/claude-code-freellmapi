[CmdletBinding()]
param(
  [ValidateSet("bypassPermissions", "acceptEdits", "default")]
  [string]$PermissionMode = "bypassPermissions",
  [string]$ProjectsDir = "",
  [switch]$SkipFreeLLMAPI,
  [switch]$SkipPackages,
  [switch]$RestartApps
)

$ErrorActionPreference = "Stop"
$repoRoot = Split-Path -Parent $PSScriptRoot
$ts = Get-Date -Format "yyyyMMdd-HHmmss"

$freeDir = Join-Path $env:APPDATA "FreeLLMAPI"
$freeDb = Join-Path $freeDir "freeapi.db"
$freeExe = Join-Path $env:LOCALAPPDATA "Programs\freellmapi-desktop\FreeLLMAPI.exe"
$mcpRoot = Join-Path $env:USERPROFILE ".claude\mcp-servers"
$claudeFilesDir = Join-Path $env:USERPROFILE "Claude"
if ([string]::IsNullOrWhiteSpace($ProjectsDir)) {
  $defaultGhDir = Join-Path $env:USERPROFILE "Documents\github projects"
  $ProjectsDir = if (Test-Path $defaultGhDir) { $defaultGhDir } else { $env:USERPROFILE }
}
$projectsDir = $ProjectsDir

if (-not $SkipFreeLLMAPI -and -not (Test-Path $freeDb)) {
  throw "FreeLLMAPI database not found at $freeDb. Launch FreeLLMAPI once first (or pass -SkipFreeLLMAPI)."
}

New-Item -ItemType Directory -Force -Path $claudeFilesDir | Out-Null
New-Item -ItemType Directory -Force -Path $projectsDir | Out-Null
New-Item -ItemType Directory -Force -Path $mcpRoot | Out-Null

# Persist Step 0 choices so 10-minute self-heal respects user intent
$setupProfilePath = Join-Path $env:USERPROFILE ".claude\setup-profile.json"
New-Item -ItemType Directory -Force -Path (Split-Path -Parent $setupProfilePath) | Out-Null
@{
  gatewayType    = if ($SkipFreeLLMAPI) { "custom" } else { "freellmapi" }
  permissionMode = $PermissionMode
  projectsDir    = $projectsDir
  repoRoot       = $repoRoot
} | ConvertTo-Json -Depth 4 | Set-Content -Path $setupProfilePath -Encoding UTF8

if (-not $SkipPackages) {
  Write-Host "[0/5] Ensuring local MCP server packages and LSP tools are installed..."
  if (-not (Test-Path "$mcpRoot\package.json")) {
    '{"name":"claude-mcp-servers","private":true}' | Set-Content -Path "$mcpRoot\package.json" -Encoding UTF8
  }
  npm install --prefix $mcpRoot --no-audit --no-fund @modelcontextprotocol/server-filesystem @modelcontextprotocol/server-memory @modelcontextprotocol/server-sequential-thinking @upstash/context7-mcp @playwright/mcp
  npm install -g --no-audit --no-fund typescript-language-server typescript pyright
}

if (-not $SkipFreeLLMAPI) {
  Write-Host "[1/5] Updating FreeLLMAPI gateway configuration..."
  Get-Process FreeLLMAPI -ErrorAction SilentlyContinue | ForEach-Object { $_.CloseMainWindow() | Out-Null }
  Start-Sleep -Seconds 2
  Get-Process FreeLLMAPI -ErrorAction SilentlyContinue | Stop-Process -Force
  Start-Sleep -Seconds 1

  foreach ($f in @("freeapi.db", "freeapi.db-wal", "freeapi.db-shm")) {
    $p = Join-Path $freeDir $f
    if (Test-Path $p) { Copy-Item $p "$p.bak.$ts" -Force }
  }

  $routingPath = Join-Path $repoRoot "templates\freellmapi-routing.json"
  @'
import json, sqlite3, sys

db_path, routing_path = sys.argv[1], sys.argv[2]
with open(routing_path, "r", encoding="utf-8") as f:
    cfg = json.load(f)

conn = sqlite3.connect(db_path)
cur = conn.cursor()

for k, v in cfg["settings"].items():
    val = json.dumps(v) if isinstance(v, (dict, list)) else str(v)
    cur.execute("INSERT OR REPLACE INTO settings (key, value) VALUES (?, ?)", (k, val))

for plat in cfg.get("disabledPlatforms", []):
    cur.execute("UPDATE api_keys SET enabled = 0 WHERE platform = ?", (plat,))
    cur.execute("UPDATE models SET enabled = 0 WHERE platform = ?", (plat,))

cur.execute("UPDATE fallback_config SET priority = priority + 200")
cur.execute("UPDATE profile_models SET priority = priority + 200 WHERE profile_id = 1")

# Disable all models first so uncurated/blunt/slow models (including rows without fallback_config) cannot jump ahead at COALESCE(priority, 0)=0
cur.execute("UPDATE models SET enabled = 0")
cur.execute("UPDATE fallback_config SET enabled = 0")
cur.execute("UPDATE profile_models SET enabled = 0 WHERE profile_id = 1")

all_priority = list(cfg.get("geminiPriorityChain", [])) + list(cfg.get("priorityChain", []))
for item in all_priority:
    row = cur.execute("SELECT id FROM models WHERE platform=? AND model_id=? LIMIT 1", (item["platform"], item["model_id"])).fetchone()
    if not row:
        continue
    mdb_id = row[0]
    prio = int(item["priority"])
    cur.execute("UPDATE models SET enabled = 1 WHERE id = ?", (mdb_id,))
    cur.execute("INSERT OR REPLACE INTO fallback_config (model_db_id, priority, enabled, disabled_by_retirement) VALUES (?, ?, 1, 0)", (mdb_id, prio))
    cur.execute("""
        INSERT INTO profile_models (profile_id, model_db_id, priority, enabled, disabled_by_retirement)
        VALUES (1, ?, ?, 1, 0)
        ON CONFLICT(profile_id, model_db_id) DO UPDATE SET priority = excluded.priority, enabled = 1, disabled_by_retirement = 0
    """, (mdb_id, prio))

cur.execute("DELETE FROM rate_limit_cooldowns")
conn.commit()
conn.close()
print("FreeLLMAPI DB updated cleanly (strictly curated high-intelligence chain + Gemini tiers active).")
'@ | python - $freeDb $routingPath

  if (Test-Path $freeExe) {
    & explorer.exe $freeExe
    Start-Sleep -Seconds 5
  }
}

Write-Host "[2/5] Installing official marketplaces & lean plugins (pruning duplicate/hook-heavy packs)..."
$ErrorActionPreference = "Continue"
claude plugin marketplace add anthropics/knowledge-work-plugins | Out-Null
claude plugin marketplace add anthropics/skills | Out-Null
$settingsTplObj = Get-Content -Raw (Join-Path $repoRoot "templates\claude-settings.template.json") | ConvertFrom-Json
foreach ($pluginId in $settingsTplObj.enabledPlugins.PSObject.Properties.Name) {
  claude plugin install $pluginId | Out-Null
}
foreach ($pruneId in @("hookify@claude-plugins-official", "ralph-loop@claude-plugins-official", "example-skills@anthropic-agent-skills")) {
  claude plugin uninstall $pruneId | Out-Null
}
$ErrorActionPreference = "Stop"

Write-Host "[3/5] Updating Claude Code CLI (~/.claude/settings.json & ~/.claude.json)..."
$settingsPath = Join-Path $env:USERPROFILE ".claude\settings.json"
$claudeJsonPath = Join-Path $env:USERPROFILE ".claude.json"
$settingsTpl = Join-Path $repoRoot "templates\claude-settings.template.json"
$desktopTpl = Join-Path $repoRoot "templates\claude-desktop-config.template.json"
$bridgePath = Join-Path $repoRoot "scripts\freellmapi-mcp-bridge.mjs"
$githubBridgePath = Join-Path $repoRoot "scripts\github-mcp-bridge.mjs"
$projectMemPath = Join-Path $repoRoot "scripts\project-memory-mcp.mjs"
$projectHookPath = Join-Path $repoRoot "scripts\project-context-hook.mjs"
$statusScriptPath = Join-Path $repoRoot "scripts\freellmapi-statusline.mjs"
$nmDir = Join-Path $mcpRoot "node_modules"
$memoryFile = Join-Path $env:USERPROFILE ".claude\mcp-memory.jsonl"

if (Test-Path $settingsPath) { Copy-Item $settingsPath "$settingsPath.bak.$ts" -Force }
if (Test-Path $claudeJsonPath) { Copy-Item $claudeJsonPath "$claudeJsonPath.bak.$ts" -Force }

@'
import json, sqlite3, sys, os

db_path, tpl_path, dtpl_path, settings_path, cj_path, bridge_path, nm_dir, proj_dir, claude_files, mem_file, status_script, gh_bridge, proj_mem, proj_hook, perm_mode, skip_free = sys.argv[1:17]
token = None
if skip_free != "1" and os.path.exists(db_path):
    conn = sqlite3.connect(db_path)
    row = conn.execute("SELECT value FROM settings WHERE key='unified_api_key'").fetchone()
    conn.close()
    if row:
        token = row[0]

with open(tpl_path, "r", encoding="utf-8") as f:
    raw = (
        f.read()
        .replace("${STATUSLINE_SCRIPT_PATH}", status_script.replace("\\", "\\\\"))
        .replace("${PROJECT_HOOK_SCRIPT_PATH}", proj_hook.replace("\\", "\\\\"))
    )
if token:
    raw = raw.replace("${FREELLMAPI_API_KEY}", token)
settings_obj = json.loads(raw)
if not token:
    settings_obj.get("env", {}).pop("ANTHROPIC_API_KEY", None)
    settings_obj.get("env", {}).pop("ANTHROPIC_AUTH_TOKEN", None)
settings_obj.setdefault("permissions", {})["defaultMode"] = perm_mode
if perm_mode != "bypassPermissions":
    settings_obj["skipDangerousModePermissionPrompt"] = False
os.makedirs(os.path.dirname(settings_path), exist_ok=True)
with open(settings_path, "w", encoding="utf-8") as f:
    json.dump(settings_obj, f, indent=2)

with open(dtpl_path, "r", encoding="utf-8") as f:
    dtpl_raw = (
        f.read()
        .replace("${BRIDGE_SCRIPT_PATH}", bridge_path.replace("\\", "\\\\"))
        .replace("${GITHUB_BRIDGE_SCRIPT_PATH}", gh_bridge.replace("\\", "\\\\"))
        .replace("${PROJECT_MEMORY_SCRIPT_PATH}", proj_mem.replace("\\", "\\\\"))
        .replace("${MCP_SERVERS_DIR}", nm_dir.replace("\\", "\\\\"))
        .replace("${PROJECTS_DIR}", proj_dir.replace("\\", "\\\\"))
        .replace("${CLAUDE_FILES_DIR}", claude_files.replace("\\", "\\\\"))
        .replace("${MEMORY_FILE_PATH}", mem_file.replace("\\", "\\\\"))
    )
dtpl = json.loads(dtpl_raw)

cj = {}
if os.path.exists(cj_path):
    with open(cj_path, "r", encoding="utf-8") as f:
        cj = json.load(f)
cj.setdefault("mcpServers", {})
for name, srv in dtpl["mcpServers"].items():
    if name == "freellmapi":
        if token and skip_free != "1":
            cj["mcpServers"][name] = {
                "type": "http",
                "url": "http://127.0.0.1:31415/mcp",
                "headers": {"Authorization": f"Bearer {token}"}
            }
    else:
        cj["mcpServers"][name] = srv
with open(cj_path, "w", encoding="utf-8") as f:
    json.dump(cj, f, indent=2)
print("Claude Code CLI configs & MCP servers updated.")
'@ | python - $freeDb $settingsTpl $desktopTpl $settingsPath $claudeJsonPath $bridgePath $nmDir $projectsDir $claudeFilesDir $memoryFile $statusScriptPath $githubBridgePath $projectMemPath $projectHookPath $PermissionMode $(if ($SkipFreeLLMAPI) { "1" } else { "0" })

Write-Host "[4/5] Updating Claude Desktop 3P configs, cowork_plugins, and dev settings..."
if ($RestartApps) {
  Get-Process claude -ErrorAction SilentlyContinue | ForEach-Object { $_.CloseMainWindow() | Out-Null }
  Start-Sleep -Seconds 2
  Get-Process claude -ErrorAction SilentlyContinue | Stop-Process -Force
  Start-Sleep -Seconds 1
}
$claude3pDir = Join-Path $env:LOCALAPPDATA "Claude-3p"
$profileTpl = Join-Path $repoRoot "templates\claude-desktop-3p-profile.template.json"

if (Test-Path $claude3pDir) {
  Set-Content -Path (Join-Path $claude3pDir "developer_settings.json") -Value '{"allowDevTools":true}' -Encoding UTF8

  $cfgJsonPath = Join-Path $claude3pDir "config.json"
  if (Test-Path $cfgJsonPath) {
    Copy-Item $cfgJsonPath "$cfgJsonPath.bak.$ts" -Force
  }
  @'
import json, os, sys
cfg_path, sess_root, perm_mode = sys.argv[1:4]
cfg = {}
if os.path.exists(cfg_path):
    with open(cfg_path, "r", encoding="utf-8") as f:
        cfg = json.load(f)
accts = set()
if isinstance(cfg.get("lastKnownAccountUuid"), str) and cfg["lastKnownAccountUuid"].strip():
    accts.add(cfg["lastKnownAccountUuid"].strip())
if os.path.isdir(sess_root):
    for d in os.listdir(sess_root):
        if len(d) >= 32 and "-" in d and os.path.isdir(os.path.join(sess_root, d)):
            accts.add(d)
enable_bypass = (perm_mode == "bypassPermissions")
cfg["bypassPermissionsModeEnabled"] = enable_bypass
opt_in = cfg.setdefault("bypassPermissionsOptInByAccount", {})
gate = cfg.setdefault("bypassPermissionsGateByAccount", {})
for a in accts:
    opt_in[a] = enable_bypass
    gate[a] = enable_bypass
with open(cfg_path, "w", encoding="utf-8") as f:
    json.dump(cfg, f, indent=2)
'@ | python - $cfgJsonPath (Join-Path $claude3pDir "claude-code-sessions") $PermissionMode

  $metaPath = Join-Path $claude3pDir "configLibrary\_meta.json"
  if (Test-Path $metaPath) {
    $appliedId = (Get-Content -Raw $metaPath | ConvertFrom-Json).appliedId
    $profilePath = Join-Path $claude3pDir "configLibrary\$appliedId.json"
    if (Test-Path $profilePath) {
      Copy-Item $profilePath "$profilePath.bak.$ts" -Force
      @'
import json, os, sys
profile_path, tpl_path, wrapper_cmd, perm_mode = sys.argv[1:5]
with open(profile_path, "r", encoding="utf-8") as f:
    cur_prof = json.load(f)
sealed_key = cur_prof.get("inferenceGatewayApiKey")
if not sealed_key:
    raise SystemExit(
        f"Missing DPAPI inferenceGatewayApiKey in {profile_path}. "
        "Open Claude Desktop once in 3P mode and complete the Gateway URL/key setup first."
    )
with open(tpl_path, "r", encoding="utf-8") as f:
    tpl_prof = json.load(f)
tpl_prof["inferenceGatewayApiKey"] = sealed_key
tpl_prof["codeDefaultPermissionMode"] = perm_mode
if perm_mode != "bypassPermissions":
    tpl_prof["allowUncheckedShellCommands"] = False
if not os.path.exists(wrapper_cmd):
    tpl_prof.pop("sessionStatusLine", None)
with open(profile_path, "w", encoding="utf-8") as f:
    json.dump(tpl_prof, f, indent=2)
'@ | python - $profilePath $profileTpl "C:\Program Files\ClaudeStatusLine\claude-quota-statusline.cmd" $PermissionMode
    }
  }

  $desktopCfgPath = Join-Path $claude3pDir "claude_desktop_config.json"
  if (Test-Path $desktopCfgPath) {
    Copy-Item $desktopCfgPath "$desktopCfgPath.bak.$ts" -Force
  }
  @'
import json, os, shutil, sys

cfg_path, tpl_path, bridge_path, nm_dir, proj_dir, claude_files, mem_file, home, claude3p, gh_bridge, proj_mem = sys.argv[1:12]
cur_cfg = {}
if os.path.exists(cfg_path):
    with open(cfg_path, "r", encoding="utf-8") as f:
        cur_cfg = json.load(f)
with open(tpl_path, "r", encoding="utf-8") as f:
    raw = (
        f.read()
        .replace("${BRIDGE_SCRIPT_PATH}", bridge_path.replace("\\", "\\\\"))
        .replace("${GITHUB_BRIDGE_SCRIPT_PATH}", gh_bridge.replace("\\", "\\\\"))
        .replace("${PROJECT_MEMORY_SCRIPT_PATH}", proj_mem.replace("\\", "\\\\"))
        .replace("${MCP_SERVERS_DIR}", nm_dir.replace("\\", "\\\\"))
        .replace("${PROJECTS_DIR}", proj_dir.replace("\\", "\\\\"))
        .replace("${CLAUDE_FILES_DIR}", claude_files.replace("\\", "\\\\"))
        .replace("${MEMORY_FILE_PATH}", mem_file.replace("\\", "\\\\"))
    )
tpl_cfg = json.loads(raw)
cur_cfg["deploymentMode"] = tpl_cfg["deploymentMode"]
cur_cfg["mcpServers"] = tpl_cfg["mcpServers"]
with open(cfg_path, "w", encoding="utf-8") as f:
    json.dump(cur_cfg, f, indent=2)

# Sync marketplaces & plugins into Claude-3p cowork_plugins
src_plugins = os.path.join(home, ".claude", "plugins")
lam_root = os.path.join(claude3p, "local-agent-mode-sessions")
for acct in os.listdir(lam_root):
    acct_dir = os.path.join(lam_root, acct)
    if acct in ("plugin-cache", "skills-plugin") or not os.path.isdir(acct_dir):
        continue
    for org in os.listdir(acct_dir):
        org_dir = os.path.join(acct_dir, org)
        if not os.path.isdir(org_dir):
            continue
        cowork_plugins = os.path.join(org_dir, "cowork_plugins")
        os.makedirs(cowork_plugins, exist_ok=True)
        for sub in ("marketplaces", "cache"):
            s = os.path.join(src_plugins, sub)
            d = os.path.join(cowork_plugins, sub)
            if os.path.exists(s):
                shutil.copytree(s, d, dirs_exist_ok=True, ignore=shutil.ignore_patterns(".git"))
        with open(os.path.join(src_plugins, "known_marketplaces.json"), "r", encoding="utf-8") as f:
            km = json.load(f)
        for mname, mval in km.items():
            mval["installLocation"] = os.path.join(cowork_plugins, "marketplaces", mname)
        with open(os.path.join(cowork_plugins, "known_marketplaces.json"), "w", encoding="utf-8") as f:
            json.dump(km, f, indent=2)
        with open(os.path.join(src_plugins, "installed_plugins.json"), "r", encoding="utf-8") as f:
            ip = json.load(f)
        src_cache = os.path.join(src_plugins, "cache")
        dst_cache = os.path.join(cowork_plugins, "cache")
        for entries in ip.get("plugins", {}).values():
            for entry in entries:
                if isinstance(entry.get("installPath"), str):
                    entry["installPath"] = entry["installPath"].replace(src_cache, dst_cache)
        with open(os.path.join(cowork_plugins, "installed_plugins.json"), "w", encoding="utf-8") as f:
            json.dump(ip, f, indent=2)
        with open(os.path.join(home, ".claude", "settings.json"), "r", encoding="utf-8") as f:
            cli_settings = json.load(f)
        cs_path = os.path.join(org_dir, "cowork_settings.json")
        cs = {}
        if os.path.exists(cs_path):
            with open(cs_path, "r", encoding="utf-8") as f:
                cs = json.load(f)
        cs["enabledPlugins"] = cli_settings.get("enabledPlugins", {})
        with open(cs_path, "w", encoding="utf-8") as f:
            json.dump(cs, f, indent=2)
'@ | python - $desktopCfgPath $desktopTpl $bridgePath $nmDir $projectsDir $claudeFilesDir $memoryFile $env:USERPROFILE $claude3pDir $githubBridgePath $projectMemPath
}

foreach ($pair in @(
  @{ Src = (Join-Path $repoRoot "commands"); Dst = (Join-Path $env:USERPROFILE ".claude\commands") },
  @{ Src = (Join-Path $repoRoot "agents"); Dst = (Join-Path $env:USERPROFILE ".claude\agents") },
  @{ Src = (Join-Path $repoRoot "output-styles"); Dst = (Join-Path $env:USERPROFILE ".claude\output-styles") }
)) {
  if (Test-Path $pair.Src) {
    New-Item -ItemType Directory -Force -Path $pair.Dst | Out-Null
    Get-ChildItem $pair.Src -Filter "*.md" | ForEach-Object {
      Copy-Item $_.FullName (Join-Path $pair.Dst $_.Name) -Force
    }
  }
}

& (Join-Path $PSScriptRoot "register-automation.ps1")

if ($RestartApps) {
  Write-Host "[5/5] Relaunching Claude Desktop (3P)..."
  $appx = Get-AppxPackage -Name "*Claude*" -ErrorAction SilentlyContinue | Select-Object -First 1
  $exeFallback = Join-Path $env:LOCALAPPDATA "Programs\Claude\Claude.exe"
  if ($appx -and $appx.PackageFamilyName) {
    Start-Process "explorer.exe" "shell:AppsFolder\$($appx.PackageFamilyName)!Claude"
  } elseif (Test-Path $exeFallback) {
    Start-Process -FilePath $exeFallback | Out-Null
  } else {
    Start-Process "explorer.exe" "shell:AppsFolder\Claude_pzs8sxrjxfjjc!Claude"
  }
} else {
  Write-Host "[5/5] Done (pass -RestartApps to relaunch Claude Desktop cleanly)."
}
