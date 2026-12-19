-- The file name is the config name, the one passed to vim.lsp.enable().
-- sqruff: SQL linter, installed by populate.sh with cargo install
---@type vim.lsp.Config
return {
  cmd = { "sqruff", "lsp" },
  filetypes = { "sql" },
  root_markers = { ".sqruff", ".git" },
}
