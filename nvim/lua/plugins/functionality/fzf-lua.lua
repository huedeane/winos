return {
  "fzf-lua",
  after = function()
    local fzf_lua = require("fzf-lua")
    local keymap = require("config.utils").keymap

    -- Diff Check: side-by-side diff of two files, opened in a new tab.
    --   Tab-mark two files            -> diff those two
    --   pick one, current buffer is a file -> diff it against the current buffer
    --   pick one, no file open         -> a second picker asks for the file to compare with
    -- ]c / [c jump between changes, :tabclose when done.
    local function diff_check(first)
      local function is_file_buffer()
        local name = vim.api.nvim_buf_get_name(0)
        return vim.bo.buftype == "" and name ~= "" and vim.fn.filereadable(name) == 1
      end
      local dir = first and vim.fn.fnamemodify(first, ":h") or vim.fn.expand("%:p:h")
      local cwd = (dir ~= "" and vim.fn.isdirectory(dir) == 1) and dir or nil

      fzf_lua.files({
        prompt = first and ("Diff Check vs " .. vim.fn.fnamemodify(first, ":t") .. "> ") or "Diff Check> ",
        cwd = cwd,
        actions = {
          ["default"] = function(selected, opts)
            if not selected or not selected[1] then return end
            local path = require("fzf-lua.path")
            local function resolve(entry)
              local file = path.entry_to_file(entry, opts).path
              if opts.cwd and not path.is_absolute(file) then
                file = path.join({ opts.cwd, file })
              end
              return file
            end
            local function open_pair(a, b)
              vim.cmd("tabedit " .. vim.fn.fnameescape(a))
              vim.cmd("vert diffsplit " .. vim.fn.fnameescape(b))
            end

            if first then
              open_pair(first, resolve(selected[1]))
            elseif #selected >= 2 then
              open_pair(resolve(selected[1]), resolve(selected[2]))
            elseif is_file_buffer() then
              open_pair(vim.api.nvim_buf_get_name(0), resolve(selected[1]))
            else
              local picked = resolve(selected[1])
              vim.schedule(function() diff_check(picked) end)
            end
          end,
        },
      })
    end

    keymap({
      { "n", "<leader>fb", function() fzf_lua.buffers() end,   desc = "Buffer (fzf-lua)" },
      { "n", "<leader>ff", function() fzf_lua.files() end,     desc = "File (fzf-lua)" },
      { "n", "<leader>fF", function() fzf_lua.live_grep() end, desc = "Grep File (fzf-lua)" },
      { "n", "<leader>fd", function() diff_check() end, desc = "Diff Check" },
    })

    fzf_lua.setup({
      "telescope",
      -- Look like standalone fzf: let winos/fzf/fzfrc (FZF_DEFAULT_OPTS_FILE) supply the colors,
      -- borders, labels and pointer/marker instead of Neovim highlight groups / the profile.
      fzf_colors = false,
      fzf_opts = {
        ["--marker"] = false, -- profile sets "+"; fzfrc uses ➤
        ["--gutter"] = false,
        ["--border"] = false, -- fzf-lua defaults to "none"; let fzfrc's rounded " Search " border show
      },
      winopts = {
        border = "none", -- fzfrc draws its own rounded border
      },
      -- Files: same as standalone fzf (winos/fzf/scripts/fzf-file.cmd). fzf itself runs
      -- fzf-preview {} (bat for text, chafa for images) with its own quoting, so plain paths
      -- (no icons) and fzf-lua's previewer off.
      files = {
        previewer = false,
        preview = "fzf-preview {}",
        file_icons = false,
        git_icons = false,
        cwd_prompt = false,
        prompt = " > ",
        fzf_opts = {
          ["--preview-window"] = "right,50%,wrap,<60(up,60%,wrap)",
          ["--preview-label"] = " Preview ",
          ["--preview-border"] = "sharp",
          ["--header-label"] = " File Type ",
          ["--header-border"] = "sharp",
        },
        keymap = {
          fzf = {
            focus = "transform-preview-label(echo  Previewing [{r}] )+transform-header(file --brief {})",
          },
        },
      },
    })
  end,
}
