-- Database UI (SSMS-style sidebar). Connections are added with :DBUIAddConnection
-- and stored outside this repo; never put passwords in this file.

-- sqlcmd pads every column to its declared width, so wide tables produce
-- gigabytes of spaces (SELECT * FROM websites: 6.2 GB -> 31 MB with -W).
-- Whenever dadbod's sqlserver adapter is sourced (it's an autoload file, so
-- this is independent of plugin load order), redefine input() to trim the
-- output and separate columns with \x1f (unit separator). config/dbout_grid
-- then rebuilds that into an aligned grid in the .dbout buffer.
vim.api.nvim_create_autocmd("SourcePost", {
  group = vim.api.nvim_create_augroup("dadbod_sqlserver_trim", { clear = true }),
  callback = function(args)
    if not args.match:gsub("\\", "/"):match("autoload/db/adapter/sqlserver%.vim$") then return end
    vim.cmd([[
      function! db#adapter#sqlserver#input(url, in) abort
        return db#adapter#sqlserver#interactive(a:url) + ['-W', '-s', "\x1f", '-i', a:in]
      endfunction
    ]])
  end,
})
require("config.dbout_grid").setup()

return {
  {
    "vim-dadbod",
    cmd = { "DB" },
    dep_of = { "vim-dadbod-ui", "vim-dadbod-completion" },
  },
  {
    "vim-dadbod-completion",
    ft = { "sql", "mysql", "plsql" },
    on_require = "vim_dadbod_completion",
  },
  {
    "vim-dadbod-ui",
    cmd = { "DBUI", "DBUIToggle", "DBUIAddConnection", "DBUIFindBuffer" },
    keys = {
      { "<leader>D", "<cmd>DBUIToggle<cr>", desc = "Database UI (dadbod)" },
    },
    before = function()
      vim.g.db_ui_use_nerd_fonts = 1
      vim.g.db_ui_use_nvim_notify = 1 -- route "[DBUI] Executing query..." etc. through vim.notify (noice/nvim-notify)
      vim.g.db_ui_save_location = vim.fn.stdpath("data") .. "/db_ui"

      -- Connections live outside the repo: AppData/Local/nvim-data/dbs.lua
      -- (template: lua/config/dbs.example.lua)
      local path = vim.fn.stdpath("data") .. "/dbs.lua"
      local ok, dbs = false, nil
      if vim.uv.fs_stat(path) then
        ok, dbs = pcall(dofile, path)
        if not ok then vim.notify("dbs.lua: " .. tostring(dbs), vim.log.levels.ERROR) end
      end
      if ok and type(dbs) == "table" then
        local expanded = {}
        for _, db in ipairs(dbs) do
          if db.all_databases then
            vim.list_extend(expanded, require("config.dbs_discover")(db))
          else
            if type(db.url) == "function" then db.url = db.url() end
            table.insert(expanded, db)
          end
        end
        vim.g.dbs = expanded
      end
    end,
  },
}
