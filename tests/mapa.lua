-- Mapa do código (scripts/mapa.lua): em dia com lua/custom/ e lendo certo
local H = ...
local ok, section, root = H.ok, H.section, vim.fs.normalize(H.root)
local Mapa = dofile(root .. "/scripts/mapa.lua")

---------------------------------------------------------------
section("Mapa do código (docs/mapa/)")
local old = Mapa.outdated(root)
ok(
  #old == 0,
  "docs/mapa/ está em dia",
  table.concat(old, ", ") .. "\n    gere de novo: nvim --headless -u NONE -l scripts/mapa.lua"
)

local mods = Mapa.scan(root)
local tor = mods["custom.rede.tor"] or { users = {}, tests = {} }
ok(vim.tbl_contains(tor.users, "lua/custom/rede/init.lua"), "acha quem usa o módulo", vim.inspect(tor.users))
ok(vim.tbl_contains(tor.tests, "tests/rede.lua"), "acha os testes que citam o módulo", vim.inspect(tor.tests))
local empty = {}
for name, m in pairs(mods) do
  if m.summary == "" then
    empty[#empty + 1] = name
  end
end
ok(#empty == 0, "todo módulo começa com um comentário dizendo o que faz", table.concat(empty, ", "))

local fns = Mapa.functions("-- Abre a tela.\n-- (detalhe)\nfunction M.open(a, b)\nend\nlocal function x() end\n")
ok(
  #fns == 1 and fns[1].name == "open" and fns[1].args == "(a, b)" and fns[1].doc == "Abre a tela.",
  "funções públicas"
)
ok(
  Mapa.summary("------\n-- TÍTULO\n--\n-- O que faz.\n------\nlocal M") == "TÍTULO: O que faz.",
  "resumo do cabeçalho"
)
