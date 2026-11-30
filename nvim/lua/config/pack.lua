-- Plugin install (replaces nixCats' startupPlugins / optionalPlugins from nixcats.nix).
-- Uses Neovim 0.12's built-in vim.pack; plugins live in stdpath("data")/site/pack/core/opt.
-- Update with :lua vim.pack.update()

local gh = function(repo) return "https://github.com/" .. repo end

-- startupPlugins: loaded at startup
vim.pack.add({
  gh("BirdeeHub/lze"),
  gh("BirdeeHub/lzextras"),
  { src = gh("catppuccin/nvim"), name = "catppuccin-nvim" },
  gh("MunifTanjim/nui.nvim"),
  gh("rcarriga/nvim-notify"),
  gh("nvim-tree/nvim-web-devicons"),
  gh("nvim-lua/plenary.nvim"), -- neo-tree dependency (nix pulls it in implicitly)
  gh("seblyng/roslyn.nvim"),
}, { confirm = false })

-- optionalPlugins: installed only; lze packadd's them on its triggers
vim.pack.add({
  gh("nvim-lualine/lualine.nvim"),
  gh("lewis6991/gitsigns.nvim"),
  -- A release tag lets blink download its prebuilt fuzzy matcher.
  { src = gh("saghen/blink.cmp"), version = vim.version.range("1.*") },
  { src = gh("nvim-treesitter/nvim-treesitter"), version = "main" },
  gh("nvim-neo-tree/neo-tree.nvim"),
  gh("folke/edgy.nvim"),
  gh("folke/which-key.nvim"),
  gh("ibhagwan/fzf-lua"),
  gh("folke/noice.nvim"),
  gh("stevearc/conform.nvim"),
  gh("akinsho/toggleterm.nvim"),
  gh("luukvbaal/statuscol.nvim"),
  gh("lukas-reineke/indent-blankline.nvim"),
  gh("SmiteshP/nvim-navic"),
  gh("SmiteshP/nvim-navbuddy"),
  gh("neovim/nvim-lspconfig"),
  gh("tpope/vim-dadbod"),
  gh("kristijanhusak/vim-dadbod-ui"),
  gh("kristijanhusak/vim-dadbod-completion"),
}, { confirm = false, load = function() end })
