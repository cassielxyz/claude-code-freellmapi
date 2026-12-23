[CmdletBinding()]
param(
  [switch]$Quiet
)

$ErrorActionPreference = "Stop"
$repoRoot = Split-Path -Parent $PSScriptRoot
$freeDir = Join-Path $env:APPDATA "FreeLLMAPI"
$freeDb = Join-Path $freeDir "freeapi.db"
$freeCfgPath = Join-Path $freeDir "config.json"
$freeExe = Join-Path $env:LOCALAPPDATA "Programs\freellmapi-desktop\FreeLLMAPI.exe"
$routingPath = Join-Path $repoRoot "templates\freellmapi-routing.json"
$statusScriptPath = Join-Path $repoRoot "scripts\freellmapi-statusline.mjs"
$desktopWrapperCmd = "C:\Program Files\ClaudeStatusLine\claude-quota-statusline.cmd"

function Write-Log([string]$Msg) {
  if (-not $Quiet) { Write-Host $Msg }
}

function Test-FreeLLMAPIUp {
  try {
    $tcp = New-Object System.Net.Sockets.TcpClient
    $ar = $tcp.BeginConnect("127.0.0.1", 31415, $null, $null)
    $ok = $ar.AsyncWaitHandle.WaitOne(500, $false)
    if ($ok -and $tcp.Connected) {
      $tcp.EndConnect($ar)
      $tcp.Close()
      return $true
    }
    $tcp.Close()
    return $false
  } catch {
    return $false
  }
}

# 0. Respect Step 0 user intent manifest if present
$setupProfilePath = Join-Path $env:USERPROFILE ".claude\setup-profile.json"
$setupProfile = $null
if (Test-Path $setupProfilePath) {
  try { $setupProfile = Get-Content -Raw $setupProfilePath | ConvertFrom-Json } catch {}
}
$isFreeLLMAPI = (-not $setupProfile) -or (-not $setupProfile.gatewayType) -or ($setupProfile.gatewayType -eq "freellmapi")
$desktopRunning = [bool](Get-Process claude -ErrorAction SilentlyContinue)

# 1. Ensure FreeLLMAPI config suppresses welcome popup on background boot
if ($isFreeLLMAPI -and (Test-Path $freeCfgPath)) {
  try {
    $fc = Get-Content -Raw $freeCfgPath | ConvertFrom-Json
    if (-not $fc.launchDashboardShown) {
      $fc | Add-Member -NotePropertyName "launchDashboardShown" -NotePropertyValue $true -Force
      $fc | ConvertTo-Json -Depth 10 | Set-Content -Path $freeCfgPath -Encoding UTF8
    }
  } catch {}
}

# 2. Ensure FreeLLMAPI DB routing/aliases/MCP/provider exclusions match without unnecessary restarts
if ($isFreeLLMAPI -and (Test-Path $freeDb)) {
  $driftCheck = @'
import json, sqlite3, sys

db_path, routing_path = sys.argv[1], sys.argv[2]
with open(routing_path, "r", encoding="utf-8") as f:
    cfg = json.load(f)

conn = sqlite3.connect(db_path)
cur = conn.cursor()

drifted = []
for k, v in cfg["settings"].items():
    row = cur.execute("SELECT value FROM settings WHERE key=?", (k,)).fetchone()
    if isinstance(v, (dict, list)):
        try:
            cur_val = json.loads(row[0]) if row else None
        except Exception:
            cur_val = None
        if cur_val != v:
            drifted.append(f"setting:{k}")
    else:
        if not row or str(row[0]) != str(v):
            drifted.append(f"setting:{k}")

for plat in cfg.get("disabledPlatforms", []):
    bad_keys = cur.execute("SELECT count(*) FROM api_keys WHERE platform=? AND enabled != 0", (plat,)).fetchone()[0]
    bad_models = cur.execute("SELECT count(*) FROM models WHERE platform=? AND enabled != 0", (plat,)).fetchone()[0]
    if bad_keys > 0 or bad_models > 0:
        drifted.append(f"disabled:{plat}")

for item in cfg.get("priorityChain", []):
    row = cur.execute("SELECT id, enabled FROM models WHERE platform=? AND model_id=? LIMIT 1", (item["platform"], item["model_id"])).fetchone()
    if not row:
        continue
    mdb_id, m_en = row
    fc = cur.execute("SELECT priority, enabled FROM fallback_config WHERE model_db_id=?", (mdb_id,)).fetchone()
    pm = cur.execute("SELECT priority, enabled FROM profile_models WHERE profile_id=1 AND model_db_id=?", (mdb_id,)).fetchone()
    prio = int(item["priority"])
    if m_en != 1 or not fc or fc[0] != prio or fc[1] != 1 or not pm or pm[0] != prio or pm[1] != 1:
        drifted.append(f"prio:{item['platform']}/{item['model_id']}")
        break

blunt_on = cur.execute("""
    SELECT count(*) FROM models WHERE enabled = 1 AND NOT EXISTS (
        SELECT 1 FROM fallback_config fc WHERE fc.model_db_id = models.id AND fc.enabled = 1 AND fc.priority <= 30
    )
""").fetchone()[0]
if blunt_on > 0:
    drifted.append(f"uncurated_models:{blunt_on}")

conn.close()
print("DRIFT:" + ",".join(drifted) if drifted else "CLEAN")
'@ | python - $freeDb $routingPath

  if ($driftCheck -and $driftCheck.StartsWith("DRIFT:")) {
    Write-Log "[ensure] FreeLLMAPI DB drifted ($driftCheck); repairing cleanly..."
    & (Join-Path $PSScriptRoot "configure-claude.ps1") -SkipPackages
  }
}

# 3. Ensure FreeLLMAPI.exe is running in background tray
if ($isFreeLLMAPI -and -not (Test-FreeLLMAPIUp)) {
  if (Test-Path $freeExe) {
    Write-Log "[ensure] Starting FreeLLMAPI in background..."
    Start-Process -FilePath $freeExe -WindowStyle Minimized | Out-Null
    for ($i = 0; $i -lt 20; $i++) {
      if (Test-FreeLLMAPIUp) { break }
      Start-Sleep -Milliseconds 500
    }
  }
}

$desktopRunningFlag = if ($desktopRunning) { "1" } else { "0" }
# 4. Non-destructive drift-check and self-heal for CLI + Claude Desktop 3P
@'
import json, os, shutil, sqlite3, sys

repo_root, free_db, status_script, wrapper_cmd, desktop_running_flag = sys.argv[1:6]
desktop_running = (desktop_running_flag == "1")
home = os.environ.get("USERPROFILE") or os.path.expanduser("~")
local_app = os.environ.get("LOCALAPPDATA") or os.path.join(home, "AppData", "Local")
claude_dir = os.path.join(home, ".claude")
mcp_nm = os.path.join(claude_dir, "mcp-servers", "node_modules")
claude_files = os.path.join(home, "Claude")
setup_prof_path = os.path.join(claude_dir, "setup-profile.json")
default_gh_dir = os.path.join(home, "Documents", "github projects")
proj_dir = default_gh_dir if os.path.isdir(default_gh_dir) else home
mem_file = os.path.join(claude_dir, "mcp-memory.jsonl")
bridge_path = os.path.join(repo_root, "scripts", "freellmapi-mcp-bridge.mjs")
gh_bridge_path = os.path.join(repo_root, "scripts", "github-mcp-bridge.mjs")
proj_mem_path = os.path.join(repo_root, "scripts", "project-memory-mcp.mjs")
proj_hook_path = os.path.join(repo_root, "scripts", "project-context-hook.mjs")

def load_json(path, default=None):
    try:
        with open(path, "r", encoding="utf-8") as f:
            return json.load(f)
    except Exception:
        return default

def write_if_changed(path, obj):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    new_txt = json.dumps(obj, indent=2) + "\n"
    try:
        with open(path, "r", encoding="utf-8") as f:
            if f.read() == new_txt:
                return False
    except Exception:
        pass
    tmp = f"{path}.tmp.{os.getpid()}"
    with open(tmp, "w", encoding="utf-8") as f:
        f.write(new_txt)
    os.replace(tmp, path)
    return True

setup_prof = load_json(setup_prof_path, {})
if not isinstance(setup_prof, dict):
    setup_prof = {}
gateway_type = setup_prof.get("gatewayType") or "freellmapi"
desired_perm_mode = setup_prof.get("permissionMode") or "bypassPermissions"
if isinstance(setup_prof.get("projectsDir"), str) and setup_prof["projectsDir"].strip():
    proj_dir = setup_prof["projectsDir"].strip()
os.makedirs(proj_dir, exist_ok=True)
os.makedirs(claude_files, exist_ok=True)

def expand_tpl(path):
    with open(path, "r", encoding="utf-8") as f:
        raw = f.read()
    raw = (
        raw.replace("${BRIDGE_SCRIPT_PATH}", bridge_path.replace("\\", "\\\\"))
           .replace("${GITHUB_BRIDGE_SCRIPT_PATH}", gh_bridge_path.replace("\\", "\\\\"))
           .replace("${PROJECT_MEMORY_SCRIPT_PATH}", proj_mem_path.replace("\\", "\\\\"))
           .replace("${PROJECT_HOOK_SCRIPT_PATH}", proj_hook_path.replace("\\", "\\\\"))
           .replace("${MCP_SERVERS_DIR}", mcp_nm.replace("\\", "\\\\"))
           .replace("${PROJECTS_DIR}", proj_dir.replace("\\", "\\\\"))
           .replace("${CLAUDE_FILES_DIR}", claude_files.replace("\\", "\\\\"))
           .replace("${MEMORY_FILE_PATH}", mem_file.replace("\\", "\\\\"))
           .replace("${STATUSLINE_SCRIPT_PATH}", status_script.replace("\\", "\\\\"))
    )
    return raw

# Fetch FreeLLMAPI token only when using FreeLLMAPI gateway
token = None
if gateway_type == "freellmapi" and os.path.exists(free_db):
    conn = sqlite3.connect(free_db)
    row = conn.execute("SELECT value FROM settings WHERE key='unified_api_key'").fetchone()
    conn.close()
    if row:
        token = row[0]

# A. CLI ~/.claude/settings.json
settings_path = os.path.join(claude_dir, "settings.json")
tpl_settings_raw = expand_tpl(os.path.join(repo_root, "templates", "claude-settings.template.json"))
if token:
    tpl_settings_raw = tpl_settings_raw.replace("${FREELLMAPI_API_KEY}", token)
tpl_settings = json.loads(tpl_settings_raw)
tpl_settings.setdefault("permissions", {})["defaultMode"] = desired_perm_mode
if desired_perm_mode != "bypassPermissions":
    tpl_settings["skipDangerousModePermissionPrompt"] = False
cur_settings = load_json(settings_path, {})
if not isinstance(cur_settings, dict):
    cur_settings = {}
changed_settings = False
cur_env = cur_settings.setdefault("env", {})
for k, v in tpl_settings.get("env", {}).items():
    if k in ("ANTHROPIC_API_KEY", "ANTHROPIC_AUTH_TOKEN") and not token:
        continue
    if gateway_type != "freellmapi" and k in ("ANTHROPIC_BASE_URL", "ANTHROPIC_API_KEY", "ANTHROPIC_AUTH_TOKEN", "ANTHROPIC_MODEL", "ANTHROPIC_DEFAULT_OPUS_MODEL", "ANTHROPIC_DEFAULT_SONNET_MODEL", "ANTHROPIC_DEFAULT_HAIKU_MODEL", "CLAUDE_CODE_SUBAGENT_MODEL", "CLAUDE_CODE_ENABLE_GATEWAY_MODEL_DISCOVERY"):
        continue
    if cur_env.get(k) != v:
        cur_env[k] = v
        changed_settings = True
sync_keys = ["alwaysThinkingEnabled", "skipDangerousModePermissionPrompt", "respectGitignore", "enableAllProjectMcpServers", "showClearContextOnPlanAccept", "promptSuggestionEnabled", "awaySummaryEnabled", "skipWebFetchPreflight", "skillListingBudgetFraction", "skillListingMaxDescChars", "bashOutputMaxChars", "cleanupPeriodDays", "permissions", "extraKnownMarketplaces", "autoMemoryEnabled", "autoDreamEnabled", "teammateMode", "fileCheckpointingEnabled", "todoFeatureEnabled", "showTurnDuration", "terminalProgressBarEnabled", "hooks", "theme"]
if gateway_type == "freellmapi":
    sync_keys.extend(["model", "modelSettings", "statusLine"])
for k in sync_keys:
    if k in tpl_settings and cur_settings.get(k) != tpl_settings[k]:
        cur_settings[k] = tpl_settings[k]
        changed_settings = True
ep = cur_settings.setdefault("enabledPlugins", {})
blocked_hook_plugins = {
    "superpowers@claude-plugins-official",
    "security-guidance@claude-plugins-official",
    "explanatory-output-style@claude-plugins-official",
    "remember@claude-plugins-official",
    "hookify@claude-plugins-official",
    "ralph-loop@claude-plugins-official",
    "example-skills@anthropic-agent-skills",
}
for bp in list(ep.keys()):
    if bp in blocked_hook_plugins:
        del ep[bp]
        changed_settings = True
for p_id, p_val in tpl_settings.get("enabledPlugins", {}).items():
    if ep.get(p_id) != p_val:
        ep[p_id] = p_val
        changed_settings = True
if changed_settings:
    write_if_changed(settings_path, cur_settings)

# B. CLI ~/.claude.json MCP servers
cj_path = os.path.join(home, ".claude.json")
dtpl = json.loads(expand_tpl(os.path.join(repo_root, "templates", "claude-desktop-config.template.json")))
cj = load_json(cj_path, {})
if not isinstance(cj, dict):
    cj = {}
cj_mcps = cj.setdefault("mcpServers", {})
cj_changed = False
for name, srv in dtpl.get("mcpServers", {}).items():
    desired = (
        {"type": "http", "url": "http://127.0.0.1:31415/mcp", "headers": {"Authorization": f"Bearer {token}"}}
        if name == "freellmapi" and token
        else srv
    )
    if name == "freellmapi" and not token:
        continue
    if cj_mcps.get(name) != desired:
        cj_mcps[name] = desired
        cj_changed = True
if cj_changed:
    write_if_changed(cj_path, cj)

# C. Claude Desktop 3P (~AppData\Local\Claude-3p)
claude3p = os.path.join(local_app, "Claude-3p")
if os.path.isdir(claude3p):
    # C0. Sync Turbo / Bypass permissions cleanly only when Desktop isn't holding config.json in memory
    if not desktop_running:
        cfg_path = os.path.join(claude3p, "config.json")
        cur_cfg = load_json(cfg_path, {})
        if isinstance(cur_cfg, dict):
            accts = set()
            if isinstance(cur_cfg.get("lastKnownAccountUuid"), str) and cur_cfg["lastKnownAccountUuid"].strip():
                accts.add(cur_cfg["lastKnownAccountUuid"].strip())
            sess_root = os.path.join(claude3p, "claude-code-sessions")
            if os.path.isdir(sess_root):
                for d in os.listdir(sess_root):
                    if len(d) >= 32 and "-" in d and os.path.isdir(os.path.join(sess_root, d)):
                        accts.add(d)
            enable_bypass = (desired_perm_mode == "bypassPermissions")
            cfg_changed = False
            if cur_cfg.get("bypassPermissionsModeEnabled") is not enable_bypass:
                cur_cfg["bypassPermissionsModeEnabled"] = enable_bypass
                cfg_changed = True
            opt_in = cur_cfg.setdefault("bypassPermissionsOptInByAccount", {})
            gate = cur_cfg.setdefault("bypassPermissionsGateByAccount", {})
            for a in accts:
                if opt_in.get(a) is not enable_bypass:
                    opt_in[a] = enable_bypass
                    cfg_changed = True
                if gate.get(a) is not enable_bypass:
                    gate[a] = enable_bypass
                    cfg_changed = True
            if cfg_changed:
                write_if_changed(cfg_path, cur_cfg)

    # C1. Always keep DevTools enabled
    dev_path = os.path.join(claude3p, "developer_settings.json")
    cur_dev = load_json(dev_path, {})
    if not isinstance(cur_dev, dict):
        cur_dev = {}
    if cur_dev.get("allowDevTools") is not True:
        cur_dev["allowDevTools"] = True
        write_if_changed(dev_path, cur_dev)

    # C2. configLibrary applied profile
    meta = load_json(os.path.join(claude3p, "configLibrary", "_meta.json"), {})
    applied_id = meta.get("appliedId") if isinstance(meta, dict) else None
    if applied_id:
        prof_path = os.path.join(claude3p, "configLibrary", f"{applied_id}.json")
        cur_prof = load_json(prof_path)
        tpl_prof = load_json(os.path.join(repo_root, "templates", "claude-desktop-3p-profile.template.json"), {})
        if isinstance(cur_prof, dict) and isinstance(tpl_prof, dict):
            prof_changed = False
            if "coworkTabEnabled" in cur_prof:
                del cur_prof["coworkTabEnabled"]
                prof_changed = True
            for k, v in tpl_prof.items():
                if k == "inferenceGatewayApiKey":
                    continue
                if gateway_type != "freellmapi" and k == "inferenceGatewayBaseUrl":
                    continue
                if k == "codeDefaultPermissionMode":
                    v = desired_perm_mode
                elif k == "allowUncheckedShellCommands":
                    v = (desired_perm_mode == "bypassPermissions")
                elif k == "sessionStatusLine":
                    if gateway_type == "freellmapi" and os.path.exists(wrapper_cmd):
                        desired_sl = {"command": wrapper_cmd}
                        if cur_prof.get("sessionStatusLine") != desired_sl:
                            cur_prof["sessionStatusLine"] = desired_sl
                            prof_changed = True
                    elif "sessionStatusLine" in cur_prof:
                        del cur_prof["sessionStatusLine"]
                        prof_changed = True
                    continue
                if cur_prof.get(k) != v:
                    cur_prof[k] = v
                    prof_changed = True
            if prof_changed:
                write_if_changed(prof_path, cur_prof)

    # C3. claude_desktop_config.json (preserve user preferences)
    dcfg_path = os.path.join(claude3p, "claude_desktop_config.json")
    cur_dcfg = load_json(dcfg_path, {})
    if not isinstance(cur_dcfg, dict):
        cur_dcfg = {}
    dcfg_changed = False
    if cur_dcfg.get("deploymentMode") != "3p":
        cur_dcfg["deploymentMode"] = "3p"
        dcfg_changed = True
    d_mcps = cur_dcfg.setdefault("mcpServers", {})
    for name, srv in dtpl.get("mcpServers", {}).items():
        if d_mcps.get(name) != srv:
            d_mcps[name] = srv
            dcfg_changed = True
    if dcfg_changed:
        write_if_changed(dcfg_path, cur_dcfg)

    # C4. cowork_plugins & cowork_settings.json across all org dirs
    src_plugins = os.path.join(claude_dir, "plugins")
    lam_root = os.path.join(claude3p, "local-agent-mode-sessions")
    if os.path.isdir(src_plugins) and os.path.isdir(lam_root):
        src_km = load_json(os.path.join(src_plugins, "known_marketplaces.json"), {})
        src_ip = load_json(os.path.join(src_plugins, "installed_plugins.json"), {})
        src_cache = os.path.join(src_plugins, "cache")
        for acct in os.listdir(lam_root):
            acct_dir = os.path.join(lam_root, acct)
            if acct in ("plugin-cache", "skills-plugin") or not os.path.isdir(acct_dir):
                continue
            for org in os.listdir(acct_dir):
                org_dir = os.path.join(acct_dir, org)
                if not os.path.isdir(org_dir):
                    continue
                cw_plugins = os.path.join(org_dir, "cowork_plugins")
                os.makedirs(cw_plugins, exist_ok=True)
                dst_cache = os.path.join(cw_plugins, "cache")
                need_cache_sync = False
                if isinstance(src_ip, dict):
                    for entries in src_ip.get("plugins", {}).values():
                        for entry in entries:
                            ip_p = entry.get("installPath")
                            if isinstance(ip_p, str) and not os.path.exists(ip_p.replace(src_cache, dst_cache)):
                                need_cache_sync = True
                                break
                        if need_cache_sync:
                            break
                for sub in ("marketplaces", "cache"):
                    s_dir = os.path.join(src_plugins, sub)
                    d_dir = os.path.join(cw_plugins, sub)
                    if os.path.isdir(s_dir) and (
                        not os.path.isdir(d_dir)
                        or len(os.listdir(d_dir)) < len(os.listdir(s_dir))
                        or (sub == "cache" and need_cache_sync)
                    ):
                        shutil.copytree(s_dir, d_dir, dirs_exist_ok=True, ignore=shutil.ignore_patterns(".git"))
                if isinstance(src_km, dict):
                    km_copy = json.loads(json.dumps(src_km))
                    for mname, mval in km_copy.items():
                        mval["installLocation"] = os.path.join(cw_plugins, "marketplaces", mname)
                    write_if_changed(os.path.join(cw_plugins, "known_marketplaces.json"), km_copy)
                if isinstance(src_ip, dict):
                    ip_copy = json.loads(json.dumps(src_ip))
                    if isinstance(ip_copy.get("plugins"), dict):
                        for bp in blocked_hook_plugins:
                            ip_copy["plugins"].pop(bp, None)
                    dst_cache = os.path.join(cw_plugins, "cache")
                    for entries in ip_copy.get("plugins", {}).values():
                        for entry in entries:
                            if isinstance(entry.get("installPath"), str):
                                entry["installPath"] = entry["installPath"].replace(src_cache, dst_cache)
                    write_if_changed(os.path.join(cw_plugins, "installed_plugins.json"), ip_copy)
                cs_path = os.path.join(org_dir, "cowork_settings.json")
                cs = load_json(cs_path, {})
                if not isinstance(cs, dict):
                    cs = {}
                cs_ep = cs.setdefault("enabledPlugins", {})
                cs_changed = False
                for bp in list(cs_ep.keys()):
                    if bp in blocked_hook_plugins:
                        del cs_ep[bp]
                        cs_changed = True
                for p_id, p_val in tpl_settings.get("enabledPlugins", {}).items():
                    if cs_ep.get(p_id) != p_val:
                        cs_ep[p_id] = p_val
                        cs_changed = True
                if cs_changed:
                    write_if_changed(cs_path, cs)

# D. Sync global CLAUDE.md and custom auto-setup skill cleanly
global_md_src = os.path.join(repo_root, "templates", "global-claude.template.md")
global_md_dst = os.path.join(claude_dir, "CLAUDE.md")
if os.path.isfile(global_md_src):
    with open(global_md_src, "r", encoding="utf-8") as f:
        new_md = f.read()
    cur_md = None
    if os.path.isfile(global_md_dst):
        with open(global_md_dst, "r", encoding="utf-8") as f:
            cur_md = f.read()
    if cur_md != new_md:
        with open(global_md_dst, "w", encoding="utf-8") as f:
            f.write(new_md)

skills_root = os.path.join(repo_root, "skills")
if os.path.isdir(skills_root):
    sp_root = os.path.join(claude3p, "local-agent-mode-sessions", "skills-plugin")
    for skill_name in os.listdir(skills_root):
        s_src = os.path.join(skills_root, skill_name)
        if not os.path.isdir(s_src):
            continue
        s_dst = os.path.join(claude_dir, "skills", skill_name)
        os.makedirs(os.path.dirname(s_dst), exist_ok=True)
        shutil.copytree(s_src, s_dst, dirs_exist_ok=True)
        if os.path.isdir(sp_root):
            for acct_id in os.listdir(sp_root):
                acct_sp = os.path.join(sp_root, acct_id)
                if not os.path.isdir(acct_sp):
                    continue
                for org_dir in os.listdir(acct_sp):
                    sp_skills = os.path.join(acct_sp, org_dir, "skills")
                    if os.path.isdir(sp_skills):
                        shutil.copytree(s_src, os.path.join(sp_skills, skill_name), dirs_exist_ok=True)

# E. Sync custom slash commands, specialist subagents, and output styles
for folder_name in ("commands", "agents", "output-styles"):
    src_dir = os.path.join(repo_root, folder_name)
    dst_dir = os.path.join(claude_dir, folder_name)
    if os.path.isdir(src_dir):
        os.makedirs(dst_dir, exist_ok=True)
        for fname in os.listdir(src_dir):
            if not fname.endswith(".md"):
                continue
            sp = os.path.join(src_dir, fname)
            dp = os.path.join(dst_dir, fname)
            try:
                with open(sp, "r", encoding="utf-8") as f:
                    s_txt = f.read()
                d_txt = None
                if os.path.isfile(dp):
                    with open(dp, "r", encoding="utf-8") as f:
                        d_txt = f.read()
                if s_txt != d_txt:
                    with open(dp, "w", encoding="utf-8") as f:
                        f.write(s_txt)
            except Exception:
                shutil.copy2(sp, dp)
'@ | python - $repoRoot $freeDb $statusScriptPath $desktopWrapperCmd $desktopRunningFlag

Write-Log "[ensure] Claude + FreeLLMAPI stack verified and synchronized."
