-- Painel de atalhos próprio (lua/custom/interface/atalhos/)
local H = ...
local ok, section = H.ok, H.section

section("Atalhos: módulo e grupos carregam")
local A = require("custom.interface.atalhos")
local G = require("custom.interface.atalhos.grupos")
ok(type(A.open) == "function" and type(A.setup) == "function", "init tem open() e setup()")
ok(type(G.groups) == "table" and G.groups["<leader>ki"], "grupos.lua tem a tabela (inclui <leader>ki)")
ok(type(G.label) == "function", "grupos.label() existe")

section("Atalhos: setup mapeia o <leader> e define destaques")
vim.g.mapleader = " "
A.setup()
local d = vim.fn.maparg(" ", "n", false, true)
ok(d and d.desc == "Atalhos (painel)", "o <leader> (espaço) abre o painel", d and d.desc)
ok(vim.fn.hlexists("AtalhosCyan") == 1, "destaque AtalhosCyan definido")

section("Atalhos: coleta por prefixo (motor)")
-- cria atalhos de teste sob um prefixo improvável
local tc = function(s)
  return vim.api.nvim_replace_termcodes(s, true, true, true)
end
vim.keymap.set("n", "<leader>zza", function() end, { desc = "Teste A" })
vim.keymap.set("n", "<leader>zzb", function() end, { desc = "Teste B" })
local items, exact = A._collect(A._norm("<leader>zz"), "n")
ok(#items == 2, "coleta 2 atalhos sob <leader>zz", #items)
ok(not exact, "não há atalho exato em <leader>zz")
-- um nível acima: <leader>z deve ver 'z' como subgrupo (há <leader>zz*)
local up = A._collect(A._norm("<leader>z"), "n")
local saw_group = false
for _, it in ipairs(up) do
  if it.key == "z" and it.kind == "group" then
    saw_group = true
  end
end
ok(saw_group, "nível acima enxerga 'z' como subgrupo")
vim.keymap.del("n", "<leader>zza")
vim.keymap.del("n", "<leader>zzb")
