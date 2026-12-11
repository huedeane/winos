--- Paste that asks what to do when a yanked file already exists in the cwd
-- winos port of nixos smart-paste.yazi: paths split on "\" as well as "/", names compare
-- case-insensitively (NTFS), and "Skip existing" uses PowerShell instead of cp/mv --update=none.

local get_state = ya.sync(function()
	local paths = {}
	for _, file in pairs(cx.yanked) do
		paths[#paths + 1] = tostring(file.url)
	end
	return paths, cx.yanked.is_cut, tostring(cx.active.current.cwd)
end)

local function basename(path)
	return path:match("([^/\\]+)[/\\]*$")
end

local function join(dir, name)
	return dir:gsub("[/\\]+$", "") .. "\\" .. name
end

-- Copies (or moves) the yanked paths that don't exist in $SP_DEST yet. The paths go in through
-- environment variables, so no quoting of file names is needed.
local SKIP_SCRIPT = [[
$ErrorActionPreference = 'Stop'
foreach ($p in $env:SP_SRC -split "`n") {
  $t = Join-Path $env:SP_DEST (Split-Path -Leaf $p)
  if (Test-Path -LiteralPath $t) { continue }
  if ($env:SP_CUT) { Move-Item -LiteralPath $p -Destination $t }
  else { Copy-Item -LiteralPath $p -Destination $t -Recurse }
}
]]

return {
	entry = function()
		local paths, is_cut, cwd = get_state()
		if #paths == 0 then
			return
		end

		local conflicts = {}
		for _, path in ipairs(paths) do
			local dest = join(cwd, basename(path))
			if dest:lower() ~= path:lower() and fs.cha(Url(dest), false) then
				conflicts[#conflicts + 1] = basename(path)
			end
		end
		if #conflicts == 0 then
			return ya.emit("paste", {})
		end

		local what = #conflicts == 1 and ('"' .. conflicts[1] .. '"') or (#conflicts .. " existing files")
		local choice = ya.which({
			cands = {
				{ on = "o", desc = "Overwrite " .. what },
				{ on = "k", desc = "Keep both (rename)" },
				{ on = "s", desc = "Skip existing" },
				{ on = "<Esc>", desc = "Cancel" },
			},
		})

		if choice == 1 then
			ya.emit("paste", { force = true })
		elseif choice == 2 then
			ya.emit("paste", {})
		elseif choice == 3 then
			local out, err = Command("pwsh")
				:arg({ "-NoProfile", "-NonInteractive", "-Command", SKIP_SCRIPT })
				:env("SP_SRC", table.concat(paths, "\n"))
				:env("SP_DEST", cwd)
				:env("SP_CUT", is_cut and "1" or "")
				:stdout(Command.PIPED)
				:stderr(Command.PIPED)
				:output()
			if not out or not out.status.success then
				ya.notify({
					title = "Paste",
					content = err and tostring(err) or out.stderr,
					timeout = 5,
					level = "error",
				})
			elseif is_cut then
				ya.emit("unyank", {})
			end
		end
	end,
}
