return {
  "lualine.nvim",
  load = function(name)
    vim.cmd.packadd(name)
  end,
  after = function(plugin)
    local C = require("catppuccin.palettes").get_palette("frappe")
    local opts = require("catppuccin").options
    local transparent_bg = opts.transparent_background and "NONE" or C.mantle

    -- Centred winbar title per window (shared by active and inactive winbars).
    local function window_title()
      local ft = vim.bo.filetype
      local bufname = vim.api.nvim_buf_get_name(0)
      local title = "Editor"
      if ft == "dbui" then
        title = "Database"
      elseif ft == "dbout" then
        return require("config.dbout_grid").winbar("Results") -- title + clickable h-scrollbar
      elseif bufname:match("neo%-tree filesystem") then
        title = "File System"
      elseif bufname:match("neo%-tree buffers") then
        title = "Buffers"
      elseif bufname:match("^term://") then
        title = "Terminal"
      end
      return "%=" .. title .. "%="
    end
    require('lualine').setup({
      options = {
        icons_enabled = true,
        theme = {
          normal = {
            a = { bg = C.lavender, fg = C.mantle, gui = "bold" },
            b = { bg = C.surface0, fg = C.lavender },
            c = { bg = transparent_bg, fg = C.yellow, gui = "bold" },
            -- x = { fg = C.lavender },
          },
          insert = {
            a = { bg = C.green, fg = C.base, gui = "bold" },
            b = { bg = C.surface0, fg = C.green },
          },
          terminal = {
            a = { bg = C.green, fg = C.base, gui = "bold" },
            b = { bg = C.surface0, fg = C.green },
          },
          command = {
            a = { bg = C.peach, fg = C.base, gui = "bold" },
            b = { bg = C.surface0, fg = C.peach },
          },
          visual = {
            a = { bg = C.mauve, fg = C.base, gui = "bold" },
            b = { bg = C.surface0, fg = C.mauve },
          },
          replace = {
            a = { bg = C.red, fg = C.base, gui = "bold" },
            b = { bg = C.surface0, fg = C.red },
          },
          inactive = {
            a = { bg = transparent_bg, fg = C.blue },
            b = { bg = transparent_bg, fg = C.surface0, gui = "bold" },
            c = { bg = transparent_bg, fg = C.lavender },
          },
        },
        component_separators = { left = '', right = '' },
        section_separators = { left = '', right = '' },
        disabled_filetypes = {
          statusline = {},
          winbar = {},
        },
        ignore_focus = {},
        always_divide_middle = true,
        always_show_tabline = true,
        globalstatus = true,
        refresh = {
          statusline = 1000,
          tabline = 1000,
          winbar = 1000,
          refresh_time = 16, -- ~60fps
          events = {
            'WinEnter',
            'BufEnter',
            'BufWritePost',
            'SessionLoadPost',
            'FileChangedShellPost',
            'VimResized',
            'Filetype',
            'CursorMoved',
            'CursorMovedI',
            'ModeChanged',
          },
        }
      },
      sections = {
        lualine_a = { 'mode' },
        lualine_b = { 'branch', 'filesize', 'diff', 'diagnostics' },
        lualine_c = { 'filename' },
        lualine_x = { '' },
        lualine_y = { 'progress' },
        lualine_z = { 'location' }
      },
      inactive_sections = {
        lualine_a = {},
        lualine_b = {},
        lualine_c = { 'filename' },
        lualine_x = { 'location' },
        lualine_y = {},
        lualine_z = {}
      },
      tabline = {},
      winbar = {
        lualine_a = {},
        lualine_b = {},
        lualine_c = { { window_title } },
        lualine_x = {},
        lualine_y = {},
        lualine_z = {},
      },
      inactive_winbar = {
        lualine_a = {},
        lualine_b = {},
        lualine_c = { { window_title } },
        lualine_x = {},
        lualine_y = {},
        lualine_z = {},
      },
      extensions = {}
    })
  end,
}
