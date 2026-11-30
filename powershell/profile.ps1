# winos PowerShell profile: port of nixos/home/configuration/terminal/bash
# Loaded from $PROFILE (install.ps1 adds a one-line stub that dot-sources this file).
# Works in Windows PowerShell 5.1 and PowerShell 7.
#
# Keep this file saved as UTF-8 *with BOM*: PowerShell 5.1 reads BOM-less .ps1
# files as ANSI. Glyphs the prompt prints are built with [char] regardless.
#
# Everything is defined with global: scope so `profile-update` can reload it.

$env:WINOS_CONFIG = Split-Path $PSScriptRoot -Parent

# ---------------------------------------------------------------------------
# Aliases (bash.nix shellAliases)
#   m, secret-edit, hypr-update: not ported (rmpc, sops and Hyprland are Linux-only)
# ---------------------------------------------------------------------------
Set-Alias -Name g -Value gitui -Scope Global

# f: yazi shell wrapper (yazi.nix shellWrapperName = "f"); cd to yazi's dir on quit.
function global:f {
    $tmp = (New-TemporaryFile).FullName
    yazi @args --cwd-file="$tmp"
    $cwd = Get-Content -Path $tmp -Encoding UTF8
    if (-not [string]::IsNullOrEmpty($cwd) -and $cwd -ne $PWD.Path) {
        Set-Location -LiteralPath (Resolve-Path -LiteralPath $cwd).Path
    }
    Remove-Item -Path $tmp
}

function global:profile-update {
    . $PROFILE.CurrentUserCurrentHost
}

# ---------------------------------------------------------------------------
# Functions (functions.sh)
#   nix-rebuild         -> winos-rebuild
#   nix-edit / hm-edit  -> winos-edit
#   mount-all, unmount-all, phone, nas: not ported. Windows mounts drives and
#   MTP phones automatically (phones show up in Explorer).
# ---------------------------------------------------------------------------

function global:winos-rebuild {
    & (Join-Path $env:WINOS_CONFIG 'install.ps1')
}

function global:winos-edit {
    param([ValidateSet('install', 'psmux', 'profile', 'yazi', 'nvim')][string]$Target = 'install')

    $files = @{
        install = 'install.ps1'
        psmux   = 'psmux\psmux.conf'
        profile = 'powershell\profile.ps1'
        yazi    = 'yazi\yazi.toml'
        nvim    = 'nvim\init.lua'
    }
    $path = Join-Path $env:WINOS_CONFIG $files[$Target]
    if (-not (Test-Path $path)) {
        Write-Host "Error: path not found: $path"
        return
    }
    _winos_edit $path
}

function global:_winos_edit([string]$Path) {
    $editor = if ($env:EDITOR) { $env:EDITOR }
              elseif (Get-Command nvim -ErrorAction Ignore) { 'nvim' }
              else { 'notepad' }
    & $editor $Path
}

# Edits the vim-dadbod-ui connections (outside the repo, so they can't be committed).
# Creates the file from the repo template if it doesn't exist yet.
function global:database-update {
    $path = Join-Path $env:LOCALAPPDATA 'nvim-data\dbs.lua'
    if (-not (Test-Path $path)) {
        New-Item -ItemType Directory -Force (Split-Path $path) | Out-Null
        Copy-Item (Join-Path $env:WINOS_CONFIG 'nvim\lua\config\dbs.example.lua') $path
        Write-Host "Created $path from dbs.example.lua"
    }
    _winos_edit $path
}

# Overrides PowerShell's built-in `help`, like the bash version did.
# `help <topic>` still works and falls through to Get-Help.
function global:help {
    if ($args.Count -gt 0) {
        Get-Help @args
        return
    }
    Write-Host ''
    Write-Host 'WinOS'
    Write-Host '  winos-rebuild --> re-run install.ps1'
    Write-Host '  winos-edit [install|psmux|profile|yazi|nvim] --> edit winos config'
    Write-Host ''
    Write-Host 'Aliases'
    Write-Host '  f --> yazi file manager'
    Write-Host '  g --> gitui'
    Write-Host '  profile-update --> reload PowerShell profile'
    Write-Host '  database-update --> edit nvim database connections (nvim-data\dbs.lua)'
    Write-Host ''
    Write-Host '  help <command> --> Get-Help <command>'
    Write-Host ''
}

# ---------------------------------------------------------------------------
# Prompt (ps1.sh)
#
#   ╭─◖#12 ◗  path  ◗────────────────◖Sun Nov 29◗
#   ╰─ ❯❯❯ $
# ---------------------------------------------------------------------------

$global:_winos = @{
    Esc      = [char]27
    First    = $true
    ShellName = (Get-Process -Id $PID).ProcessName
    IsAdmin  = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
                   [Security.Principal.WindowsBuiltInRole]::Administrator)

    # Catppuccin Frappe (r;g;b)
    Lavender = '186;187;241'
    Black    = '48;52;70'
    White    = '220;224;232'
    Green    = '166;209;137'
    Blue     = '140;170;238'

    # Glyphs
    ArcDownRight = [string][char]0x256D  # ╭
    ArcUpRight   = [string][char]0x2570  # ╰
    Horizontal   = [string][char]0x2500  # ─
    # Powerline round caps instead of ◖ ◗ (U+25D6/7): ComicShanns has no ◖ ◗, so the
    # fallback font drew them as small misaligned dots. These fill the cell height.
    HalfLeft     = [string][char]0xE0B6  # nf-ple-left_half_circle_thick
    HalfRight    = [string][char]0xE0B4  # nf-ple-right_half_circle_thick
    Separator    = [string][char]0xE0B0  # powerline solid arrow
    ThinSep      = [string][char]0xE0B1  # powerline thin arrow
    Chevron      = [string][char]0xF054  # nf-fa-chevron_right
    GitIcon      = [string][char]0xE725  # nf-dev-git_branch
    WindowsIcon  = [string][char]0xE62A  # nf-dev-windows (bash used Tux under kitty/tmux)
}

# Reads .git/HEAD directly instead of spawning git: process creation on Windows
# costs ~85ms per prompt, this costs ~1ms. Handles worktrees/submodules
# (.git as a "gitdir:" file) and detached HEAD (short SHA).
function global:_winos_git_branch {
    $dir = $PWD.ProviderPath
    while ($dir) {
        $dotgit = [IO.Path]::Combine($dir, '.git')
        if ([IO.Directory]::Exists($dotgit)) { break }
        if ([IO.File]::Exists($dotgit)) {
            $line = [IO.File]::ReadAllText($dotgit).Trim()
            if ($line -notmatch '^gitdir:\s*(.+)$') { return $null }
            $dotgit = $Matches[1]
            if (-not [IO.Path]::IsPathRooted($dotgit)) { $dotgit = [IO.Path]::Combine($dir, $dotgit) }
            break
        }
        $dir = [IO.Path]::GetDirectoryName($dir)
    }
    if (-not $dir) { return $null }
    $headFile = [IO.Path]::Combine($dotgit, 'HEAD')
    if (-not [IO.File]::Exists($headFile)) { return $null }
    $head = [IO.File]::ReadAllText($headFile).Trim()
    if ($head -match '^ref: refs/heads/(.+)$') { return $Matches[1] }
    if ($head.Length -ge 7) { return $head.Substring(0, 7) }
    return $null
}

function global:prompt {
    $savedExit = $global:LASTEXITCODE
    $w = $global:_winos
    $e = $w.Esc
    $reset = "$e[0m"

    # Set the terminal/pane title to the shell name (OSC 0). psmux shows it in the
    # pane border, so the border reads "pwsh" again after leaving yazi/nvim.
    [Console]::Write("$e]0;$($w.ShellName)$([char]7)")

    # Each segment: foreground, background (or $null), text. Lengths are summed
    # from the text alone so the filler line can stretch to the window width.
    $left = New-Object System.Collections.Generic.List[object]
    function add($fg, $bg, $text) { $left.Add(@($fg, $bg, $text)) }

    add $w.Lavender $null ($w.ArcDownRight + $w.Horizontal + $w.HalfLeft)
    add $w.Black $w.Lavender ("#$($MyInvocation.HistoryId) ")
    add $w.Lavender $w.White $w.Separator
    add $w.Black $w.White (" $($w.WindowsIcon) ")

    $branch = _winos_git_branch
    if ($null -ne $branch) {
        add $w.White $w.Green $w.Separator
        add $w.Black $w.Green (" $($w.GitIcon) ($branch) ")
        add $w.Green $w.Blue $w.Separator
    } else {
        add $w.White $w.Blue $w.Separator
    }

    $path = $PWD.ProviderPath
    if ($path.StartsWith($HOME, [StringComparison]::OrdinalIgnoreCase)) {
        $path = '~' + $path.Substring($HOME.Length)
    }
    $path = $path -replace '([^\\])\\', ('$1 ' + $w.ThinSep + ' ')
    add $w.Black $w.Blue " $path "
    add $w.Blue $null $w.HalfRight

    $right = @(
        @($w.Lavender, $null, $w.HalfLeft),
        @($w.Black, $w.Lavender, (Get-Date).ToString('ddd MMM dd')),
        @($w.Lavender, $null, $w.HalfRight)
    )

    $used = 0
    foreach ($s in ($left.ToArray() + $right)) { $used += $s[2].Length }
    $fill = $Host.UI.RawUI.WindowSize.Width - $used
    $line = if ($fill -gt 0) { $w.Horizontal * $fill } else { '' }

    $render = {
        param($segments)
        $out = ''
        foreach ($s in $segments) {
            $style = "$e[38;2;$($s[0])m"
            if ($s[1]) { $style += "$e[48;2;$($s[1])m" }
            $out += $style + $s[2] + $reset
        }
        $out
    }

    $leading = if ($w.First) { '' } else { "`n" }
    $w.First = $false
    $symbol = if ($w.IsAdmin) { '#' } else { '$' }

    $prompt = $leading +
        (& $render $left) +
        "$e[38;2;$($w.Lavender)m$line$reset" +
        (& $render $right) + "`n" +
        "$e[38;2;$($w.Lavender)m$($w.ArcUpRight)$($w.Horizontal) $($w.Chevron * 3) $symbol $reset"

    $global:LASTEXITCODE = $savedExit
    return $prompt
}

# Two-line prompt: tell PSReadLine so it redraws correctly.
if (Get-Module PSReadLine) {
    Set-PSReadLineOption -ExtraPromptLineCount 1
}

# ls colors: PS7's default directory style is a blue *background*, which is
# unreadable with this theme. Use bold blue foreground (Catppuccin Frappe) instead.
if ($PSVersionTable.PSVersion.Major -ge 7 -and $PSStyle) {
    $e = [char]27
    $PSStyle.FileInfo.Directory = "$e[1;38;2;140;170;238m"
}
