return {
  "ts_ls",
  lsp = {
    filetypes = {
      'javascript',
      'javascriptreact',
      'javascript.jsx',
      'typescript',
      'typescriptreact',
      'typescript.tsx',
    },
    -- Outside a project with node_modules/typescript, point the server at the
    -- global `npm i -g typescript` (install.ps1); nix's wrapper did this on NixOS.
    before_init = function(params, config)
      local root = config.root_dir or vim.fn.getcwd()
      if vim.uv.fs_stat(root .. "/node_modules/typescript/lib") then
        return
      end
      local tsc = vim.fn.exepath("tsc")
      if tsc == "" then
        return
      end
      local lib = vim.fs.joinpath(vim.fs.dirname(tsc), "node_modules", "typescript", "lib")
      if vim.uv.fs_stat(lib) then
        params.initializationOptions = vim.tbl_deep_extend("force", params.initializationOptions or {},
          { tsserver = { path = lib } })
      end
    end,
    settings = {
      typescript = {
        inlayHints = {
          includeInlayParameterNameHints = 'all',
          includeInlayFunctionParameterTypeHints = true,
          includeInlayVariableTypeHints = true,
        },
      },
      javascript = {
        inlayHints = {
          includeInlayParameterNameHints = 'all',
          includeInlayFunctionParameterTypeHints = true,
          includeInlayVariableTypeHints = true,
        },
      },
    },
  },
}
