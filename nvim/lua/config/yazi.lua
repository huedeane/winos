-- Yazi in a floating terminal, used to pick Neovim's root (working directory).
--   q      quit: Neovim :cd's to the folder yazi was in (neo-tree follows the new root)
--   Enter  open the file(s) under the cursor / selected in Neovim instead (root unchanged)
--   Q      quit without changing anything
-- Uses yazi's --cwd-file / --chooser-file, so no plugin is needed.
local M = {}

local function read_and_remove(path)
  local f = io.open(path, "r")
  if not f then return nil end
  local s = f:read("*a")
  f:close()
  os.remove(path)
  s = s and vim.trim(s) or ""
  return s ~= "" and s or nil
end

function M.open()
  local cwd_file = vim.fn.tempname()
  local chooser_file = vim.fn.tempname()

  -- Start in the current file's folder, else the current root.
  local start = vim.fn.expand("%:p:h")
  if start == "" or vim.fn.isdirectory(start) == 0 then start = vim.uv.cwd() or "." end

  local buf = vim.api.nvim_create_buf(false, true)
  local width = math.floor(vim.o.columns * 0.9)
  local height = math.floor(vim.o.lines * 0.85)
  local win = vim.api.nvim_open_win(buf, true, {
    relative = "editor",
    width = width,
    height = height,
    row = math.floor((vim.o.lines - height) / 2),
    col = math.floor((vim.o.columns - width) / 2),
    border = "rounded",
    title = " yazi  q: set root · Enter: open file · Q: cancel ",
    title_pos = "center",
  })

  vim.fn.jobstart({ "yazi", start, "--cwd-file=" .. cwd_file, "--chooser-file=" .. chooser_file }, {
    term = true,
    on_exit = function()
      vim.schedule(function()
        if vim.api.nvim_win_is_valid(win) then vim.api.nvim_win_close(win, true) end
        if vim.api.nvim_buf_is_valid(buf) then vim.api.nvim_buf_delete(buf, { force = true }) end

        local chosen = read_and_remove(chooser_file)
        local dir = read_and_remove(cwd_file)
        if chosen then
          for line in chosen:gmatch("[^\r\n]+") do
            vim.cmd.edit(vim.fn.fnameescape(line))
          end
        elseif dir and vim.fn.isdirectory(dir) == 1 then
          vim.cmd.cd(vim.fn.fnameescape(dir))
          vim.notify("Root: " .. dir)
        end
      end)
    end,
  })
  vim.cmd.startinsert()
end

return M
