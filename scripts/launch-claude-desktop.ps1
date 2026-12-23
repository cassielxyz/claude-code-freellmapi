[CmdletBinding()]
param()

$ErrorActionPreference = "Stop"
& (Join-Path $PSScriptRoot "ensure-claude-stack.ps1") -Quiet
$appx = Get-AppxPackage -Name "*Claude*" -ErrorAction SilentlyContinue | Select-Object -First 1
$exeFallback = Join-Path $env:LOCALAPPDATA "Programs\Claude\Claude.exe"
if ($appx -and $appx.PackageFamilyName) {
  Start-Process "explorer.exe" "shell:AppsFolder\$($appx.PackageFamilyName)!Claude"
} elseif (Test-Path $exeFallback) {
  Start-Process -FilePath $exeFallback | Out-Null
} else {
  Start-Process "explorer.exe" "shell:AppsFolder\Claude_pzs8sxrjxfjjc!Claude"
}
