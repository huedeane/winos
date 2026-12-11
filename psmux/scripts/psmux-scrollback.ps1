# Port of nixos/home/configuration/terminal/tmux/scripts/tmux-scrollback.sh.
# Opens a pane's whole history in nvim with its colours, rendered in a terminal
# buffer so it looks like the pane. q or Esc closes it like the other popups.
# Usage: psmux-scrollback [pane-id]   (default: the current pane)
param([string]$Pane)

$utf8 = [Text.UTF8Encoding]::new($false)
$OutputEncoding = $utf8
[Console]::OutputEncoding = $utf8
[Console]::InputEncoding = $utf8

if (-not $Pane) { $Pane = psmux display-message -p '#{pane_id}' | Select-Object -First 1 }
$file = Join-Path $env:TEMP 'psmux-scrollback.txt'

# -e keeps colours; trailing blank lines (empty screen below the prompt) are dropped.
$lines = @(psmux capture-pane -e -J -S - -p -t $Pane)
$last = $lines.Count - 1
while ($last -ge 0 -and ($lines[$last] -replace '\x1b\[[0-9;]*m', '').Trim() -eq '') { $last-- }
$lines = if ($last -ge 0) { $lines[0..$last] } else { @() }
Set-Content -LiteralPath $file -Value $lines -Encoding utf8

# The job runs cmd's `type` directly (not through 'shell'), so it works whatever shell nvim uses.
$vimFile = $file -replace "'", "''"
& nvim `
    -c 'autocmd TermOpen * setlocal nonumber norelativenumber signcolumn=no nowrap' `
    -c 'autocmd TermClose * ++once call timer_start(50, {-> execute("normal! G")})' `
    -c "call jobstart(['cmd.exe', '/c', 'type', '$vimFile'], {'term': v:true})" `
    -c 'nnoremap <buffer> q <cmd>qa!<cr>' `
    -c 'nnoremap <buffer> <Esc> <cmd>qa!<cr>'
