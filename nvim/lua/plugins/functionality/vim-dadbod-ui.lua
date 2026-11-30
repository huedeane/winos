-- Database UI (SSMS-style sidebar). Connections are added with :DBUIAddConnection
-- and stored outside this repo; never put passwords in this file.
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
