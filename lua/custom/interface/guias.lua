------------------------------------------------------------------
-- GUIAS: páginas "como fazer" por objetivo (docs/guias/*.md desta config),
-- do zero ao resultado, com ideias de como mostrar o que foi feito.
--
--   :Guias [arquivo] · <leader>Ug · h na tela inicial   → abre numa aba
--
-- Os links entre os guias seguem com <CR> (links_markdown.lua) e as tabelas aparecem
-- desenhadas (render-markdown). Os guias têm todo o detalhe; o README é só a
-- vitrine + cola de atalhos. Estrutura de um guia: título → [← Índice] →
-- "Você vai precisar / No fim você sabe" → atalhos → receitas → problemas
-- comuns → ideias para mostrar → rodapé "← anterior · Índice · próximo →".
-- Guia novo: crie docs/guias/NN-tema.md, ponha o link no 00-indice.md e ajuste o
-- rodapé do anterior (o teste confere links, âncoras, atalhos e índice).
--
-- MANUAL (docs/manual/<assunto>/NN-tema.md): o uso completo de cada ferramenta que os
-- painéis usam por baixo (gdb, strace, psql, ssh, kubectl…), uma pasta por assunto.
--   :Manual [assunto/página] · <leader>Um               → abre numa aba
-- Página nova: crie o arquivo na pasta do assunto e ponha o link no 00-indice.md do
-- manual (o mesmo teste confere).
------------------------------------------------------------------
local M = {}

-- pasta docs/guias/ desta config (este arquivo é lua/custom/interface/guias.lua)
local here = vim.fs.normalize(debug.getinfo(1, "S").source:sub(2))
local docs = vim.fs.dirname(vim.fs.dirname(vim.fs.dirname(vim.fs.dirname(here)))) .. "/docs"
M.dir = docs .. "/guias"
M.manual_dir = docs .. "/manual"
M.index = "00-indice.md" -- o mesmo nome nas duas pastas

--- os guias, em ordem (nomes de arquivo)
function M.list()
  local files = vim.fn.glob(M.dir .. "/*.md", false, true)
  table.sort(files)
  return vim.tbl_map(vim.fs.basename, files)
end

--- as páginas do manual, o índice primeiro (caminho a partir de docs/manual/: "rede/02-tuneis.md")
function M.manual_list()
  local files = vim.fn.glob(M.manual_dir .. "/*/*.md", false, true)
  table.sort(files)
  local names = vim.tbl_map(function(f)
    return vim.fs.basename(vim.fs.dirname(f)) .. "/" .. vim.fs.basename(f)
  end, files)
  table.insert(names, 1, M.index)
  return names
end

local function open(dir, name, title)
  name = (name and name ~= "") and name or M.index
  if not name:match("%.md$") then
    name = name .. ".md"
  end
  local file = dir .. "/" .. name
  if not vim.uv.fs_stat(file) then
    return vim.notify("Página não encontrada: " .. name, vim.log.levels.WARN, { title = title })
  end
  vim.cmd.tabedit(vim.fn.fnameescape(file))
end

--- abre um guia (sem nome = o índice) numa aba nova
function M.open(name)
  open(M.dir, name, "Guias")
end

--- abre uma página do manual (sem nome = o índice) numa aba nova
function M.manual(name)
  open(M.manual_dir, name, "Manual")
end

return M
