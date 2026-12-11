local mode_colors = {
  NORMAL  = "#babbf1",
  SELECT  = "#ca9ee6",
  UNSET   = "#ca9ee6",
  COMMAND = "#ef9f76",
}

-- Show symlink in status bar
Status:children_add(function(self)
  local h = self._current.hovered
  if h and h.link_to then
    return " -> " .. tostring(h.link_to)
  else
    return ""
  end
end, 3300, Status.LEFT)

-- Show username and hostname in header
Header:children_add(function(self)
  if ya.target_family() ~= "unix" then
    return ""
  end

  return ui.Span(ya.host_name() .. "@" .. ya.user_name() .. ": "):fg("#babbf1")
end, 500, Header.LEFT)

-- Override status mode to return full string
function Status:mode()
  local mode = (CUSTOM_MODE or tostring(self._tab.mode)):upper()
  local style = self:style()
  local color = mode_colors[mode] or "#000000"

  if mode == "SELECT" then
    mode = "VISUAL"
  end

  return ui.Line({
    ui.Span(th.status.sep_left.open):fg(color):bg("reset"),
    ui.Span(" " .. mode .. " "):style(style.main),
    ui.Span(th.status.sep_left.close):fg(color):bg("#414559"),
  })
end

function Status:style()
  local mode = (CUSTOM_MODE or tostring(self._tab.mode)):upper()
  local color = mode_colors[mode] or "#000000"
  return {
    main = ui.Style():bg(color):fg("#303446"):bold(),
    alt  = ui.Style():fg(color):bg("#414559"),
  }
end

local function git_branch(dir)
  while dir and dir ~= "" do
    local f = io.open(dir .. "/.git/HEAD", "r")
    if f then
      local line = f:read("l")
      f:close()
      -- "ref: refs/heads/main" -> "main"; detached -> short hash
      return line:match("ref: refs/heads/(.+)") or line:sub(1, 7)
    end
    -- winos: accept "\" too, so the walk up to the repo root works on Windows
    local parent = dir:match("(.+)[/\\][^/\\]+$")
    if parent == dir then break end
    dir = parent
  end
  return nil
end

Status:children_add(function(self)
  local mode = (CUSTOM_MODE or tostring(self._tab.mode)):upper()
  local color = mode_colors[mode] or "#000000"
  local cwd = tostring(cx.active.current.cwd)
  local branch = git_branch(cwd)
  if not branch then return ui.Line({}) end
  return ui.Line({ ui.Span("  " .. branch .. " "):fg(color):bg("#414559") })
end, 1000, Status.LEFT)

require("full-border"):setup({
  set = "rounded",
})
require("column-header"):setup()

-- Double-click opens a file or enters a folder; a single click still just hovers it, right-click still opens
local last_click = { url = nil, at = 0 }
local entity_click = Entity.click
function Entity:click(event, up)
  entity_click(self, event, up)
  if up or not event.is_left then return end
  local url, now = tostring(self._file.url), ya.time()
  if last_click.url == url and now - last_click.at < 0.4 then
    last_click.url = nil
    -- open on a folder would hand it to the editor, so folders are entered instead
    ya.emit(self._file.cha.is_dir and "enter" or "open", {})
  else
    last_click = { url = url, at = now }
  end
end
