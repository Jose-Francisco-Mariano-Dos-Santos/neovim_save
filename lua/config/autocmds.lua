-- Autocmds are automatically loaded on the VeryLazy event
-- Default autocmds that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/autocmds.lua
--
-- Add any additional autocmds here
-- with `vim.api.nvim_create_autocmd`
--
-- Or remove existing autocmds by their group name (which is prefixed with `lazyvim_` for the defaults)
-- e.g. vim.api.nvim_del_augroup_by_name("lazyvim_wrap_spell")

-- Painel de atalhos próprio (lua/custom/interface/atalhos/), que substitui o
-- which-key neste branch. Agendado para o fim do tick do VeryLazy, depois que o
-- LazyVim termina de carregar os seus próprios atalhos (senão o mapa do <leader>
-- é sobrescrito).
vim.schedule(function()
  require("custom.interface.atalhos").setup()
end)
