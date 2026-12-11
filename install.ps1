#Requires -Version 5.1
<#
.SYNOPSIS
    winos installer: applies the config in this repo to the current Windows user.

.USAGE
    powershell -ExecutionPolicy Bypass -File "$HOME\.config\winos\install.ps1"

    Safe to re-run: each step skips work that is already done.
    No admin rights needed (fonts and env vars are installed per-user).
    Every run writes a log to winos\logs\install-<date>-<time>.log.
    A failing step is logged and the remaining steps still run.
#>

$ErrorActionPreference = 'Stop'
$ProgressPreference    = 'SilentlyContinue'   # makes Invoke-WebRequest much faster on PS 5.1
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$Root = $PSScriptRoot

# ---------------------------------------------------------------------------
# Logging
# ---------------------------------------------------------------------------

$LogDir  = Join-Path $Root 'logs'
New-Item -ItemType Directory -Force $LogDir | Out-Null
$LogFile = Join-Path $LogDir ("install-{0}.log" -f (Get-Date -Format 'yyyyMMdd-HHmmss'))
Start-Transcript -Path $LogFile | Out-Null

$Results = New-Object System.Collections.Generic.List[object]

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

# Runs one step; on failure logs the error and carries on with the next step.
function Invoke-Step([string]$Name, [scriptblock]$Body) {
    Write-Host ''
    Write-Host "==> $Name" -ForegroundColor Cyan
    try {
        & $Body
        $Results.Add([pscustomobject]@{ Step = $Name; Status = 'OK'; Error = '' })
    } catch {
        # ErrorDetails holds the readable text for cmdlet errors ("Security error." alone isn't useful).
        $msg = if ($_.ErrorDetails -and $_.ErrorDetails.Message) { $_.ErrorDetails.Message } else { $_.Exception.Message }
        Write-Host "    FAILED: $msg" -ForegroundColor Red
        Write-Host "    at: $($_.InvocationInfo.PositionMessage)"
        $Results.Add([pscustomobject]@{ Step = $Name; Status = 'FAILED'; Error = $msg })
    }
}

# True if the current process runs under a $Name process (e.g. this script inside a psmux pane).
function Test-RunningUnder([string]$Name) {
    $procId = $PID
    while ($procId) {
        $proc = Get-CimInstance Win32_Process -Filter "ProcessId = $procId" -ErrorAction SilentlyContinue
        if (-not $proc) { return $false }
        if ([IO.Path]::GetFileNameWithoutExtension($proc.Name) -eq $Name) { return $true }
        $procId = $proc.ParentProcessId
    }
    return $false
}

# Percent of $Id's zip that winget has extracted so far, or $null when it isn't extracting.
# $Totals caches the archive's file count between calls.
function Get-ExtractPercent([string]$Id, [datetime]$Since, [hashtable]$Totals) {
    try {
        $dir = Get-ChildItem (Join-Path $env:TEMP 'WinGet') -Directory -Filter "$Id.*" -ErrorAction Stop |
            Where-Object { $_.LastWriteTime -ge $Since } | Sort-Object LastWriteTime | Select-Object -Last 1
        if (-not $dir) { return }
        $out = Join-Path $dir.FullName 'extracted'
        $zip = Get-ChildItem $dir.FullName -File -Filter *.zip | Select-Object -First 1
        if (-not $zip -or -not (Test-Path $out)) { return }
        if (-not $Totals[$zip.FullName]) {
            Add-Type -AssemblyName System.IO.Compression
            $stream = [IO.File]::Open($zip.FullName, 'Open', 'Read', 'ReadWrite, Delete')
            try {
                $archive = New-Object IO.Compression.ZipArchive $stream
                $Totals[$zip.FullName] = @($archive.Entries | Where-Object { $_.Name }).Count
            } finally { $stream.Dispose() }
        }
        $done = [IO.Directory]::GetFiles($out, '*', 'AllDirectories').Length
        return [int][Math]::Min(100, 100 * $done / $Totals[$zip.FullName])
    } catch { return }   # files move around while winget works; just skip this update
}

# Runs winget with a progress bar and returns its exit code. winget hides its own progress when
# its output is redirected, which is needed to get that output into the transcript log.
# The bar shows the time since $Since (default: now), so one package's checks and install share a clock.
# With -Output, winget's lines go into that list instead of the console and $Status stays fixed.
function Invoke-Winget([string]$Id, [string[]]$Arguments, [string]$Status = 'Starting', [datetime]$Since = (Get-Date),
                       [Collections.Generic.List[string]]$Output) {
    $ProgressPreference = 'Continue'   # this function only; the script turns it off
    $outFile = Join-Path $env:TEMP "winos-winget-$([guid]::NewGuid()).log"
    $start   = Get-Date
    $totals  = @{}
    $status  = $Status
    $quiet   = $PSBoundParameters.ContainsKey('Output')
    $buffer  = ''
    $reader  = $null
    # PS 5.1 draws the bar DarkCyan/Yellow (a pale teal block in most themes); use the theme's own colours.
    $pd = $Host.PrivateData
    $oldColors = $null
    if ($pd -and $pd.PSObject.Properties['ProgressBackgroundColor']) {
        $oldColors = $pd.ProgressBackgroundColor, $pd.ProgressForegroundColor
        $pd.ProgressBackgroundColor = 'Black'
        $pd.ProgressForegroundColor = 'Gray'
    }
    try {
        $proc = Start-Process winget -ArgumentList $Arguments -NoNewWindow -PassThru -RedirectStandardOutput $outFile
        $null = $proc.Handle   # without this, ExitCode is empty on PS 5.1
        $reader = New-Object IO.StreamReader ([IO.File]::Open($outFile, 'Open', 'Read', 'ReadWrite, Delete')), ([Text.Encoding]::UTF8)
        $exited = $false
        do {
            if (-not $exited) {   # drawn before each wait, so the bar shows up at once
                $bar = @{ Activity = $Id; Status = "$status  ($([int]((Get-Date) - $Since).TotalSeconds)s)" }
                $percent = Get-ExtractPercent $Id $start $totals
                if ($null -ne $percent) { $bar.PercentComplete = $percent; $bar.Status = "$percent%  $($bar.Status)" }
                Write-Progress @bar
            }
            $exited = $proc.WaitForExit(1000)
            $buffer += $reader.ReadToEnd()
            if ($exited) { $buffer += "`n" }
            $lines  = $buffer -split "\r?\n"
            $buffer = $lines[-1]
            foreach ($line in $lines[0..($lines.Count - 2)]) {
                if (-not ($lines.Count -gt 1 -and $line.Trim())) { continue }
                if ($quiet) { $Output.Add($line) } else { Write-Host $line; $status = $line.Trim() }
            }
        } until ($exited)
        return $proc.ExitCode
    } finally {
        Write-Progress -Activity $Id -Completed
        if ($oldColors) { $pd.ProgressBackgroundColor, $pd.ProgressForegroundColor = $oldColors }
        if ($reader) { $reader.Dispose() }
        Remove-Item $outFile -Force -ErrorAction SilentlyContinue
    }
}
# $Process: for portable (zip) packages, the exe name winget would have to replace.
# If it is running the upgrade can't overwrite it, so it is skipped with a warning,
# unless -Kill is given: then it is stopped first, but only when an upgrade is actually
# available and this script isn't itself running under it.
function Install-WingetPackage([string]$Id, [string]$Process, [switch]$Kill) {
    if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
        throw "winget not found. Install 'App Installer' from the Microsoft Store, then re-run."
    }

    $since = Get-Date
    $code = Invoke-Winget $Id (-split "list --id $Id --exact --accept-source-agreements") -Status 'Checking installed version' -Since $since -Output ([Collections.Generic.List[string]]::new())
    if ($code -eq 0) {
        # Already installed: upgrade so the configs (e.g. yazi plugins that pin a
        # minimum version) don't run against a stale binary.
        $running = if ($Process) { Get-Process -Name $Process -ErrorAction SilentlyContinue }
        if ($running) {
            $upgrades = [Collections.Generic.List[string]]::new()
            $null = Invoke-Winget $Id (-split 'upgrade --accept-source-agreements') -Status 'Checking for upgrades' -Since $since -Output $upgrades
            $available = ($upgrades -join "`n") -match "\b$([regex]::Escape($Id))\b"
            if (-not $available) {
                Write-Host "    $Id already installed and up to date"
                return
            }
            if (-not $Kill) {
                Write-Host "    $Id upgrade available; $Process is running, skipping (close it and re-run to upgrade)" -ForegroundColor Yellow
                return
            }
            if (Test-RunningUnder $Process) {
                Write-Host "    $Id upgrade available, but this script is running inside $Process; skipping (re-run from outside it to upgrade)" -ForegroundColor Yellow
                return
            }
            Write-Host "    $Id upgrade available; stopping $Process ..." -ForegroundColor Yellow
            $running | Stop-Process -Force
            $running | Wait-Process -Timeout 10 -ErrorAction SilentlyContinue
        }
        Write-Host "    $Id already installed, checking for upgrade ..."
        $code = Invoke-Winget $Id (-split "upgrade --id $Id --exact --silent --accept-package-agreements --accept-source-agreements") -Since $since
        # 0x8A15002B: APPINSTALLER_CLI_ERROR_UPDATE_NOT_APPLICABLE (already the latest version).
        if ($code -ne 0 -and $code -ne -1978335189) {
            throw "winget failed to upgrade $Id (exit code $code)"
        }
        return
    }

    Write-Host "    Installing $Id ..."
    $code = Invoke-Winget $Id (-split "install --id $Id --exact --silent --accept-package-agreements --accept-source-agreements") -Since $since
    if ($code -ne 0) {
        throw "winget failed to install $Id (exit code $code)"
    }
    Write-Host "    Installed $Id"
}

# Downloads a Nerd Font release zip and installs its font files for the current user.
# $Name is the archive name from https://github.com/ryanoasis/nerd-fonts/releases
# Files that already exist are left alone (Windows locks fonts that are in use).
function Install-NerdFont([string]$Name) {
    $fontDir = Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\Fonts'
    $regPath = 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Fonts'

    # The "Nerd Font Mono" variant is the one Windows Terminal uses (windows-terminal\settings.json).
    if (Get-ChildItem $fontDir -Filter "${Name}NerdFontMono-Regular.*" -ErrorAction SilentlyContinue) {
        Write-Host "    $Name Nerd Font Mono already installed"
        return
    }

    $url = "https://github.com/ryanoasis/nerd-fonts/releases/latest/download/$Name.zip"
    $tmp = Join-Path $env:TEMP "winos-font-$Name-$([guid]::NewGuid())"
    New-Item -ItemType Directory -Force $tmp | Out-Null

    try {
        Write-Host "    Downloading $url"
        $zip = Join-Path $tmp "$Name.zip"
        Invoke-WebRequest -Uri $url -OutFile $zip -UseBasicParsing
        Expand-Archive -Path $zip -DestinationPath $tmp -Force

        New-Item -ItemType Directory -Force $fontDir | Out-Null
        if (-not (Test-Path $regPath)) { New-Item -Path $regPath -Force | Out-Null }

        foreach ($font in Get-ChildItem $tmp -Recurse -Include *.ttf, *.otf) {
            $dest = Join-Path $fontDir $font.Name
            if (Test-Path $dest) {
                Write-Host "    $($font.Name) already present, skipped"
                continue
            }
            Copy-Item $font.FullName $dest
            $kind = if ($font.Extension -eq '.otf') { 'OpenType' } else { 'TrueType' }
            Set-ItemProperty -Path $regPath -Name "$($font.BaseName) ($kind)" -Value $dest
            Write-Host "    Installed $($font.Name)"
        }
    }
    finally {
        Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
    }
}

# ouch (archive tool for yazi's ouch.yazi plugin) isn't on winget, so install the
# GitHub release build into %LOCALAPPDATA%\Programs\ouch; reinstalled only when a newer release is out.
function Install-Ouch {
    $dir = Join-Path $env:LOCALAPPDATA 'Programs\ouch'
    $exe = Join-Path $dir 'ouch.exe'
    $latest = (Invoke-RestMethod 'https://api.github.com/repos/ouch-org/ouch/releases/latest' -UseBasicParsing).tag_name
    if (Test-Path $exe) {
        $current = ((& $exe --version) -split ' ')[-1]
        if ($current -eq $latest) {
            Write-Host "    ouch $current already installed"
            Add-UserPath $dir
            return
        }
    }

    $arch = if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') { 'aarch64' } else { 'x86_64' }
    $name = "ouch-$arch-pc-windows-msvc"
    $url = "https://github.com/ouch-org/ouch/releases/download/$latest/$name.zip"
    $tmp = Join-Path $env:TEMP "winos-ouch-$([guid]::NewGuid())"
    New-Item -ItemType Directory -Force $tmp | Out-Null
    try {
        Write-Host "    Downloading $url"
        $zip = Join-Path $tmp "$name.zip"
        Invoke-WebRequest -Uri $url -OutFile $zip -UseBasicParsing
        Expand-Archive -Path $zip -DestinationPath $tmp -Force
        New-Item -ItemType Directory -Force $dir | Out-Null
        Copy-Item (Join-Path $tmp "$name\ouch.exe") $exe -Force
        Write-Host "    Installed ouch $latest to $dir"
    }
    finally {
        Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
    }
    Add-UserPath $dir
}

# Reloads PATH from the registry so tools winget just installed are callable in this session.
function Update-SessionPath {
    $env:Path = ([Environment]::GetEnvironmentVariable('Path', 'Machine'),
                 [Environment]::GetEnvironmentVariable('Path', 'User')) -join ';'
}

# Appends $Dir to the user PATH (once), like ~/.local/bin on NixOS.
function Add-UserPath([string]$Dir) {
    $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
    if (($userPath -split ';') -notcontains $Dir) {
        [Environment]::SetEnvironmentVariable('Path', ($userPath.TrimEnd(';') + ';' + $Dir), 'User')
        Write-Host "    Added $Dir to user PATH"
    }
    Update-SessionPath
}

function Set-UserEnv([string]$Name, [string]$Value) {
    [Environment]::SetEnvironmentVariable($Name, $Value, 'User')
    Set-Item -Path "Env:$Name" -Value $Value
    Write-Host "    $Name -> $Value"
}

# ---------------------------------------------------------------------------
# Steps
# ---------------------------------------------------------------------------

Write-Host "winos install  $(Get-Date)  (log: $LogFile)"

Invoke-Step 'Fonts' {
    Install-NerdFont 'ComicShannsMono'
}

Invoke-Step 'psmux' {
    # PowerShell 7 is psmux's recommended shell (it falls back to Windows PowerShell 5.1),
    # and Windows Terminal's default profile. Use the MSI build: the MSIX/Store build starts
    # noticeably slower. winget may pick MSIX by default, so force --installer-type wix
    # when the MSI's pwsh.exe isn't there yet.
    if (Test-Path "$env:ProgramFiles\PowerShell\7\pwsh.exe") {
        Install-WingetPackage 'Microsoft.PowerShell'
    } else {
        Write-Host '    Installing Microsoft.PowerShell (MSI) ...'
        $code = Invoke-Winget 'Microsoft.PowerShell' (-split 'install --id Microsoft.PowerShell --exact --installer-type wix --force --silent --accept-package-agreements --accept-source-agreements')
        if ($code -ne 0) { throw "winget failed to install Microsoft.PowerShell MSI (exit code $code)" }
    }
    Install-WingetPackage 'marlocarlo.psmux' -Process 'psmux' -Kill
    # Used by the Prefix+g popup.
    Install-WingetPackage 'StephanDilly.gitui'
    # gitui reads %APPDATA%\gitui (theme.ron); junction it to this repo.
    $gituiLink = Join-Path $env:APPDATA 'gitui'
    $gituiItem = Get-Item $gituiLink -Force -ErrorAction SilentlyContinue
    if ($gituiItem -and -not $gituiItem.LinkType -and -not (Get-ChildItem $gituiLink -Force)) {
        $gituiItem.Delete()   # empty folder gitui made on first run
        $gituiItem = $null
    }
    if (-not $gituiItem) {
        New-Item -ItemType Junction -Path $gituiLink -Target (Join-Path $Root 'gitui') | Out-Null
        Write-Host "    $gituiLink -> $(Join-Path $Root 'gitui')"
    }
    Set-UserEnv 'PSMUX_CONFIG_FILE' (Join-Path $Root 'psmux\psmux.conf')
    # psmux-prompt (rename / move / confirm popups) and psmux-scrollback (v in scroll mode).
    Add-UserPath (Join-Path $Root 'psmux\scripts')
}

Invoke-Step 'Windows Terminal' {
    # Not included with Windows 10. An upgrade is skipped while it's running, since this
    # script may be running inside it.
    Install-WingetPackage 'Microsoft.WindowsTerminal' -Process 'WindowsTerminal'

    # Adds the PowerShell 7 profile (MSI pwsh, set as default) and the Catppuccin Frappe
    # scheme/theme from windows-terminal\settings.json; the rest of the settings are kept.
    $pwsh = Join-Path $env:ProgramFiles 'PowerShell\7\pwsh.exe'
    if (-not (Test-Path $pwsh)) { throw "pwsh.exe not found at $pwsh" }
    & $pwsh -NoProfile -ExecutionPolicy Bypass -File (Join-Path $Root 'windows-terminal\apply.ps1') `
        -Source (Join-Path $Root 'windows-terminal\settings.json') | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "windows-terminal\apply.ps1 failed (exit code $LASTEXITCODE)" }
}

Invoke-Step 'Yazi' {
    Install-WingetPackage 'sxyazi.yazi' -Process 'yazi'
    # Yazi needs file(1) for mime detection; on Windows it comes with Git for Windows.
    Install-WingetPackage 'Git.Git'
    # Used by keymap.toml: s (fd), S (ripgrep), z (fzf), Z (zoxide).
    Install-WingetPackage 'sharkdp.fd'
    Install-WingetPackage 'BurntSushi.ripgrep.MSVC'
    Install-WingetPackage 'junegunn.fzf'
    Install-WingetPackage 'ajeetdsouza.zoxide'
    # Used by fzf-preview (yazi `z`): bat for text, chafa for images.
    Install-WingetPackage 'sharkdp.bat'
    Install-WingetPackage 'hpjansson.Chafa'
    # Shared fzf style (port of nixos fzfrc); also picked up by fzf-lua in Neovim.
    Set-UserEnv 'FZF_DEFAULT_OPTS_FILE' (Join-Path $Root 'fzf\fzfrc')
    # fzf scripts (fzf-cheatsheet for psmux Prefix+?, fzf-file for yazi z).
    Add-UserPath (Join-Path $Root 'fzf\scripts')
    # Used by the ouch.yazi plugin: C compresses, archive previews.
    Install-Ouch

    Set-UserEnv 'YAZI_CONFIG_HOME' (Join-Path $Root 'yazi')
    $fileExe = Join-Path $env:ProgramFiles 'Git\usr\bin\file.exe'
    if (-not (Test-Path $fileExe)) {
        throw "file.exe not found at $fileExe; set YAZI_FILE_ONE manually."
    }
    Set-UserEnv 'YAZI_FILE_ONE' $fileExe
}

Invoke-Step 'Neovim' {
    # Port of nixos/home/configuration/terminal/nixcats. nixCats' plugin list is in
    # nvim\lua\config\pack.lua (vim.pack, needs Neovim 0.12+); this step provides
    # what nixcats.nix put in lspsAndRuntimeDeps.
    Install-WingetPackage 'Neovim.Neovim' -Process 'nvim'
    # nvim-treesitter (main) builds parsers with tree-sitter-cli and a C compiler.
    Install-WingetPackage 'tree-sitter.tree-sitter-cli'
    Update-SessionPath
    if (-not (Get-Command gcc, cl -ErrorAction SilentlyContinue)) {
        Install-WingetPackage 'BrechtSanders.WinLibs.POSIX.UCRT'
    }
    if (-not (Get-Command node -ErrorAction SilentlyContinue)) {
        Install-WingetPackage 'OpenJS.NodeJS.LTS'
    }
    # roslyn-language-server needs .NET 10+.
    $hasNet10 = (Get-Command dotnet -ErrorAction SilentlyContinue) -and
                (@(dotnet --list-sdks) -match '^(1\d|[2-9]\d)\.').Count -gt 0
    if (-not $hasNet10) { Install-WingetPackage 'Microsoft.DotNet.SDK.10' }

    # Language servers / formatters with Windows builds on winget.
    Install-WingetPackage 'LuaLS.lua-language-server'
    Install-WingetPackage 'JohnnyMorganz.StyLua'
    Install-WingetPackage 'tamasfe.taplo'
    Update-SessionPath

    # The rest come from npm. Only missing packages are installed.
    $npmPackages = @(
        # ts_ls. TypeScript 7 is the native (Go) port with no tsserver.js, which
        # typescript-language-server needs; stay on 6.x.
        'typescript@6', 'typescript-language-server',
        '@olrtg/emmet-language-server',               # emmet_language_server
        'vscode-langservers-extracted',               # html, cssls, jsonls, eslint
        'yaml-language-server',                       # yamlls
        '@fsouza/prettierd',                          # conform
        'sass'                                        # autocmds.lua: compile .scss on save
    )
    $missing = @($npmPackages | Where-Object { npm ls -g --depth 0 $_ *> $null; $LASTEXITCODE -ne 0 })
    if ($missing.Count -gt 0) {
        Write-Host "    npm install -g $($missing -join ' ')"
        npm install -g @missing | Out-Host
        if ($LASTEXITCODE -ne 0) { throw "npm install failed (exit code $LASTEXITCODE)" }
    } else {
        Write-Host '    npm language servers already installed'
    }

    # C# (roslyn.nvim). dotnet tools land in %USERPROFILE%\.dotnet\tools, already on PATH.
    $verb = if ((dotnet tool list -g | Out-String) -match 'roslyn-language-server') { 'update' } else { 'install' }
    Write-Host "    dotnet tool $verb roslyn-language-server"
    dotnet tool $verb -g roslyn-language-server --prerelease | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "dotnet tool $verb roslyn-language-server failed (exit code $LASTEXITCODE)" }

    # Neovim reads %LOCALAPPDATA%\nvim; junction it to this repo (no admin needed).
    $nvimTarget = Join-Path $Root 'nvim'
    $nvimLink   = Join-Path $env:LOCALAPPDATA 'nvim'
    $existing   = Get-Item $nvimLink -Force -ErrorAction SilentlyContinue
    if ($existing -and $existing.LinkType -eq 'Junction' -and "$($existing.Target)" -eq $nvimTarget) {
        Write-Host "    $nvimLink already -> $nvimTarget"
    } else {
        if ($existing) {
            if ($existing.LinkType -or -not (Get-ChildItem $nvimLink -Force)) {
                # Another link, or an empty dir: nothing to keep.
                $existing.Delete()
            } else {
                $backup = "$nvimLink.bak-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
                Move-Item $nvimLink $backup
                Write-Host "    Existing config moved to $backup" -ForegroundColor Yellow
            }
        }
        New-Item -ItemType Junction -Path $nvimLink -Target $nvimTarget | Out-Null
        Write-Host "    $nvimLink -> $nvimTarget"
    }

    # vim-dadbod-ui connections live outside the repo (nvim-data\dbs.lua) so they can't be
    # committed. Create it from the template once; never overwrite it. Edit with `database-update`.
    $dbsFile = Join-Path $env:LOCALAPPDATA 'nvim-data\dbs.lua'
    if (Test-Path $dbsFile) {
        Write-Host "    $dbsFile already exists"
    } else {
        New-Item -ItemType Directory -Force (Split-Path $dbsFile) | Out-Null
        Copy-Item (Join-Path $Root 'nvim\lua\config\dbs.example.lua') $dbsFile
        Write-Host "    Created $dbsFile from dbs.example.lua (edit it with database-update)"
    }

    # First headless start installs the plugins (versions pinned in nvim\nvim-pack-lock.json).
    Write-Host '    Installing Neovim plugins ...'
    # nvim prints progress to stderr, which PS 5.1 turns into a fatal error under 'Stop'.
    $ErrorActionPreference = 'Continue'   # this step only
    nvim --headless '+qa' 2>&1 | ForEach-Object { "$_" } | Out-Host
    $nvimExit = $LASTEXITCODE
    $ErrorActionPreference = 'Stop'
    if ($nvimExit -ne 0) { throw "nvim plugin install failed (exit code $nvimExit)" }
}

Invoke-Step 'PowerShell profile' {
    # Windows PowerShell 5.1 blocks all scripts (including $PROFILE) by default.
    # RemoteSigned for the current user lets local scripts run; no admin needed.
    $policy = Get-ExecutionPolicy -Scope CurrentUser
    if ($policy -in 'Undefined', 'Restricted', 'AllSigned') {
        # This script runs with -ExecutionPolicy Bypass, which overrides CurrentUser for
        # this process only. PowerShell still saves the new policy but throws a
        # "setting is overridden by a more specific scope" error, so check the result
        # instead of trusting the exception.
        try {
            Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy RemoteSigned -Force
        } catch [System.Security.SecurityException] { }
        $now = Get-ExecutionPolicy -Scope CurrentUser
        if ($now -ne 'RemoteSigned') {
            throw "Could not set CurrentUser execution policy (still $now)"
        }
        Write-Host "    CurrentUser execution policy: $policy -> RemoteSigned"
    } else {
        Write-Host "    CurrentUser execution policy already $policy"
    }

    # Add a one-line stub to the 5.1 and 7 profiles that loads the repo's profile.
    # Existing profile content is kept; the line is only appended if missing.
    $profileSource = Join-Path $Root 'powershell\profile.ps1'
    $stub = ". `"$profileSource`""
    $docs = [Environment]::GetFolderPath('MyDocuments')
    foreach ($profilePath in @(
        (Join-Path $docs 'WindowsPowerShell\Microsoft.PowerShell_profile.ps1'),
        (Join-Path $docs 'PowerShell\Microsoft.PowerShell_profile.ps1')
    )) {
        # Drop stubs left by a previous repo location: they error on every shell start.
        if (Test-Path $profilePath) {
            $lines = @(Get-Content $profilePath -Encoding UTF8)
            $kept  = @($lines | Where-Object {
                -not ($_ -match '^\s*\. "(.+\\winos\\powershell\\profile\.ps1)"\s*$' -and -not (Test-Path -LiteralPath $Matches[1]))
            })
            if ($kept.Count -lt $lines.Count) {
                Set-Content -Path $profilePath -Value $kept -Encoding UTF8
                Write-Host "    Removed stale winos line from $profilePath"
            }
        }
        if ((Test-Path $profilePath) -and (Select-String -Path $profilePath -SimpleMatch $stub -Quiet)) {
            Write-Host "    $profilePath already loads winos"
            continue
        }
        New-Item -ItemType Directory -Force (Split-Path $profilePath) | Out-Null
        Add-Content -Path $profilePath -Value $stub -Encoding UTF8
        Write-Host "    $profilePath -> loads $profileSource"
    }
}

# ---------------------------------------------------------------------------
# Summary
# ---------------------------------------------------------------------------

Write-Host ''
Write-Host '==> Summary' -ForegroundColor Cyan
$Results | Format-Table -AutoSize -Wrap | Out-Host

$failed = @($Results | Where-Object Status -eq 'FAILED')
if ($failed.Count -gt 0) {
    Write-Host "$($failed.Count) step(s) failed. Details are in the log:" -ForegroundColor Red
} else {
    Write-Host 'All steps OK. Restart Windows Terminal (or sign out and back in) to pick up the new PATH and env vars.' -ForegroundColor Green
}
Write-Host "    $LogFile"

Stop-Transcript | Out-Null

# Not started from a shell (double-click, "Run with PowerShell", a Terminal profile): the window
# would close as soon as the script ends, so wait. Started from a shell, the output stays anyway.
$parentId = (Get-CimInstance Win32_Process -Filter "ProcessId = $PID" -ErrorAction SilentlyContinue).ParentProcessId
$parent   = if ($parentId) { Get-CimInstance Win32_Process -Filter "ProcessId = $parentId" -ErrorAction SilentlyContinue }
$shells   = 'powershell', 'pwsh', 'cmd', 'bash', 'sh', 'zsh', 'nu', 'wsl', 'psmux'
if (-not $parent -or [IO.Path]::GetFileNameWithoutExtension($parent.Name) -notin $shells) {
    Read-Host 'Press Enter to close' | Out-Null
}

if ($failed.Count -gt 0) { exit 1 }
