-- vim-dadbod-ui connections.
-- Copy this file to %LOCALAPPDATA%\nvim-data\dbs.lua and fill in your own values.
-- That folder is outside the dotfiles repo, so it can't be committed.
-- Never write a password here: read it from an environment variable instead.

return {
  -- Windows auth (uses your Windows login, no password needed)
  { name = "dev", url = "sqlserver://SERVER_NAME/DATABASE_NAME" },

  -- Every database on a server, one sidebar entry each (needs VPN at DBUI open).
  -- Host:port must match the Windows Credential Manager entry exactly.
  -- { name = "sql101", server = "SERVER_NAME.domain.com:1433", all_databases = true },
  -- Add params = "trustServerCertificate=true" if you get certificate errors.

  -- Named instance (e.g. SQLEXPRESS)
  -- { name = "local", url = "sqlserver://localhost\\SQLEXPRESS/DATABASE_NAME" },

  -- SQL login: password comes from an env var you set yourself, e.g.
  --   [Environment]::SetEnvironmentVariable("DB_DEV_PASS", "...", "User")
  -- {
  --   name = "dev-sql-login",
  --   url = function()
  --     return "sqlserver://USERNAME:" .. vim.uri_encode(os.getenv("DB_DEV_PASS") or "", "rfc2396")
  --       .. "@SERVER_NAME/DATABASE_NAME"
  --   end,
  -- },
}
