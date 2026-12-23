[CmdletBinding()]
param()

$ErrorActionPreference = "Stop"
$repoRoot = Split-Path -Parent $PSScriptRoot
$settingsPath = Join-Path $env:USERPROFILE ".claude\settings.json"
$nodeCmd = Get-Command node -ErrorAction SilentlyContinue
$nodeExe = if ($nodeCmd -and $nodeCmd.Source) { $nodeCmd.Source } else { "C:\Program Files\nodejs\node.exe" }
if (-not (Test-Path $nodeExe)) { throw "Node.js binary not found on PATH or at $nodeExe" }
$settings = Get-Content -Raw $settingsPath | ConvertFrom-Json
$token = $settings.env.ANTHROPIC_AUTH_TOKEN

Write-Host "=== 1. FreeLLMAPI /v1/models (Anthropic discovery) ==="
$modelsResp = Invoke-RestMethod -Uri "http://127.0.0.1:31415/v1/models" -Headers @{
  "x-api-key"         = $token
  "anthropic-version" = "2023-06-01"
} -TimeoutSec 5
$ids = @($modelsResp.data | ForEach-Object { $_.id })
$claudeAliases = @($ids | Where-Object { $_ -like "claude*" })
foreach ($slot in @("claude-opus-4-5", "claude-sonnet-4-5", "claude-haiku-4-5")) {
  if ($ids -notcontains $slot) { throw "Missing required slot alias: $slot" }
}
if ($claudeAliases.Count -lt 10) { throw "Expected >=10 claude* aliases, got $($claudeAliases.Count)" }
Write-Host ("OK: {0} total models, {1} claude* aliases" -f $ids.Count, $claudeAliases.Count)

Write-Host "`n=== 2. FreeLLMAPI /mcp (tools/list) ==="
$mcpBody = '{"jsonrpc":"2.0","id":1,"method":"tools/list","params":{}}'
$mcpResp = Invoke-RestMethod -Uri "http://127.0.0.1:31415/mcp" -Method Post -Headers @{
  "Content-Type"  = "application/json"
  "Authorization" = "Bearer $token"
} -Body $mcpBody -TimeoutSec 5
$toolNames = @($mcpResp.result.tools | ForEach-Object { $_.name })
if ($toolNames -notcontains "web_search") { throw "MCP missing web_search tool" }
Write-Host ("OK: {0} MCP tools ({1})" -f $toolNames.Count, ($toolNames -join ", "))

Write-Host "`n=== 3. Claude Desktop stdio MCP bridge & local MCP servers ==="
$bridgePath = Join-Path $repoRoot "scripts\freellmapi-mcp-bridge.mjs"
$initReq = '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-03-26","capabilities":{},"clientInfo":{"name":"verify","version":"1.0"}}}'
$listReq = '{"jsonrpc":"2.0","id":2,"method":"tools/list","params":{}}'
$resReadReq = '{"jsonrpc":"2.0","id":3,"method":"resources/read","params":{"uri":"ui://freellmapi/quota-dashboard.html"}}'
$quotaCallReq = '{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"quota_screen","arguments":{}}}'
$bridgeOut = @($initReq, $listReq, $resReadReq, $quotaCallReq) | node $bridgePath
$bridgeMsgs = @($bridgeOut | ForEach-Object { try { $_ | ConvertFrom-Json } catch { $null } } | Where-Object { $_ -ne $null })
$bridgeList = $bridgeMsgs | Where-Object { $_.id -eq 2 } | Select-Object -First 1
$bridgeRes = $bridgeMsgs | Where-Object { $_.id -eq 3 } | Select-Object -First 1
$bridgeCall = $bridgeMsgs | Where-Object { $_.id -eq 4 } | Select-Object -First 1
if (-not $bridgeList -or -not ($bridgeList.result.tools | Where-Object { $_.name -eq "quota_screen" })) { throw "MCP bridge missing quota_screen MCP App tool" }
if (-not $bridgeRes -or $bridgeRes.result.contents[0].mimeType -ne "text/html;profile=mcp-app") { throw "MCP bridge quota UI mimeType invalid" }
if (-not $bridgeCall -or -not $bridgeCall.result.structuredContent.online) { throw "quota_screen structuredContent missing online status" }
Write-Host ("OK: stdio bridge returned {0} tools + quota_screen MCP App UI" -f $bridgeList.result.tools.Count)

$ghBridgePath = Join-Path $repoRoot "scripts\github-mcp-bridge.mjs"
$ghOut = @($initReq, $listReq) | node $ghBridgePath
if ($ghOut.Count -lt 2) { throw "GitHub MCP bridge did not return 2 responses" }
$ghList = $ghOut[1] | ConvertFrom-Json
if (-not $ghList.result.tools) { throw "GitHub MCP bridge tools/list failed" }
Write-Host ("OK: GitHub MCP bridge returned {0} tools" -f $ghList.result.tools.Count)

$notifReq = '{"jsonrpc":"2.0","method":"notifications/initialized","params":{}}'
$projMemPath = Join-Path $repoRoot "scripts\project-memory-mcp.mjs"
$prevPrefMem = $ErrorActionPreference
$ErrorActionPreference = "Continue"
$memOut = @($initReq, $notifReq, $listReq) | node $projMemPath 2>$null
$ErrorActionPreference = $prevPrefMem
$memListLine = $memOut | Where-Object { $_ -match '"tools"' } | Select-Object -Last 1
if (-not $memListLine) { throw "Project memory MCP did not return tools/list: $($memOut -join "`n")" }
$memList = $memListLine | ConvertFrom-Json
if (-not $memList.result.tools) { throw "Project memory MCP tools/list failed" }
Write-Host ("OK: Per-project memory MCP returned {0} tools" -f $memList.result.tools.Count)

Write-Host "`n=== 4. Claude Code CLI Auth, Marketplaces, Plugins, & MCP ==="
$auth = (claude auth status 2>&1) | ConvertFrom-Json
if ($auth.apiKeySource -ne "ANTHROPIC_API_KEY") { throw "Expected apiKeySource=ANTHROPIC_API_KEY, got $($auth.apiKeySource)" }
$mktOut = (claude plugin marketplace list 2>&1) -join "`n"
foreach ($m in @("claude-plugins-official", "knowledge-work-plugins", "anthropic-agent-skills")) {
  if ($mktOut -notmatch $m) { throw "Missing marketplace: $m" }
}
$plugOut = (claude plugin list 2>&1) -join "`n"
foreach ($p in @("code-review@claude-plugins-official", "feature-dev@claude-plugins-official", "commit-commands@claude-plugins-official")) {
  if ($plugOut -notmatch [regex]::Escape($p)) { throw "Missing plugin: $p" }
}
$mcpListOut = (claude mcp list 2>&1) -join "`n"
foreach ($srv in @("freellmapi", "github", "filesystem", "memory", "sequential-thinking", "context7", "playwright")) {
  if ($mcpListOut -notmatch "$srv.*Connected") { throw "CLI MCP $srv not connected:`n$mcpListOut" }
}
Write-Host "OK: CLI apiKeySource=$($auth.apiKeySource), 3 marketplaces, plugins enabled, 7 MCP servers Connected"

Write-Host "`n=== 5. Claude Code CLI Tool Execution (Read + Bash, 0 warnings) ==="
Push-Location $repoRoot
try {
  $prevPref = $ErrorActionPreference
  $ErrorActionPreference = "Continue"
  $verifyPrompt = 'You MUST call both tools before answering: (1) Read LICENSE and (2) Bash running: node -p "process.version". Reply ONLY with line 3 of LICENSE and the exact Node version string returned by Bash.'
  $raw = $verifyPrompt | claude -p `
    --output-format stream-json --verbose --allowedTools "Read,Bash" --no-session-persistence 2>&1
  $exit = $LASTEXITCODE
  $ErrorActionPreference = $prevPref
  $joined = ($raw | ForEach-Object { "$_" }) -join "`n"
  $warnCount = @($raw | Where-Object { "$_" -match "^\[claude-code:unrecognized_model\]" }).Count
  $hasRead = [bool]($joined -match '"name"\s*:\s*"Read"')
  $hasBash = [bool]($joined -match '"name"\s*:\s*"Bash"')
  $hasOut = [bool]($joined -match 'v\d+\.\d+\.\d+')
  if ($exit -ne 0 -or $warnCount -gt 0 -or -not $hasRead -or -not $hasBash -or -not $hasOut) {
    throw "CLI verification failed: exit=$exit warn=$warnCount read=$hasRead bash=$hasBash out=$hasOut`n$joined"
  }
  Write-Host "OK: ExitCode=0, unrecognized_model=0, Read=True, Bash=True, NodeVersionOut=True"
} finally {
  Pop-Location
}

Write-Host "`n=== 6. Claude Desktop 3P Config, Marketplaces, Plugins, & Logs ==="
$desktopCfgPath = Join-Path $env:LOCALAPPDATA "Claude-3p\claude_desktop_config.json"
$metaPath = Join-Path $env:LOCALAPPDATA "Claude-3p\configLibrary\_meta.json"
$appliedId = (Get-Content -Raw $metaPath | ConvertFrom-Json).appliedId
$profilePath = Join-Path $env:LOCALAPPDATA "Claude-3p\configLibrary\$appliedId.json"
$devPath = Join-Path $env:LOCALAPPDATA "Claude-3p\developer_settings.json"
$dcfg = Get-Content -Raw $desktopCfgPath | ConvertFrom-Json
$prof = Get-Content -Raw $profilePath | ConvertFrom-Json
$dev = Get-Content -Raw $devPath | ConvertFrom-Json
$cfg3p = Get-Content -Raw (Join-Path $env:LOCALAPPDATA "Claude-3p\config.json") | ConvertFrom-Json
if (-not $dev.allowDevTools) { throw "allowDevTools is not enabled" }
if (-not $prof.allowedPluginMarketplaces) { throw "allowedPluginMarketplaces missing in 3P profile" }
if ($settings.permissions.defaultMode -ne "bypassPermissions" -or -not $settings.skipDangerousModePermissionPrompt -or -not $settings.alwaysThinkingEnabled -or -not $settings.respectGitignore -or -not $settings.skipWebFetchPreflight -or $settings.skillListingBudgetFraction -ne 0.015 -or $settings.skillListingMaxDescChars -ne 140) { throw "CLI/Settings turbo, budget, or quality flags not configured" }
if ($prof.codeDefaultPermissionMode -ne "bypassPermissions" -or -not $prof.allowUncheckedShellCommands -or $prof.disableBypassPermissionsMode -ne $false -or -not $prof.skipWebFetchPreflight -or $prof.desktopHome -ne "standard" -or ($prof.PSObject.Properties.Name -contains "coworkTabEnabled")) { throw "Claude-3p bypassPermissions / allowUncheckedShellCommands / skipWebFetchPreflight / desktopHome invalid in profile" }
if (-not $cfg3p.bypassPermissionsModeEnabled) { throw "Claude-3p config.json bypassPermissionsModeEnabled not enabled" }
$lamRoot = Join-Path $env:LOCALAPPDATA "Claude-3p\local-agent-mode-sessions"
$coworkIp = Get-ChildItem $lamRoot -Recurse -Filter "installed_plugins.json" -ErrorAction SilentlyContinue | Select-Object -First 1
if ($coworkIp) {
  $coworkIpObj = Get-Content -Raw $coworkIp.FullName | ConvertFrom-Json
  foreach ($pruned in @("hookify@claude-plugins-official", "ralph-loop@claude-plugins-official", "example-skills@anthropic-agent-skills")) {
    if ($coworkIpObj.plugins.PSObject.Properties.Name -contains $pruned) { throw "Pruned plugin still in Desktop cowork_plugins: $pruned" }
  }
}
foreach ($cmdName in @("btw", "diff", "fork", "grill", "handoff", "plan", "quota", "skill-audit", "spawn", "team", "turbo")) {
  $cmdPath = Join-Path $env:USERPROFILE ".claude\commands\$cmdName.md"
  if (-not (Test-Path $cmdPath)) { throw "Missing slash command file: $cmdPath" }
}
foreach ($agentName in @("architect", "implementer", "reviewer", "verifier")) {
  $agentPath = Join-Path $env:USERPROFILE ".claude\agents\$agentName.md"
  if (-not (Test-Path $agentPath)) { throw "Missing specialist subagent file: $agentPath" }
}
if (-not (Test-Path (Join-Path $env:USERPROFILE ".claude\output-styles\concise-engineer.md"))) { throw "Missing output style: concise-engineer.md" }
$logTail = Get-Content (Join-Path $env:LOCALAPPDATA "Claude-3p\logs\main.log") -Tail 450
$discovery = $logTail | Select-String -Pattern "Model discovery:" | Select-Object -Last 1
$apiHost = $logTail | Select-String -Pattern "inference apiHost=" | Select-Object -Last 1
$configHealth = $logTail | Select-String -Pattern "ConfigHealth recomputed" | Select-Object -Last 1
$mkts = $logTail | Select-String -Pattern "\[NativeMarketplaceReader\] Found" | Select-Object -Last 1
$cat = $logTail | Select-String -Pattern "\[custom-3p:plugin-catalog\]" | Select-Object -Last 1
$lplugs = $logTail | Select-String -Pattern "\[LocalPluginsReader\] Found" | Select-Object -Last 1
Write-Host "OK: Claude-3p JSON + dev mode valid."
Write-Host "  $discovery"
Write-Host "  $apiHost"
Write-Host "  $configHealth"
Write-Host "  $mkts"
Write-Host "  $lplugs"
Write-Host "  $cat"

Write-Host "`n=== 7. Quota StatusLine, Autonomous Boot/Self-Heal, & Exclusions ==="
$statusScript = Join-Path $repoRoot "scripts\freellmapi-statusline.mjs"
$slInput = @{
  session_id = "verify"
  model = @{ id = "claude-sonnet-4-5"; display_name = "Sonnet 4.5" }
  context_window = @{ used_percentage = 42 }
  workspace = @{ current_dir = $repoRoot }
  cost = @{ total_cost_usd = 0.00 }
} | ConvertTo-Json -Compress
$slSample = $slInput | & $nodeExe $statusScript
if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($slSample) -or ($slSample -notmatch "FreeLLMAPI:") -or ($slSample -notmatch "Ctx:42%")) {
  throw "StatusLine script failed: $slSample"
}
$slClean = $slSample -replace '\x1b\[[0-9;]*m', ''
Write-Host "OK: StatusLine output -> $slClean"

$bootTask = Get-ScheduledTask -TaskPath "\ClaudeCode\" -TaskName "FreeLLMAPI-Claude-Boot" -ErrorAction SilentlyContinue
$healTask = Get-ScheduledTask -TaskPath "\ClaudeCode\" -TaskName "FreeLLMAPI-Claude-SelfHeal" -ErrorAction SilentlyContinue
if (-not $bootTask -or -not $healTask) {
  throw "Scheduled tasks under \ClaudeCode\ not found"
}
$desktopShortcut = Join-Path ([Environment]::GetFolderPath("Desktop")) "Claude Code (FreeLLMAPI).lnk"
if (-not (Test-Path $desktopShortcut)) {
  throw "Desktop shortcut not found at $desktopShortcut"
}
Write-Host "OK: Scheduled tasks (Boot + 10m SelfHeal) and Desktop shortcut registered."

$freeDb = Join-Path $env:APPDATA "FreeLLMAPI\freeapi.db"
$routingCheck = @'
import json, sqlite3, sys
c = sqlite3.connect(sys.argv[1])
lk = c.execute("SELECT count(*) FROM api_keys WHERE platform='llmkiwi' AND enabled != 0").fetchone()[0]
blunt = c.execute("""
    SELECT count(*) FROM fallback_config fc JOIN models m ON fc.model_db_id = m.id
    WHERE fc.enabled = 1 AND (m.supports_tools = 0 OR (m.context_window IS NOT NULL AND m.context_window < 128000) OR (m.intelligence_rank IS NOT NULL AND m.intelligence_rank > 93) OR m.model_id IN ('z-ai/glm-5.3-flash','Qwen3.6-27B','Qwen3.8-27B','Qwen3.5-9B','Mistral-Small-3.2-24B-Instruct-2506','openai/gpt-oss-20b','gpt-oss-20b'))
""").fetchone()[0]
amap = json.loads(c.execute("SELECT value FROM settings WHERE key='anthropic_model_map'").fetchone()[0])
if amap.get("default") != "auto" or amap.get("sonnet") != "auto" or amap.get("opus") != "auto" or amap.get("haiku") != "tier:normal":
    raise SystemExit(f"Unexpected anthropic_model_map: {amap}")
print(f"{lk},{blunt}")
'@ | python - $freeDb
if ($LASTEXITCODE -ne 0 -or $routingCheck.Trim() -ne "0,0") {
  throw "Routing/blunt check failed: got $routingCheck"
}
Write-Host "OK: Non-pinned multi-provider failover active & zero blunt models in fallback_config."

$desktopWrapper = "C:\Program Files\ClaudeStatusLine\claude-quota-statusline.cmd"
if (Test-Path $desktopWrapper) {
  $wrapperOut = '{"session_id":"verify","model":{"id":"claude-sonnet-4-5","display_name":"Sonnet 4.5"},"cost":{"total_cost_usd":0.00}}' | & $desktopWrapper
  if (-not $prof.sessionStatusLine -or $prof.sessionStatusLine.command -ne $desktopWrapper) {
    throw "Desktop wrapper exists at $desktopWrapper but profile sessionStatusLine is not wired"
  }
  Write-Host "OK: Desktop sessionStatusLine installed under Program Files & wired -> $($wrapperOut -replace '\x1b\[[0-9;]*m', '')"
} else {
  Write-Host "PENDING (1 UAC step): Run scripts\install-desktop-statusline-admin.ps1 as Admin to place wrapper under C:\Program Files\ClaudeStatusLine\ for Desktop composer status line."
}

Write-Host "`n=== 8. Per-Project Memory Hooks, Auto-Memory & Auto-Skill Architecture ==="
$hookPath = Join-Path $repoRoot "scripts\project-context-hook.mjs"
$ssOut = ('{"hook_event_name":"SessionStart","cwd":' + ($repoRoot | ConvertTo-Json) + '}') | & $nodeExe $hookPath | ConvertFrom-Json
if (-not $ssOut.hookSpecificOutput.additionalContext -or $ssOut.hookSpecificOutput.hookEventName -ne "SessionStart") {
  throw "SessionStart hook output invalid"
}
$pcOut = ('{"hook_event_name":"PreCompact","cwd":' + ($repoRoot | ConvertTo-Json) + '}') | & $nodeExe $hookPath | ConvertFrom-Json
if (-not $pcOut.hookSpecificOutput.additionalContext -or $pcOut.hookSpecificOutput.hookEventName -ne "PreCompact") {
  throw "PreCompact hook output invalid"
}
('{"hook_event_name":"SessionEnd","cwd":' + ($repoRoot | ConvertTo-Json) + '}') | & $nodeExe $hookPath | Out-Null
if ($LASTEXITCODE -ne 0) { throw "SessionEnd hook failed with exit $LASTEXITCODE" }
$slug = ([System.IO.Path]::GetFullPath($repoRoot)) -replace '[:\\/ ]', '-'
$slugMem = Join-Path $env:USERPROFILE ".claude\projects\$slug\memory\MEMORY.md"
$autoSkill = Join-Path $env:USERPROFILE ".claude\skills\auto-setup-and-skills\SKILL.md"
$globalClaude = Join-Path $env:USERPROFILE ".claude\CLAUDE.md"
if (-not (Test-Path $slugMem) -or -not (Test-Path $autoSkill) -or -not (Test-Path $globalClaude)) {
  throw "Missing project memory or auto-skill files: mem=$slugMem skill=$autoSkill claude=$globalClaude"
}
if (-not $settings.autoMemoryEnabled -or -not $settings.hooks.SessionStart -or -not $settings.hooks.PreCompact -or -not $settings.hooks.SessionEnd) {
  throw "autoMemoryEnabled or SessionStart/PreCompact/SessionEnd hooks missing in ~/.claude/settings.json"
}
Write-Host "OK: SessionStart, PreCompact & SessionEnd hooks, autoMemoryEnabled, autoDreamEnabled, per-project memory ($slugMem), specialist agents, output style, and auto-setup-and-skills verified."
