return {
  "taplo",
  lsp = {
    filetypes = { 'toml' },
    settings = {
      evenBetterToml = {
        formatter = {
          arrayAutoExpand = false,
          inlineTableExpand = false,
          arrayAutoCollapse = true,
          columnWidth = 120,
        },
      },
    },
  },
}
