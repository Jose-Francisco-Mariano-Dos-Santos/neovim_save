-- Plugins do LazyVim desativados. Para reativar qualquer um, apague a linha.
-- Os substitutos ficam em lua/plugins/editor.lua.
return {
  -- ==========================================
  -- 1. INTERFACE
  -- ==========================================
  { "folke/todo-comments.nvim", enabled = false },
  { "nvim-mini/mini.ai", enabled = false }, -- text objects extras (difícil de decorar)
  { "catppuccin/nvim", name = "catppuccin", enabled = false }, -- tema não usado (o ativo é tokyonight)
  -- treesitter-context: removido de lazyvim.json -> substituto: breadcrumbs (navic) na lualine
  { "folke/persistence.nvim", enabled = false }, -- sessões (<leader>qs) — sem substituto, a pedido

  -- ==========================================
  -- 2. FERRAMENTAS
  -- ==========================================
  { "MagicDuck/grug-far.nvim", enabled = false }, -- substituto: <leader>sr (rg + quickfix + :cdo)
  { "folke/flash.nvim", enabled = false }, -- substituto: busca nativa / e f/t
  { "Civitasv/cmake-tools.nvim", enabled = false }, -- substituto: <leader>m* (lua/custom/codigo/cmake.lua)
  { "folke/trouble.nvim", enabled = false }, -- substituto: <leader>xx/<leader>xX (snacks picker)
}
