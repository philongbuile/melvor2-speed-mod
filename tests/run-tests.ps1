<#
.SYNOPSIS
  Offline tests for install.ps1 and mod\timewarp.gd. Never touches the real user folder:
  every case runs in a throwaway folder under -WorkDir. The real override.cfg is only read
  (copied) when -OverrideSample is not given.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File tests\run-tests.ps1 -WorkDir C:\temp\tw-tests
#>
param(
    [string]$WorkDir = (Join-Path $env:TEMP ('timewarp-tests-' + [guid]::NewGuid().ToString('N').Substring(0, 8))),
    [string]$OverrideSample = (Join-Path $env:APPDATA 'Games By Malcs\Melvor Idle 2\device_settings\override.cfg')
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2

$Repo = Split-Path -Parent $PSScriptRoot
$Installer = Join-Path $Repo 'install.ps1'
$Gd = Join-Path $Repo 'mod\timewarp.gd'
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$script:fail = 0
$script:pass = 0

function Check([bool]$cond, [string]$what) {
    if ($cond) { $script:pass++; Write-Host "  ok   $what" }
    else { $script:fail++; Write-Host "  FAIL $what" -ForegroundColor Red }
}
function Hash([string]$p) { (Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash }
function Text([string]$p) { $Utf8NoBom.GetString([IO.File]::ReadAllBytes($p)) }
function Count([string]$hay, [string]$needle) { ([regex]::Matches($hay, [regex]::Escape($needle))).Count }
function New-UserDir([string]$name, [byte[]]$overrideBytes) {
    $d = Join-Path $WorkDir $name
    New-Item -ItemType Directory -Path (Join-Path $d 'device_settings') -Force | Out-Null
    if ($null -ne $overrideBytes) { [IO.File]::WriteAllBytes((Join-Path $d 'device_settings\override.cfg'), $overrideBytes) }
    return $d
}
function Run-Installer([string]$userDir, [string[]]$extra) {
    $args2 = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $Installer, '-UserDir', $userDir) + $extra
    $out = & powershell.exe @args2 2>&1 | Out-String
    return @{ Code = $LASTEXITCODE; Out = $out }
}
function Backups([string]$userDir) {
    @(Get-ChildItem -LiteralPath (Join-Path $userDir 'device_settings') -Filter 'override.cfg.timewarp-*.bak' -ErrorAction SilentlyContinue)
}

New-Item -ItemType Directory -Path $WorkDir -Force | Out-Null
Write-Host "WorkDir: $WorkDir"
$BlockBegin = '; >>> TimeWarp mod (melvor2-speed-mod) >>>'

# Samples: the real override.cfg (copied, read-only use) plus synthetic variants.
$samples = [ordered]@{}
if (Test-Path -LiteralPath $OverrideSample) {
    $realBytes = [IO.File]::ReadAllBytes($OverrideSample)
    Write-Host "Real sample: $OverrideSample ($($realBytes.Length) bytes, sha256 $(Hash $OverrideSample))"
    # When the mod is installed, the real file already carries our block (with self-repair, even after a
    # quit). Test against the game's own part only: cut the block, including the line break before it.
    $realText = $Utf8NoBom.GetString($realBytes)
    $blockEnd = '; <<< TimeWarp mod <<<'
    $i = $realText.IndexOf($BlockBegin)
    if ($i -ge 0) {
        $j = $realText.IndexOf($blockEnd, $i)
        if ($j -ge 0) {
            $j += $blockEnd.Length
            if ($realText.Substring($j).StartsWith("`r`n")) { $j += 2 } elseif ($realText.Substring($j).StartsWith("`n")) { $j += 1 }
            if ($i -ge 2 -and $realText.Substring($i - 2, 2) -eq "`r`n") { $i -= 2 } elseif ($i -ge 1 -and $realText[$i - 1] -eq "`n") { $i -= 1 }
            $realText = $realText.Substring(0, $i) + $realText.Substring($j)
            Write-Host "  (the mod's block was removed from the copy; testing the game's own part)"
        }
    }
    $samples['real-copy'] = $Utf8NoBom.GetBytes($realText)
} else { Write-Host "No real sample at $OverrideSample; synthetic samples only." }
$samples['crlf'] = $Utf8NoBom.GetBytes("config_version=5`r`n`r`n[display]`r`n`r`nwindow/size/mode=0`r`n`r`n")
$samples['lf-no-final-newline'] = $Utf8NoBom.GetBytes("config_version=5`n`n[display]`nwindow/size/mode=2")
$samples['with-bom'] = [byte[]](@(0xEF, 0xBB, 0xBF) + $Utf8NoBom.GetBytes("config_version=5`r`n[display]`r`nwindow/size/mode=0`r`n"))
$samples['empty'] = [byte[]]@()

foreach ($name in $samples.Keys) {
    Write-Host "[case] install/uninstall round trip: $name"
    $u = New-UserDir $name $samples[$name]
    $cfg = Join-Path $u 'device_settings\override.cfg'
    $orig = Hash $cfg
    $r = Run-Installer $u @()
    Check ($r.Code -eq 0) "install exit 0"
    $t = Text $cfg
    Check ((Count $t $BlockBegin) -eq 1) "block present once"
    Check ($t.StartsWith($Utf8NoBom.GetString($samples[$name]))) "original content kept as prefix"
    Check (Test-Path -LiteralPath (Join-Path $u 'mods\timewarp.gd')) "script copied"
    Check ((Hash (Join-Path $u 'mods\timewarp.gd')) -eq (Hash $Gd)) "copied script identical to repo (self-repair off)"
    $nb = @(Backups $u).Count
    Check ($nb -eq 1) "one backup made ($nb)"
    $after1 = Hash $cfg
    $r = Run-Installer $u @()
    Check ($r.Code -eq 0 -and (Hash $cfg) -eq $after1) "second install leaves override.cfg unchanged"
    Check (@(Backups $u).Count -eq 1) "second install makes no new backup"
    $r = Run-Installer $u @('-Uninstall')
    Check ($r.Code -eq 0) "uninstall exit 0"
    Check ((Hash $cfg) -eq $orig) "uninstall result byte-identical to original"
    Check (-not (Test-Path -LiteralPath (Join-Path $u 'mods\timewarp.gd'))) "script removed"
    Check (-not (Test-Path -LiteralPath (Join-Path $u 'mods'))) "empty mods folder removed"
    $r = Run-Installer $u @('-Uninstall')
    Check ($r.Code -eq 0 -and (Hash $cfg) -eq $orig) "second uninstall is a no-op"
}

Write-Host "[case] game rewrites override.cfg (block lost), install again"
$u = New-UserDir 'rewrite' $samples['crlf']
$cfg = Join-Path $u 'device_settings\override.cfg'
Run-Installer $u @() | Out-Null
[IO.File]::WriteAllBytes($cfg, $samples['crlf'])
$r = Run-Installer $u @()
Check ($r.Code -eq 0 -and (Count (Text $cfg) $BlockBegin) -eq 1) "block re-added exactly once"

Write-Host "[case] override.cfg missing"
$u = New-UserDir 'missing' $null
$cfg = Join-Path $u 'device_settings\override.cfg'
$r = Run-Installer $u @()
Check ($r.Code -eq 0 -and (Test-Path -LiteralPath $cfg)) "override.cfg created"
$installerBlock = Text $cfg
Run-Installer $u @('-Uninstall') | Out-Null
Check ((Text $cfg) -eq '') "uninstall leaves it empty"

Write-Host "[case] -EnableSelfRepair"
$u = New-UserDir 'selfrepair' $samples['crlf']
$r = Run-Installer $u @('-EnableSelfRepair')
$copied = Text (Join-Path $u 'mods\timewarp.gd')
Check ($copied.Contains('const SELF_REPAIR := true') -and -not $copied.Contains('const SELF_REPAIR := false')) "flag set to true in installed copy"
Check ((Text $Gd).Contains('const SELF_REPAIR := false')) "repo copy still defaults to false"

Write-Host "[case] uninstall fallback (block line endings changed to LF by someone else)"
$crlfText = $Utf8NoBom.GetString($samples['crlf'])
$mangled = $crlfText + "`n$BlockBegin`n[autoload]`nTimeWarp=`"*user://mods/timewarp.gd`"`n; <<< TimeWarp mod <<<`n"
$u = New-UserDir 'fallback' $Utf8NoBom.GetBytes($mangled)
$cfg = Join-Path $u 'device_settings\override.cfg'
Run-Installer $u @('-Uninstall') | Out-Null
Check ((Text $cfg) -eq $crlfText) "marker-based removal restores original text"

Write-Host "[case] game running guard only applies to the default user folder"
$src = Get-Content -LiteralPath $Installer -Raw
Check ($src.Contains('$usingDefaultDir -and $running')) "guard is scoped to default folder"

Write-Host "[case] GDScript block equals installer block"
$gdText = Text $Gd
$consts = @{}
foreach ($m in [regex]::Matches($gdText, '(?m)^const (BLOCK_BEGIN|BLOCK_END) := "((?:[^"\\]|\\.)*)"\s*$')) { $consts[$m.Groups[1].Value] = $m.Groups[2].Value }
$blockLine = [regex]::Match($gdText, '(?m)^const BLOCK := (.+?)\s*$').Groups[1].Value
$built = ''
foreach ($tok in [regex]::Matches($blockLine, '"((?:[^"\\]|\\.)*)"|([A-Z_]+)')) {
    if ($tok.Groups[2].Success) { $built += $consts[$tok.Groups[2].Value] }
    else { $built += ($tok.Groups[1].Value -replace '\\r', "`r" -replace '\\n', "`n" -replace '\\"', '"') }
}
Check ($consts.Count -eq 2 -and $built.Length -gt 0) "parsed BLOCK from timewarp.gd ($($built.Length) chars)"
Check ($built -ceq $installerBlock) "GDScript BLOCK == block written by install.ps1"

Write-Host "[case] GDScript static checks"
$lines = $gdText -split "`n"
Check ($lines[0].TrimEnd("`r") -eq 'extends Node') "first line is 'extends Node'"
Check (-not ($lines | Where-Object { $_ -match '^ +\S' })) "no space-indented lines (tabs only)"
Check (-not ($lines | Where-Object { $_ -match '^\t* +\t' })) "no mixed tab/space indentation"
$code = [regex]::Replace($gdText, '"(?:[^"\\]|\\.)*"', '""')
$code = [regex]::Replace($code, '#[^\n]*', '')
Check (([regex]::Matches($code, '\(')).Count -eq ([regex]::Matches($code, '\)')).Count) "parentheses balanced"
Check (([regex]::Matches($code, '\[')).Count -eq ([regex]::Matches($code, '\]')).Count) "brackets balanced"
$funcsBad = $lines | Where-Object { $_ -match '^func ' -and $_ -notmatch ':\s*$' }
Check (-not $funcsBad) "every func line ends with ':'"
foreach ($need in @('func _ready() -> void:', 'func _input(event: InputEvent) -> void:', 'func _physics_process(', 'KEY_BRACKETRIGHT', 'KEY_BRACKETLEFT', 'KEY_BACKSLASH', '[TimeWarp] loaded (base %d ticks/s', '[TimeWarp] speed x%d', '[TimeWarp] measured x%.1f', 'Engine.max_physics_steps_per_frame', 'Engine.time_scale = 1.0')) {
    Check ($gdText.Contains($need)) "contains: $need"
}
Check (-not ($gdText -match 'physics_ticks_per_second\s*=\s*60')) "base tps not hardcoded"

Write-Host ""
Write-Host "PASSED $($script:pass), FAILED $($script:fail)"
if ($script:fail -gt 0) { exit 1 } else { exit 0 }
