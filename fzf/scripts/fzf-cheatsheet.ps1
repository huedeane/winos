# Port of nixos/home/configuration/terminal/fzf/scripts/fzf-cheatsheet.sh.
# Usage: fzf-cheatsheet [group]   e.g. fzf-cheatsheet tmux
#        fzf-cheatsheet -Pane      keys of the program running in the active psmux pane (psmux leader + ~)
# Lists keybinds from ..\data\keybinds\*.json in fzf. Ctrl-e opens the entry in nvim.
param(
    [string]$Filter = '',
    # Group = the active psmux pane's program (nixos used detect-foreground.sh on the pane tty).
    [switch]$Pane,
    # Internal: used by the ctrl-e binding to open a file at the matching line.
    [string]$EditFile,
    [string]$EditMatch
)
$ErrorActionPreference = 'Stop'

if ($EditFile) {
    $ln = (Select-String -LiteralPath $EditFile -SimpleMatch -Pattern $EditMatch |
           Select-Object -First 1).LineNumber
    if (-not $ln) { $ln = 1 }
    & nvim "+$ln" $EditFile
    exit
}

$utf8 = [Text.UTF8Encoding]::new($false)
$OutputEncoding = $utf8
[Console]::OutputEncoding = $utf8
[Console]::InputEncoding = $utf8

if ($Pane) {
    # A popup isn't a pane, so this is still the pane the popup was opened over.
    $cmd = & psmux display-message -p '#{pane_current_command}' | Select-Object -First 1
    $Filter = ([string]$cmd).Trim().ToLower() -replace '\.exe$', ''
}

$cheatDir = Join-Path $PSScriptRoot '..\data\keybinds' | Resolve-Path | Select-Object -ExpandProperty Path

# --- Grab json ---
$rows = foreach ($f in Get-ChildItem $cheatDir -Filter *.json) {
    try { $items = Get-Content -LiteralPath $f.FullName -Raw -Encoding UTF8 | ConvertFrom-Json }
    catch { Write-Error "Error: invalid JSON in $($f.FullName)"; exit 1 }
    foreach ($i in $items) {
        [pscustomobject]@{
            Program = $f.BaseName
            Mode    = [string]$i.mode
            Keys    = [string]$i.keys
            Tags    = (@($i.tags) -join ', ')
            Desc    = [string]$i.description
            File    = $f.FullName
        }
    }
}

$noMatch = $Filter -and -not ($rows | Where-Object Program -eq $Filter)
if ($Filter) { $rows = @($rows | Where-Object Program -eq $Filter) }

# --- Build display list (drops Group when filtering, drops Mode when all empty) ---
# Output fields:  1=display line   2=file   3=description
function Get-Width($name, $values) {
    (@($name.Length) + @($values | ForEach-Object { $_.Length }) | Measure-Object -Maximum).Maximum
}

$lines = if ($noMatch) {
    $cols = try { [Console]::WindowWidth } catch { 80 }
    $width = [Math]::Max($cols - 10, 0)
    $msg = "No Keybind for $Filter was found"
    (' ' * [Math]::Max([int](($width - $msg.Length) / 2), 0)) + $msg
} else {
    $showGroup = -not $Filter
    $showMode  = [bool]($rows | Where-Object Mode)
    $wp = Get-Width 'Group'       $rows.Program
    $wm = Get-Width 'Mode'        $rows.Mode
    $wk = Get-Width 'Keys'        $rows.Keys
    $wd = Get-Width 'Description' $rows.Desc

    $h = ''
    if ($showGroup) { $h += 'Group'.PadRight($wp) + '   ' }
    if ($showMode)  { $h += 'Mode'.PadRight($wm) + '   ' }
    $h += 'Keys'.PadRight($wk) + '   ' + 'Description'.PadRight($wd) + '   Tags'
    $h

    foreach ($r in $rows) {
        $line = ''
        if ($showGroup) { $line += $r.Program.PadRight($wp) + ' │ ' }
        if ($showMode)  { $line += $r.Mode.PadRight($wm) + ' │ ' }
        $line += $r.Keys.PadRight($wk) + ' │ ' + $r.Desc.PadRight($wd) + ' │ ' + $r.Tags
        "$line`t$($r.File)`t$($r.Desc)"
    }
}

# --- Border label ---
$label = if ($Filter) { " Keybind for $Filter " } else { ' Keybind ' }

# --- Fzf options ---
# fzf runs execute() through cmd.exe on Windows; {2}/{3} are quoted by fzf.
$self = $PSCommandPath
$shell = if ($PSVersionTable.PSEdition -eq 'Core') { 'pwsh' } else { 'powershell' }
$fzfArgs = @(
    '--layout=reverse-list'
    "--border-label=$label"
    '--prompt=> '
    '--header-lines=1'
    '--list-label='
    '--bind=result:transform-list-label:echo.'
    "--bind=ctrl-e:execute(`"$shell`" -NoProfile -File `"$self`" -EditFile {2} -EditMatch {3})"
    '--ellipsis=...'
    '--delimiter=\t'
    '--exact'
    '--with-nth=1'
)
if ($noMatch) {
    $fzfArgs += '--header-border=vertical', '--color=header:#292c3c,header-bg:#e78284,header-border:#e78284'
} else {
    $fzfArgs += '--header-border=none'
}

# --- Display fzf ---
$null = $lines | fzf @fzfArgs
exit 0
