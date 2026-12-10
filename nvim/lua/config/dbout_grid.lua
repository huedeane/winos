-- Turn sqlcmd text output in dadbod .dbout buffers into an SSMS-like grid.
--
-- sqlcmd is run with `-W -s <US>` (US = \x1f, unit separator; see
-- plugins/functionality/vim-dadbod-ui.lua). Because the column count is known
-- from the header, values that contain line breaks can be stitched back into
-- one row. Each cell is flattened, truncated and padded so every row is one
-- aligned line. Non-result output (messages, "(n rows affected)", errors) is
-- kept as-is.
local M = {}

local SEP = "\31"
local OUT_SEP = " │ "
local ELLIPSIS = "…"

local function count_sep(s)
  local _, n = s:gsub(SEP, "")
  return n
end

local function split(s)
  local t, i = {}, 1
  while true do
    local j = s:find(SEP, i, true)
    if not j then
      t[#t + 1] = s:sub(i)
      return t
    end
    t[#t + 1] = s:sub(i, j - 1)
    i = j + 1
  end
end

-- Display length in characters (counts UTF-8 lead bytes; good enough for SQL data).
local function clen(s)
  if not s:find("[\128-\255]") then return #s end
  local _, n = s:gsub("[^\128-\191]", "")
  return n
end

-- Flatten whitespace and truncate to `max` characters.
local function clean(s, max)
  local len = #s
  -- Fast path: plain ASCII without control chars (one scan; most cells).
  if not s:find("[%c\128-\255]") then
    if len <= max then return s, len end
    return s:sub(1, max - 1) .. ELLIPSIS, max
  end
  if s:find("%c") then
    s = s:gsub("%c+", " ")
  end
  local n = clen(s)
  if n <= max then return s, n end
  if n == #s then return s:sub(1, max - 1) .. ELLIPSIS, max end
  -- UTF-8 aware cut.
  local byte = vim.str_byteindex(s, "utf-32", max - 1, false)
  return s:sub(1, byte) .. ELLIPSIS, max
end

local function render(headers, rows, max, out)
  local ncol = #headers
  local widths, hcells = {}, {}
  for c = 1, ncol do
    local h, w = clean(headers[c], max)
    hcells[c], widths[c] = h, w
  end
  local lens = {}
  for r = 1, #rows do
    local row, rl = rows[r], {}
    for c = 1, ncol do
      local v, w = clean(row[c] or "", max)
      row[c], rl[c] = v, w
      if w > widths[c] then widths[c] = w end
    end
    lens[r] = rl
  end

  local spaces = {}
  for k = 1, max do spaces[k] = string.rep(" ", k) end

  local parts = {}
  local function line(cells, cl)
    -- Last column isn't padded, so no trailing whitespace.
    for c = 1, ncol - 1 do
      local pad = widths[c] - cl[c]
      parts[c] = pad > 0 and (cells[c] .. spaces[pad]) or cells[c]
    end
    parts[ncol] = cells[ncol]
    return table.concat(parts, OUT_SEP, 1, ncol)
  end

  local hl = {}
  for c = 1, ncol do hl[c] = clen(hcells[c]) end
  out[#out + 1] = line(hcells, hl)
  local dashes = {}
  for c = 1, ncol do dashes[c] = string.rep("─", widths[c]) end
  out[#out + 1] = table.concat(dashes, "─┼─")
  for r = 1, #rows do
    out[#out + 1] = line(rows[r], lens[r])
  end
end

local function is_rows_affected(s)
  return s and s:match("^%(%d+ rows? affected%)$") ~= nil
end

--- Format raw sqlcmd lines; returns nil when there's nothing to format.
function M.format(lines, max)
  max = max or 40
  if not lines[1] then return nil end
  for i = 1, #lines do
    lines[i] = lines[i]:gsub("\r$", "")
  end

  -- Start with a blank line so the grid isn't flush against the Results winbar.
  local out, i, n, found = { "" }, 1, #lines, false
  while i <= n do
    local line, nxt = lines[i], lines[i + 1]
    -- A result set starts with a header line followed by a dashes line with
    -- the same number of separators.
    if nxt and nxt:match("^%-[%-" .. SEP .. "]*$") and count_sep(line) == count_sep(nxt) then
      found = true
      local ncol = count_sep(nxt) + 1
      local headers = split(line)
      local rows = {}
      i = i + 2
      while i <= n do
        local l = lines[i]
        if l == "" and (is_rows_affected(lines[i + 1]) or i == n) then break end
        if ncol == 1 then
          rows[#rows + 1] = { l }
          i = i + 1
        else
          if not l:find(SEP, 1, true) then break end -- not a row: end of result set
          local buf = l
          i = i + 1
          while count_sep(buf) < ncol - 1 and i <= n do
            buf = buf .. "\n" .. lines[i]
            i = i + 1
          end
          rows[#rows + 1] = split(buf)
        end
      end
      render(headers, rows, max, out)
    else
      out[#out + 1] = line
      i = i + 1
    end
  end
  return found and out or nil
end

function M.format_buffer(buf)
  if not vim.api.nvim_buf_is_valid(buf) then return end
  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  -- Only touch raw sqlcmd output (contains the separator).
  local raw = false
  for i = 1, math.min(#lines, 50) do
    if lines[i]:find(SEP, 1, true) then raw = true break end
  end
  if not raw then return end

  local out = M.format(lines, vim.g.dbout_max_col_width or 40)
  if not out then return end
  local mod = vim.bo[buf].modifiable
  vim.bo[buf].modifiable = true
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, out)
  vim.bo[buf].modified = false
  vim.bo[buf].modifiable = mod
end

---------------------------------------------------------------------------
-- Horizontal scrollbar (rendered in the Results winbar, clickable)
---------------------------------------------------------------------------

-- Widest line in the buffer (display cells), cached per changedtick.
local width_cache = {}
local function buf_width(buf)
  local tick = vim.api.nvim_buf_get_changedtick(buf)
  local c = width_cache[buf]
  if c and c.tick == tick then return c.width end
  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  local best, besti = 0, nil
  for i = 1, #lines do
    if #lines[i] > best then best, besti = #lines[i], i end
  end
  local width = besti and vim.fn.strdisplaywidth(lines[besti]) or 0
  width_cache[buf] = { tick = tick, width = width }
  return width
end

-- Scroll geometry for a window: nil when everything fits.
local function geometry(win, label_len)
  local buf = vim.api.nvim_win_get_buf(win)
  local info = vim.fn.getwininfo(win)[1]
  local view = info.width - info.textoff
  local total = buf_width(buf)
  if total <= view then return nil end
  local barw = math.min(999, info.width - label_len - 6)
  if barw < 10 then return nil end
  local range = total - view
  local thumb = math.max(1, math.floor(barw * view / total))
  local leftcol = vim.api.nvim_win_call(win, function() return vim.fn.winsaveview().leftcol end)
  return { barw = barw, range = range, thumb = thumb, leftcol = math.min(leftcol, range) }
end

local LABEL_PAD = 2

--- Winbar contents for a dbout window: title plus a clickable scrollbar.
--- Evaluated in the window's context (lualine renders winbars per window).
function M.winbar(title)
  local win = vim.api.nvim_get_current_win()
  local g = geometry(win, #title + LABEL_PAD)
  if not g then return "%=" .. title .. "%=" end
  local pos = math.floor((g.barw - g.thumb) * g.leftcol / g.range + 0.5)
  local parts = { " ", title, " " }
  for i = 1, g.barw do
    local ch = (i > pos and i <= pos + g.thumb) and "█" or "─"
    -- minwid encodes window id and segment so the click knows both.
    parts[#parts + 1] = ("%%%d@v:lua.DboutHScrollClick@%s%%X"):format(win * 1000 + i, ch)
  end
  parts[#parts + 1] = (" %3d%%%%"):format(math.floor(100 * g.leftcol / g.range + 0.5))
  return table.concat(parts)
end

local function refresh_winbar()
  local ok, lualine = pcall(require, "lualine")
  if ok then lualine.refresh({ place = { "winbar" } }) end
end

local function set_leftcol(win, leftcol)
  vim.api.nvim_win_call(win, function() vim.fn.winrestview({ leftcol = leftcol }) end)
  refresh_winbar()
end

-- Click on segment i: centre the thumb there.
function _G.DboutHScrollClick(minwid, _, button)
  if button ~= "l" then return end
  local win, i = math.floor(minwid / 1000), minwid % 1000
  if not vim.api.nvim_win_is_valid(win) then return end
  local g = geometry(win, #"Results" + LABEL_PAD)
  if not g then return end
  local frac = (i - 1 - g.thumb / 2) / math.max(1, g.barw - g.thumb)
  set_leftcol(win, math.floor(math.max(0, math.min(1, frac)) * g.range + 0.5))
end

-- Half a screen left (-1) or right (1), like <C-u>/<C-d> but sideways.
function M.half_page(dir)
  local win = vim.api.nvim_get_current_win()
  local info = vim.fn.getwininfo(win)[1]
  local half = math.max(1, math.floor((info.width - info.textoff) / 2)) * vim.v.count1
  local total = buf_width(vim.api.nvim_win_get_buf(win))
  local view = vim.fn.winsaveview()
  local max_left = math.max(0, total - (info.width - info.textoff))
  local leftcol = math.max(0, math.min(max_left, view.leftcol + dir * half))
  -- Keep the cursor's screen column, like <C-d> keeps its screen row.
  local curcol = vim.fn.virtcol(".") - view.leftcol
  vim.fn.winrestview({ leftcol = leftcol })
  vim.cmd("normal! " .. math.max(1, leftcol + curcol) .. "|")
  vim.fn.winrestview({ leftcol = leftcol })
  refresh_winbar()
end

function M.setup()
  local group = vim.api.nvim_create_augroup("dbout_grid", { clear = true })
  vim.api.nvim_create_autocmd("BufReadPost", {
    group = group,
    pattern = "*.dbout",
    callback = function(args) M.format_buffer(args.buf) end,
  })
  vim.api.nvim_create_autocmd("FileType", {
    group = group,
    pattern = "dbout",
    callback = function(args)
      vim.wo.wrap = false
      vim.wo.cursorline = true
      local function map(lhs, dir, desc)
        vim.keymap.set("n", lhs, function() M.half_page(dir) end, { buffer = args.buf, desc = desc })
      end
      map("<C-l>", 1, "Scroll half a screen right")
      map("<C-h>", -1, "Scroll half a screen left")
      map("L", 1, "Scroll half a screen right")
      map("H", -1, "Scroll half a screen left")
    end,
  })
  -- Keep the scrollbar in sync with scrolling and resizing.
  vim.api.nvim_create_autocmd({ "WinScrolled", "WinResized" }, {
    group = group,
    callback = function()
      for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
        if vim.bo[vim.api.nvim_win_get_buf(w)].filetype == "dbout" then
          refresh_winbar()
          return
        end
      end
    end,
  })
end

return M
