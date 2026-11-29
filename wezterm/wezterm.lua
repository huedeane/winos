-- WezTerm port of nixos/home/configuration/terminal/kitty/kitty.conf
local wezterm = require 'wezterm'
local act = wezterm.action
local config = wezterm.config_builder()

-- ---------------------------------------------------------------------------
-- Theme (exact colors from kitty/themes/catppuccin-frappe-theme.conf)
-- ---------------------------------------------------------------------------
local c = {
  fg               = '#BABBF1',
  bg               = '#303446',
  active_tab_fg    = '#303446',
  active_tab_bg    = '#BABBF1',
  inactive_tab_fg  = '#C6D0F5',
  inactive_tab_bg  = '#414559',
  tab_bar_bg       = '#232634',
}

config.colors = {
  foreground      = c.fg,
  background      = c.bg,
  cursor_bg       = '#BABBF1',
  cursor_border   = '#BABBF1',
  cursor_fg       = '#FF0000',
  selection_fg    = '#E5C890',
  selection_bg    = '#303446',
  split           = '#BABBF1',
  ansi    = { '#51576D', '#E78284', '#A6D189', '#E5C890', '#8CAAEE', '#F4B8E4', '#81C8BE', '#B5BFE2' },
  brights = { '#626880', '#E78284', '#A6D189', '#E5C890', '#8CAAEE', '#F4B8E4', '#81C8BE', '#A5ADCE' },
  tab_bar = { background = c.tab_bar_bg },
}

-- ---------------------------------------------------------------------------
-- Font
-- ---------------------------------------------------------------------------
config.font = wezterm.font_with_fallback {
  'ComicShannsMono Nerd Font Mono',
  'JetBrains Mono', -- bundled with WezTerm, used if the Nerd Font is missing
}
config.font_size = 14.0

-- ---------------------------------------------------------------------------
-- Opacity (kitty: background_opacity 1.0 -> fully opaque, blur has no effect)
-- ---------------------------------------------------------------------------
config.window_background_opacity = 1.0

-- ---------------------------------------------------------------------------
-- Cursor (kitty: beam, no blinking)
-- ---------------------------------------------------------------------------
config.default_cursor_style = 'SteadyBar'

-- ---------------------------------------------------------------------------
-- Mouse
--   mouse_hide_wait -1     -> hide pointer while typing
--   focus_follows_mouse    -> focus pane under pointer
--   wheel_scroll_multiplier 3.0 -> WezTerm uses the Windows wheel setting
--                                  (3 lines by default), so nothing to set.
-- ---------------------------------------------------------------------------
config.hide_mouse_cursor_when_typing = true
config.pane_focus_follows_mouse = true

-- ---------------------------------------------------------------------------
-- Window
--   kitty padding 5 + margin "5 10 5 10" (top right bottom left), both in pt
-- ---------------------------------------------------------------------------
config.window_padding = { left = '15pt', right = '15pt', top = '10pt', bottom = '10pt' }
config.window_close_confirmation = 'NeverPrompt'

-- kitty: initial_window_width/height 1200x750 px, placement_strategy center.
-- WezTerm has no pixel-size option, so size and center the first window on startup.
wezterm.on('gui-startup', function(cmd)
  local _, _, window = wezterm.mux.spawn_window(cmd or {})
  local gui = window:gui_window()
  local w, h = 1200, 750
  gui:set_inner_size(w, h)
  local screen = wezterm.gui.screens().active
  gui:set_position(screen.x + (screen.width - w) / 2, screen.y + (screen.height - h) / 2)
end)

-- ---------------------------------------------------------------------------
-- Tab bar (kitty: powerline, slanted, top; hidden with a single tab)
-- ---------------------------------------------------------------------------
config.use_fancy_tab_bar = false
config.tab_bar_at_bottom = false
config.hide_tab_bar_if_only_one_tab = true
config.show_new_tab_button_in_tab_bar = false
config.tab_max_width = 32

local SLANT_LEFT  = utf8.char(0xE0BA) -- powerline lower-right triangle
local SLANT_RIGHT = utf8.char(0xE0BC) -- powerline upper-left triangle

wezterm.on('format-tab-title', function(tab, _, _, _, _, max_width)
  local bg = tab.is_active and c.active_tab_bg or c.inactive_tab_bg
  local fg = tab.is_active and c.active_tab_fg or c.inactive_tab_fg
  local title = tab.tab_title ~= '' and tab.tab_title or tab.active_pane.title
  title = wezterm.truncate_right(title, max_width - 4)
  return {
    { Background = { Color = c.tab_bar_bg } }, { Foreground = { Color = bg } }, { Text = SLANT_LEFT },
    { Background = { Color = bg } },           { Foreground = { Color = fg } }, { Text = ' ' .. title .. ' ' },
    { Background = { Color = c.tab_bar_bg } }, { Foreground = { Color = bg } }, { Text = SLANT_RIGHT },
  }
end)

-- ---------------------------------------------------------------------------
-- Shell (kitty: `shell tmux new-session -A -s Temp`)
--   psmux is a native Windows tmux; config lives in winos/psmux/psmux.conf.
-- ---------------------------------------------------------------------------
--   Falls back to plain PowerShell if psmux isn't installed / on PATH yet.
local function on_path(exe)
  local ok = wezterm.run_child_process { 'where.exe', exe }
  return ok
end

if on_path 'psmux' then
  config.default_prog = { 'psmux', 'new-session', '-A', '-s', 'Temp' }
else
  config.default_prog = { 'powershell.exe', '-NoLogo' }
end

-- ---------------------------------------------------------------------------
-- Keymap (kitty: ctrl+shift+{t,h,j,k,l,q} -> no_op, so they reach the app)
-- ---------------------------------------------------------------------------
config.keys = {}
for _, key in ipairs { 't', 'h', 'j', 'k', 'l', 'q' } do
  table.insert(config.keys, { key = key, mods = 'CTRL|SHIFT', action = act.DisableDefaultAssignment })
end

return config
