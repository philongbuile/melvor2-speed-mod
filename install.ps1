<#
.SYNOPSIS
  Install or uninstall the TimeWarp speed mod for Melvor Idle 2.

.DESCRIPTION
  Install:  copies mod\timewarp.gd to <UserDir>\mods\timewarp.gd and appends a
            marked [autoload] block to <UserDir>\device_settings\override.cfg
            (only if the block is not already there). override.cfg is backed up
            first to override.cfg.timewarp-<timestamp>.bak.
  Uninstall (-Uninstall): removes only our block from override.cfg (backup
            first) and deletes mods\timewarp.gd. Game files are never touched.

  The game rewrites override.cfg when it quits, which drops the block. Run this
  script again before launching, or install with -EnableSelfRepair so the mod
  puts the block back itself.

.PARAMETER UserDir
  The game's user folder. Default: %APPDATA%\Games By Malcs\Melvor Idle 2

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File .\install.ps1
  powershell -ExecutionPolicy Bypass -File .\install.ps1 -Uninstall
#>
[CmdletBinding()]
param(
    [switch]$Uninstall,
    [string]$UserDir = (Join-Path $env:APPDATA 'Games By Malcs\Melvor Idle 2'),
    [switch]$EnableSelfRepair,
    [switch]$Force,
    [switch]$NoBackup
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2

# Must stay identical to BLOCK in mod\timewarp.gd (tests\run-tests.ps1 checks this).
$BlockBegin = '; >>> TimeWarp mod (melvor2-speed-mod) >>>'
$BlockEnd   = '; <<< TimeWarp mod <<<'
$Block = "`r`n$BlockBegin`r`n[autoload]`r`nTimeWarp=`"*user://mods/timewarp.gd`"`r`n$BlockEnd`r`n"

$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$SourceScript = Join-Path $PSScriptRoot 'mod\timewarp.gd'
$ModsDir = Join-Path $UserDir 'mods'
$TargetScript = Join-Path $ModsDir 'timewarp.gd'
$OverridePath = Join-Path $UserDir 'device_settings\override.cfg'

function Read-TextExact([string]$Path) {
    # Bytes -> string without losing anything (a BOM survives as U+FEFF).
    return $Utf8NoBom.GetString([System.IO.File]::ReadAllBytes($Path))
}

function Write-TextExact([string]$Path, [string]$Text) {
    [System.IO.File]::WriteAllBytes($Path, $Utf8NoBom.GetBytes($Text))
}

function Backup-Override {
    if ($NoBackup -or -not (Test-Path -LiteralPath $OverridePath)) { return }
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss-fff'
    $backup = "$OverridePath.timewarp-$stamp.bak"
    Copy-Item -LiteralPath $OverridePath -Destination $backup
    Write-Host "Backup: $backup"
}

function Remove-Block([string]$Text) {
    # Exact block first (the normal case: byte-identical result).
    while ($Text.Contains($Block)) {
        $i = $Text.IndexOf($Block)
        $Text = $Text.Remove($i, $Block.Length)
    }
    # Fallback: marker lines edited or line endings changed by someone else.
    $pattern = '(?s)(\r?\n)?' + [regex]::Escape($BlockBegin) + '.*?' + [regex]::Escape($BlockEnd) + '[ \t]*(\r?\n)?'
    return [regex]::Replace($Text, $pattern, '')
}

if (-not (Test-Path -LiteralPath $UserDir -PathType Container)) {
    throw "User folder not found: $UserDir (start the game once first, or pass -UserDir)."
}

$usingDefaultDir = -not $PSBoundParameters.ContainsKey('UserDir')
$running = Get-Process -Name 'Melvor2' -ErrorAction SilentlyContinue
if ($usingDefaultDir -and $running -and -not $Force) {
    throw 'Melvor Idle 2 is running. Quit it first: the game rewrites override.cfg when it quits. (-Force to ignore.)'
}

if ($Uninstall) {
    if (Test-Path -LiteralPath $OverridePath) {
        $text = Read-TextExact $OverridePath
        if ($text.Contains($BlockBegin)) {
            Backup-Override
            Write-TextExact $OverridePath (Remove-Block $text)
            Write-Host "Removed TimeWarp block from $OverridePath"
        } else {
            Write-Host 'override.cfg has no TimeWarp block; left unchanged.'
        }
    }
    if (Test-Path -LiteralPath $TargetScript) {
        Remove-Item -LiteralPath $TargetScript
        Write-Host "Deleted $TargetScript"
    }
    if ((Test-Path -LiteralPath $ModsDir) -and -not (Get-ChildItem -LiteralPath $ModsDir -Force)) {
        Remove-Item -LiteralPath $ModsDir
        Write-Host "Deleted empty $ModsDir"
    }
    Write-Host 'TimeWarp uninstalled.'
    return
}

# --- install ---
if (-not (Test-Path -LiteralPath $SourceScript)) { throw "Missing $SourceScript" }
$gd = Read-TextExact $SourceScript
$flagLine = 'const SELF_REPAIR := false'
if (-not $gd.Contains($flagLine)) { throw "Could not find '$flagLine' in $SourceScript" }
if ($EnableSelfRepair) { $gd = $gd.Replace($flagLine, 'const SELF_REPAIR := true') }

if (-not (Test-Path -LiteralPath $ModsDir)) { New-Item -ItemType Directory -Path $ModsDir | Out-Null }
Write-TextExact $TargetScript $gd
Write-Host "Copied mod to $TargetScript (self-repair: $([bool]$EnableSelfRepair))"

$deviceDir = Split-Path -Parent $OverridePath
if (-not (Test-Path -LiteralPath $deviceDir)) { New-Item -ItemType Directory -Path $deviceDir | Out-Null }
if (Test-Path -LiteralPath $OverridePath) {
    $text = Read-TextExact $OverridePath
    if ($text.Contains($BlockBegin)) {
        Write-Host 'override.cfg already has the TimeWarp block; left unchanged.'
    } else {
        if ($text -match '(?m)^\s*\[autoload\]') {
            Write-Warning 'override.cfg already has an [autoload] section; adding ours after it anyway.'
        }
        Backup-Override
        Write-TextExact $OverridePath ($text + $Block)
        Write-Host "Added TimeWarp block to $OverridePath"
    }
} else {
    Write-TextExact $OverridePath $Block
    Write-Host "Created $OverridePath with the TimeWarp block"
}
Write-Host 'TimeWarp installed. Hotkeys: Alt+] faster, Alt+[ slower, Alt+\ x1.'
