-- Options are automatically loaded before lazy.nvim startup
-- Default options that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/options.lua
-- Add any additional options here

-- Clipboard do sistema sempre (inclusive via SSH).
-- Definido aqui (e não no init.lua) para o LazyVim adiar a detecção do
-- provider de clipboard (xclip/wl-copy) para depois do startup.
vim.opt.clipboard = "unnamedplus"

-- UI, queries do tree-sitter, Blade e comandos (:Template, :Snippets, :LiveServer...).
-- Ver o motivo de não usar `init` de plugins no topo do arquivo.
require("custom.base.inicializacao")
