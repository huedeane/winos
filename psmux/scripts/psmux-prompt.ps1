# Port of nixos/home/configuration/terminal/tmux/scripts/tmux-input.sh.
# fzf prompt in a psmux popup instead of psmux's status-line prompt.
# Usage: psmux-prompt <action> [target]
#   rename-window | rename-session | move-pane   ask for text
#   detach | kill-pane                           ask Yes / No
# Without a target it acts on the current window / session / pane. The names
# are looked up here (not passed in from the binding) so quoting can't break them.
param(
    [Parameter(Mandatory)]
    [ValidateSet('rename-window', 'rename-session', 'move-pane', 'detach', 'kill-pane')]
    [string]$Action,
    [string]$Target
)

$utf8 = [Text.UTF8Encoding]::new($false)
$OutputEncoding = $utf8
[Console]::OutputEncoding = $utf8
[Console]::InputEncoding = $utf8

$style = @(
    '--layout=reverse', '--border=none', '--list-border=none', '--input-border=none',
    '--input-label=', '--info=hidden', '--no-separator', '--padding=0', '--pointer=➤'
)
$t = if ($Target) { @('-t', $Target) } else { @() }

function Get-Format([string]$Format) {
    & psmux display-message -p @t $Format | Select-Object -First 1
}

# Text input; $null on Esc or empty. fzf gets no items (type nul), so Enter
# exits 1 with no match but still prints the query on the first line.
function Read-Text([string]$Initial) {
    $out = cmd /c 'type nul' | fzf @style --print-query "--query=$Initial" '--prompt= > '
    if ($LASTEXITCODE -eq 130) { return $null }
    $value = @($out)[0]
    if ([string]::IsNullOrWhiteSpace($value)) { return $null }
    $value
}

function Confirm-Choice {
    $choice = 'No', 'Yes' | fzf @style --no-input '--list-label=' --bind 'left-click:accept'
    $choice -eq 'Yes'
}

switch ($Action) {
    'rename-window' {
        $name = Read-Text (Get-Format '#{window_name}')
        if ($name) { & psmux rename-window @t $name }
    }
    'rename-session' {
        $name = Read-Text (Get-Format '#{session_name}')
        if ($name) { & psmux rename-session @t $name }
    }
    'move-pane' {
        $window = Read-Text ''
        $src = if ($Target) { @('-s', $Target) } else { @() }
        if ($window) { & psmux join-pane -h @src -t ":$window" }
    }
    'detach' {
        if (Confirm-Choice) { & psmux detach-client @t }
    }
    'kill-pane' {
        if (Confirm-Choice) { & psmux kill-pane @t }
    }
}
