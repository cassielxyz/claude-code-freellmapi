[CmdletBinding()]
param()

$ErrorActionPreference = "Stop"
$repoRoot = Split-Path -Parent $PSScriptRoot
$vbsPath = Join-Path $PSScriptRoot "run-hidden.vbs"
$ensureScript = Join-Path $PSScriptRoot "ensure-claude-stack.ps1"
$launchScript = Join-Path $PSScriptRoot "launch-claude-desktop.ps1"
$taskFolder = "\ClaudeCode\"

$wscriptExe = "$env:SystemRoot\System32\wscript.exe"
$ensureArgs = "`"$vbsPath`" `"$ensureScript`" -Quiet"

$settings = New-ScheduledTaskSettingsSet `
  -AllowStartIfOnBatteries `
  -DontStopIfGoingOnBatteries `
  -StartWhenAvailable `
  -ExecutionTimeLimit (New-TimeSpan -Minutes 3) `
  -MultipleInstances IgnoreNew

$action = New-ScheduledTaskAction -Execute $wscriptExe -Argument $ensureArgs

# 1. Boot / Logon auto-start (activates FreeLLMAPI in background + enforces Dev mode + configs)
$logonTrigger = New-ScheduledTaskTrigger -AtLogOn -User $env:USERNAME
Register-ScheduledTask `
  -TaskPath $taskFolder `
  -TaskName "FreeLLMAPI-Claude-Boot" `
  -Action $action `
  -Trigger $logonTrigger `
  -Settings $settings `
  -Description "Starts FreeLLMAPI in background and verifies Claude Code CLI & Desktop 3P configuration on logon." `
  -Force | Out-Null

# 2. Periodic self-heal every 10 minutes (survives Claude Desktop / FreeLLMAPI updates cleanly)
$healTrigger = New-ScheduledTaskTrigger -Once -At ((Get-Date).AddMinutes(1)) `
  -RepetitionInterval (New-TimeSpan -Minutes 10) `
  -RepetitionDuration (New-TimeSpan -Days 3650)
Register-ScheduledTask `
  -TaskPath $taskFolder `
  -TaskName "FreeLLMAPI-Claude-SelfHeal" `
  -Action $action `
  -Trigger $healTrigger `
  -Settings $settings `
  -Description "Self-heals Claude Code CLI, Claude Desktop 3P Dev Mode, MCPs, plugins, and FreeLLMAPI routing every 10 minutes." `
  -Force | Out-Null

# 3. Create Desktop and Start Menu autonomous launchers (ensures FreeLLMAPI + Dev Mode before opening Claude)
$wsh = New-Object -ComObject WScript.Shell
$iconPath = Join-Path $env:LOCALAPPDATA "Programs\freellmapi-desktop\FreeLLMAPI.exe"
$claudePkg = Get-AppxPackage -Name "*Claude*" -ErrorAction SilentlyContinue | Select-Object -First 1
if ($claudePkg) {
  $candIcon = Join-Path $claudePkg.InstallLocation "app\Claude.exe"
  if (Test-Path $candIcon) { $iconPath = $candIcon }
}

$shortcutDirs = @(
  [Environment]::GetFolderPath("Desktop"),
  (Join-Path $env:APPDATA "Microsoft\Windows\Start Menu\Programs")
)
foreach ($dir in $shortcutDirs) {
  if (-not (Test-Path $dir)) { continue }
  $lnkPath = Join-Path $dir "Claude Code (FreeLLMAPI).lnk"
  $sc = $wsh.CreateShortcut($lnkPath)
  $sc.TargetPath = $wscriptExe
  $sc.Arguments = "`"$vbsPath`" `"$launchScript`""
  $sc.WorkingDirectory = $repoRoot
  $sc.Description = "Ensures FreeLLMAPI + Dev Mode + all plugins/MCPs are active, then launches Claude Desktop (3P)."
  if (Test-Path $iconPath) { $sc.IconLocation = "$iconPath,0" }
  $sc.Save()
}

Write-Host "Registered Scheduled Tasks under $taskFolder and created 'Claude Code (FreeLLMAPI).lnk' shortcuts."
