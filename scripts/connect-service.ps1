[CmdletBinding()]
param(
  [Parameter(Mandatory = $true)][string]$Service,
  [string]$Url = "",
  [string]$Command = "",
  [string[]]$CommandArgs = @(),
  [string]$Plugin = "",
  [switch]$TriggerOAuth
)

$ErrorActionPreference = "Stop"
$repoRoot = Split-Path -Parent $PSScriptRoot
$key = $Service.ToLowerInvariant()

$presets = @{
  "canva"      = @{ Type = "remote"; Url = "https://mcp.canva.com/mcp"; Plugin = "canva@claude-plugins-official" }
  "figma"      = @{ Type = "remote"; Url = "https://mcp.figma.com/mcp"; Plugin = "figma@claude-plugins-official" }
  "linear"     = @{ Type = "remote"; Url = "https://mcp.linear.app/mcp"; Plugin = "linear@claude-plugins-official" }
  "notion"     = @{ Type = "remote"; Url = "https://mcp.notion.com/mcp"; Plugin = "notion@claude-plugins-official" }
  "atlassian"  = @{ Type = "remote"; Url = "https://mcp.atlassian.com/v1/sse"; Plugin = "atlassian@claude-plugins-official" }
  "vercel"     = @{ Type = "remote"; Url = "https://mcp.vercel.com/"; Plugin = "vercel@claude-plugins-official" }
  "supabase"   = @{ Type = "remote"; Url = "https://mcp.supabase.com/mcp"; Plugin = "supabase@claude-plugins-official" }
  "cloudflare" = @{ Type = "remote"; Url = "https://bindings.mcp.cloudflare.com/mcp"; Plugin = "cloudflare@claude-plugins-official" }
  "stripe"     = @{ Type = "remote"; Url = "https://mcp.stripe.com"; Plugin = "stripe@claude-plugins-official" }
  "sentry"     = @{ Type = "remote"; Url = "https://mcp.sentry.dev/mcp"; Plugin = "sentry@claude-plugins-official" }
  "github"     = @{ Type = "github-bridge"; Plugin = "" }
  "slack"      = @{ Type = "plugin-only"; Plugin = "slack@claude-plugins-official" }
}

$preset = $presets[$key]
if (-not $preset) {
  if ($Url) {
    $preset = @{ Type = "remote"; Url = $Url; Plugin = $Plugin }
  } elseif ($Command) {
    $preset = @{ Type = "stdio"; Command = $Command; Args = $CommandArgs; Plugin = $Plugin }
  } else {
    throw "Unknown preset '$Service'. Supported presets: $($presets.Keys -join ', '). Or pass -Url / -Command."
  }
}

$pluginName = if ($Plugin) { $Plugin } else { $preset.Plugin }
if ($pluginName) {
  Write-Host "[1/4] Installing official plugin '$pluginName'..."
  $ErrorActionPreference = "Continue"
  claude plugin install $pluginName
  $ErrorActionPreference = "Stop"
}

$claudeJsonPath = Join-Path $env:USERPROFILE ".claude.json"
$desktopCfgPath = Join-Path $env:LOCALAPPDATA "Claude-3p\claude_desktop_config.json"

Write-Host "[2/4] Registering '$key' MCP server in CLI (~/.claude.json) & Desktop 3P (claude_desktop_config.json)..."
@'
import json, os, sys

name, mode, url, cmd, args_json, cj_path, dcfg_path, gh_bridge = sys.argv[1:9]
args = json.loads(args_json)

def load_json(p):
    if not os.path.exists(p): return {}
    with open(p, "r", encoding="utf-8") as f: return json.load(f)

def save_json(p, obj):
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "w", encoding="utf-8") as f: json.dump(obj, f, indent=2)

if mode == "github-bridge":
    cli_entry = {"command": "node", "args": [gh_bridge]}
    desk_entry = {"command": "node", "args": [gh_bridge]}
elif mode == "remote":
    cli_entry = {"type": "http", "url": url}
    desk_entry = {"command": "npx.cmd", "args": ["-y", "mcp-remote", url]}
elif mode == "stdio":
    cli_entry = {"command": cmd, "args": args}
    desk_entry = {"command": cmd, "args": args}
else:
    cli_entry = None
    desk_entry = None

if cli_entry:
    cj = load_json(cj_path)
    cj.setdefault("mcpServers", {})[name] = cli_entry
    save_json(cj_path, cj)

if desk_entry and os.path.exists(os.path.dirname(dcfg_path)):
    dc = load_json(dcfg_path)
    dc.setdefault("mcpServers", {})[name] = desk_entry
    save_json(dcfg_path, dc)
print(f"Configured MCP server '{name}' ({mode}).")
$urlArg = if ($preset.Url) { $preset.Url } else { "" }
$cmdArg = if ($preset.Command) { $preset.Command } else { "" }
$argsJson = if ($preset.Args) { $preset.Args | ConvertTo-Json -Compress } else { "[]" }
'@ | python - $key $preset.Type $urlArg $cmdArg $argsJson $claudeJsonPath $desktopCfgPath (Join-Path $repoRoot "scripts\github-mcp-bridge.mjs")

if ($TriggerOAuth -and $preset.Type -eq "remote") {
  Write-Host "[3/4] Opening browser OAuth via mcp-remote for $($preset.Url)..."
  Write-Host "Complete the sign-in in your browser, then return here."
  npx.cmd -y mcp-remote $preset.Url
} else {
  Write-Host "[3/4] Syncing plugins & Claude Desktop 3P configuration..."
}

& (Join-Path $PSScriptRoot "ensure-claude-stack.ps1") -Quiet
Write-Host "[4/4] Done connecting '$Service'. Relaunch Claude Desktop to load the new connector."
if ($preset.Type -eq "remote" -and -not $TriggerOAuth) {
  Write-Host "Note: '$Service' uses OAuth. On first tool call (or run with -TriggerOAuth / '/mcp' in CLI), approve sign-in in the browser."
}
