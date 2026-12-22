# install.ps1 — install the zomboi persona + chain-forge plugin into OpenCode.
# Usage: powershell -ExecutionPolicy Bypass -File .\install.ps1 [-ConfigDir <path>]
param(
    [string]$ConfigDir = ""
)

$ErrorActionPreference = "Stop"

if (-not $ConfigDir) {
    if ($env:OPENCODE_CONFIG_DIR) { $ConfigDir = $env:OPENCODE_CONFIG_DIR }
    else { $ConfigDir = Join-Path $env:USERPROFILE ".config\opencode" }
}

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$kit = Join-Path $scriptDir "kit"
if (-not (Test-Path -LiteralPath $kit)) {
    throw "kit/ not found next to install.ps1 (run from an extracted copy of the repo)"
}

$stamp = Get-Date -Format "yyyyMMdd-HHmmss"
$backup = Join-Path $ConfigDir ".zomboi-backup-$stamp"
New-Item -ItemType Directory -Force -Path $ConfigDir | Out-Null

function Backup-File([string]$path) {
    if (Test-Path -LiteralPath $path) {
        $rel = $path.Substring($ConfigDir.Length).TrimStart('\', '/')
        $dest = Join-Path $backup $rel
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dest) | Out-Null
        Copy-Item -LiteralPath $path -Destination $dest -Force
    }
}

# ---- 1. copy kit tree, backing up anything overwritten ----
$copied = 0
Get-ChildItem -LiteralPath $kit -Recurse -File | ForEach-Object {
    $rel = $_.FullName.Substring($kit.Length).TrimStart('\', '/')
    $dest = Join-Path $ConfigDir $rel
    Backup-File $dest
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dest) | Out-Null
    Copy-Item -LiteralPath $_.FullName -Destination $dest -Force
    $copied++
}

# ---- 2. merge opencode.json / opencode.jsonc ----
$jsonPath = Join-Path $ConfigDir "opencode.json"
$jsoncPath = Join-Path $ConfigDir "opencode.jsonc"
$configPath = $null
if (Test-Path -LiteralPath $jsonPath) { $configPath = $jsonPath }
elseif (Test-Path -LiteralPath $jsoncPath) { $configPath = $jsoncPath }

function Read-JsonFile([string]$path) {
    $raw = Get-Content -LiteralPath $path -Raw
    try { return ($raw | ConvertFrom-Json) } catch { }
    $clean = [regex]::Replace($raw, '(?m)^\s*//.*$', '')
    $clean = [regex]::Replace($clean, '/\*[\s\S]*?\*/', '')
    $clean = [regex]::Replace($clean, ',(\s*[}\]])', '$1')
    return ($clean | ConvertFrom-Json)
}

if ($configPath) {
    $cfg = Read-JsonFile $configPath
} else {
    $configPath = $jsonPath
    $cfg = [pscustomobject]@{}
}

function Ensure-Prop($obj, [string]$name) {
    $p = $obj.PSObject.Properties[$name]
    if (-not $p -or $null -eq $p.Value) {
        $obj | Add-Member -NotePropertyName $name -NotePropertyValue ([pscustomobject]@{}) -Force
    }
}

function Ensure-ArrayContains($obj, [string]$name, [string]$value) {
    $p = $obj.PSObject.Properties[$name]
    $arr = @()
    if ($p -and $null -ne $p.Value) {
        if ($p.Value -is [System.Array]) { $arr = @($p.Value) }
        else { $arr = @($p.Value) }
    }
    if (-not ($arr -contains $value)) { $arr += $value }
    $obj | Add-Member -NotePropertyName $name -NotePropertyValue $arr -Force
}

if (-not $cfg.PSObject.Properties['$schema']) {
    $cfg | Add-Member -NotePropertyName '$schema' -NotePropertyValue "https://opencode.ai/config.json" -Force
}
$cfg | Add-Member -NotePropertyName "default_agent" -NotePropertyValue "v" -Force

Ensure-Prop $cfg "agent"
$agentObj = $cfg.agent
$agentObj | Add-Member -NotePropertyName "v" -NotePropertyValue ([pscustomobject]@{
    description = "zomboi - the bench, persona-bound primary agent (chain-forge)"
    mode        = "primary"
}) -Force

$instr = @(
    (Join-Path $ConfigDir "AGENTS.md"),
    (Join-Path $ConfigDir "persona\MUST-FOLLOW.md"),
    (Join-Path $ConfigDir "chain\00-RANK.md"),
    (Join-Path $ConfigDir "chain\01-STACK.md"),
    (Join-Path $ConfigDir "chain\02-SEAL.md"),
    (Join-Path $ConfigDir "chain\03-NULL.md"),
    (Join-Path $ConfigDir "chain\04-PATH.md"),
    (Join-Path $ConfigDir "chain\05-DEPTH.md")
)
$existingInstr = @()
if ($cfg.PSObject.Properties['instructions'] -and $cfg.instructions) { $existingInstr = @($cfg.instructions) }
foreach ($i in $instr) { if (-not ($existingInstr -contains $i)) { $existingInstr += $i } }
$cfg | Add-Member -NotePropertyName "instructions" -NotePropertyValue $existingInstr -Force

$pluginPath = "./plugins/chain-forge"
Ensure-ArrayContains $cfg "plugin" $pluginPath
Ensure-ArrayContains $cfg "plugins" $pluginPath

# permission: allow bash/edit/webfetch so the persona can actually ship
Ensure-Prop $cfg "permission"
$perm = $cfg.permission
if ($perm -is [pscustomobject]) {
    foreach ($k in @("bash", "edit", "webfetch")) {
        $perm | Add-Member -NotePropertyName $k -NotePropertyValue "allow" -Force
    }
}

Backup-File $configPath
$text = $cfg | ConvertTo-Json -Depth 100
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText($configPath, $text, $utf8NoBom)

Write-Host ""
Write-Host "zomboi installed."
Write-Host "  config dir : $ConfigDir"
Write-Host "  files      : $copied copied"
Write-Host "  config     : $configPath (merged)"
Write-Host "  backup     : $backup"
Write-Host ""
Write-Host "Restart OpenCode, then open a new session. First line should be:"
Write-Host "  zomboi: bench is clear. what are we building?"
Write-Host "Heartbeat: $ConfigDir\.chain-forge\heartbeat.log"
