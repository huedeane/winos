-- Expand one SQL Server entry with `all_databases = true` into one dadbod-ui
-- connection per user database on that server (Windows auth via sqlcmd -E).
--   { name = "sql101", server = "HOST.domain.com:1433", all_databases = true }
-- Produces "sql101/DbName" entries. Runs once when DBUI first loads.
return function(entry)
  local host, port = entry.server:match("^(.-):(%d+)$")
  host = host or entry.server
  local target = port and (host .. "," .. port) or host

  local res = vim.system({
    "sqlcmd", "-S", target, "-E", "-l", "5", "-h-1", "-W",
    "-Q", "SET NOCOUNT ON; SELECT name FROM sys.databases WHERE database_id > 4 AND state = 0 ORDER BY name",
  }, { text = true }):wait(15000)

  if res.code ~= 0 then
    vim.notify(("dadbod: couldn't list databases on %s (VPN?)"):format(entry.server), vim.log.levels.WARN)
    return {}
  end

  local base = "sqlserver://" .. entry.server .. "/"
  local suffix = entry.params and ("?" .. entry.params) or ""
  local out = {}
  for line in res.stdout:gmatch("[^\r\n]+") do
    local name = vim.trim(line)
    if name ~= "" then
      table.insert(out, { name = entry.name .. "/" .. name, url = base .. name .. suffix })
    end
  end
  return out
end
