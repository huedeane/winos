#Requires -Version 7
<#
    Merges windows-terminal\settings.json (this folder) into Windows Terminal's settings.json.
    Called by install.ps1 with pwsh: PowerShell 7's ConvertFrom-Json accepts the // comments
    that a freshly generated Windows Terminal settings.json contains; 5.1's does not.

    Only what this repo defines is touched: schemes/themes are replaced by name, profiles
    by guid, profiles.defaults key by key, plus "theme" and "defaultProfile". Everything
    else in the user's settings is kept. The old file is backed up before it is rewritten.
#>
param([Parameter(Mandatory)][string]$Source)

$ErrorActionPreference = 'Stop'

# Packaged stable, packaged Preview, and unpackaged (zip/scoop) installs.
$targets = @(
    Get-ChildItem (Join-Path $env:LOCALAPPDATA 'Packages') -Directory -Filter 'Microsoft.WindowsTerminal*_8wekyb3d8bbwe' -ErrorAction SilentlyContinue |
        ForEach-Object { Join-Path $_.FullName 'LocalState\settings.json' }
    $unpackaged = Join-Path $env:LOCALAPPDATA 'Microsoft\Windows Terminal'
    if (Test-Path $unpackaged) { Join-Path $unpackaged 'settings.json' }
)
if (-not $targets) {
    Write-Host '    Windows Terminal not found, skipped' -ForegroundColor Yellow
    return
}

$want = Get-Content -Raw $Source | ConvertFrom-Json -AsHashtable

# Replaces the item in $list whose $key matches $item's, or appends it.
function Set-ListItem([System.Collections.IList]$List, $Item, [string]$Key) {
    for ($i = 0; $i -lt $List.Count; $i++) {
        if ($List[$i][$Key] -eq $Item[$Key]) { $List[$i] = $Item; return }
    }
    $List.Add($Item)
}

function As-List($Value) {
    $list = [System.Collections.Generic.List[object]]::new()
    foreach ($v in @($Value)) { if ($null -ne $v) { $list.Add($v) } }
    , $list
}

foreach ($target in $targets) {
    New-Item -ItemType Directory -Force (Split-Path $target) | Out-Null
    $raw = if (Test-Path $target) { Get-Content -Raw $target } else { '' }
    $cur = if ($raw.Trim()) { $raw | ConvertFrom-Json -AsHashtable } else { [ordered]@{} }

    $cur['theme']          = $want['theme']
    $cur['defaultProfile'] = $want['defaultProfile']

    foreach ($section in 'schemes', 'themes') {
        $list = As-List $cur[$section]
        foreach ($item in $want[$section]) { Set-ListItem $list $item 'name' }
        $cur[$section] = $list
    }

    # "profiles" may be a plain array in old settings files.
    $profiles = $cur['profiles']
    if ($null -eq $profiles -or $profiles -is [System.Collections.IList]) {
        $profiles = [ordered]@{ defaults = [ordered]@{}; list = $profiles }
    }
    if ($null -eq $profiles['defaults']) { $profiles['defaults'] = [ordered]@{} }
    foreach ($k in $want['profiles']['defaults'].Keys) {
        $profiles['defaults'][$k] = $want['profiles']['defaults'][$k]
    }
    $list = As-List $profiles['list']
    foreach ($p in $want['profiles']['list']) { Set-ListItem $list $p 'guid' }
    $profiles['list'] = $list
    $cur['profiles'] = $profiles

    $new = $cur | ConvertTo-Json -Depth 32
    if ($raw.Trim() -and (($raw | ConvertFrom-Json -AsHashtable | ConvertTo-Json -Depth 32) -eq $new)) {
        Write-Host "    $target already up to date"
        continue
    }
    if ($raw.Trim()) {
        $backup = "$target.bak-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
        Copy-Item $target $backup
        Write-Host "    Backed up to $backup"
    }
    Set-Content -Path $target -Value $new -Encoding utf8NoBOM
    Write-Host "    Updated $target"
}
