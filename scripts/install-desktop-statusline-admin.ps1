[CmdletBinding()]
param()

$ErrorActionPreference = "Stop"
$repoRoot = Split-Path -Parent $PSScriptRoot
$statusScript = Join-Path $repoRoot "scripts\freellmapi-statusline.mjs"
$nodeCmd = Get-Command node -ErrorAction SilentlyContinue
$nodeExe = if ($nodeCmd -and $nodeCmd.Source) { $nodeCmd.Source } else { "C:\Program Files\nodejs\node.exe" }
$targetDir = "C:\Program Files\ClaudeStatusLine"
$targetCmd = Join-Path $targetDir "claude-quota-statusline.cmd"

$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
$isAdmin = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

if (-not $isAdmin) {
  Write-Host "Requesting Administrator approval (UAC) to install Desktop sessionStatusLine helper under $targetDir..."
  $proc = Start-Process -FilePath "powershell.exe" -Verb RunAs -PassThru -Wait -ArgumentList @(
    "-NoProfile",
    "-ExecutionPolicy", "Bypass",
    "-File", "`"$PSCommandPath`""
  )
  if ($proc.ExitCode -ne 0) {
    throw "Elevated install exited with code $($proc.ExitCode)"
  }
  & (Join-Path $PSScriptRoot "ensure-claude-stack.ps1")
  Write-Host "Desktop sessionStatusLine wrapper installed and enabled. Relaunch Claude Desktop to see the live quota line above the composer."
  exit 0
}

if (-not (Test-Path $nodeExe)) {
  throw "Node.js not found at $nodeExe"
}
New-Item -ItemType Directory -Force -Path $targetDir | Out-Null

$cmdContent = "@echo off`r`n`"$nodeExe`" `"$statusScript`"`r`n"
Set-Content -Path $targetCmd -Value $cmdContent -Encoding ASCII

# Grant Users Read+Execute so Claude Desktop AppContainer/standard token can run it cleanly
& icacls.exe $targetDir /grant "*S-1-5-32-545:(OI)(CI)(RX)" | Out-Null
Write-Host "Installed $targetCmd cleanly."
