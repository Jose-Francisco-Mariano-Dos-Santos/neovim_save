-- Interface: tabelas em comentários e links markdown (lua/custom/interface/{tabelas,links}.lua)
local H = ...
local ok, section, tmp = H.ok, H.section, H.tmp
local T = require("custom.interface.tabelas")
local L = require("custom.interface.links")

---------------------------------------------------------------
section("Tabelas em comentários (funções puras)")
ok(vim.deep_equal(T.cells("| a | b \\| c |"), { "a", "b \\| c" }), "barra escapada não divide a célula")
ok(vim.deep_equal(T.delimiter("|:--|--:|:-:|"), { "left", "right", "center" }), "alinhamento pela linha separadora")
ok(T.delimiter("| a | b |") == nil, "linha comum não é separadora")
ok(T.split("  // | a |") == "  // ", "prefixo de comentário //")
ok(T.split("let f = |x| x + 1;") == nil, "closure de Rust não vira tabela")
local yes = function()
  return true
end
local lines = {
  "-- | Tipo | Bytes |",
  "-- |---|---:|",
  "-- | int | 4 |",
  "local x = 1",
  "# | a | b |",
  "# | sem separador |",
}
local blocks = T.find(lines, yes)
ok(#blocks == 1 and blocks[1].first == 0 and blocks[1].last == 2, "acha só a tabela com separador", vim.inspect(blocks))
local lay = T.layout(blocks[1])
local function text(chunks)
  return table.concat(vim.tbl_map(function(c)
    return c[1]
  end, chunks))
end
ok(text(lay[1]) == "╭──────┬───────╮", "borda de cima", text(lay[1]))
ok(text(lay[4]) == "│ int  │     4 │", "colunas alinhadas (número à direita)", text(lay[4]))
ok(#T.find(lines, function()
  return false
end) == 0, "fora de comentário não desenha")

---------------------------------------------------------------
section("Links markdown")
ok(L.slug("Por que isso existe?") == "por-que-isso-existe", "âncora no padrão do GitHub")
ok(L.slug("Tipos e Memória `int` ##") == "tipos-e-memória-int", "acento fica, pontuação sai", L.slug("Tipos e Memória `int` ##"))
local line = "Veja [aqui](#x) e [b](b.md#y) e https://example.com/a."
ok(L.at(line, 7) == "#x", "link sob o cursor")
ok(L.at(line, 21) == "b.md#y", "segundo link na mesma linha")
ok(L.at(line, 3) == nil, "fora de link")
ok(L.at(line, 40) == "https://example.com/a.", "URL solta", L.at(line, 40))
local p = L.parse("sub/b.md#L12", "/x/y")
ok(p.path == "/x/y/sub/b.md" and p.line == 12 and not p.anchor, "caminho relativo e #L12", vim.inspect(p))
ok(L.parse("https://a.b").url == "https://a.b", "URL vai para o navegador")
local md = { "# A", "```", "# não é título", "```", "## Dup", "## Dup" }
ok(L.heading(md, "dup-1") == 6, "título repetido ganha -1")
ok(L.heading(md, "não-é-título") == nil, "dentro de bloco de código não conta")

local dir = tmp .. "/links"
vim.fn.mkdir(dir, "p")
vim.fn.writefile({ "# B", "", "## Seção Dois", "fim" }, dir .. "/b.md")
vim.fn.writefile({ "[ir](b.md#seção-dois)" }, dir .. "/a.md")
vim.cmd.edit(dir .. "/a.md")
vim.api.nvim_win_set_cursor(0, { 1, 2 })
ok(L.under_cursor() and vim.fn.expand("%:t") == "b.md" and vim.fn.line(".") == 3, "segue para outro arquivo e título")
vim.cmd("%bwipeout!")
