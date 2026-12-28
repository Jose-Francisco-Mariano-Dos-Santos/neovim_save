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
------------------------------------------------------------------
local M = {}

-- pasta docs/guias/ desta config (este arquivo é lua/custom/interface/guias.lua)
local here = vim.fs.normalize(debug.getinfo(1, "S").source:sub(2))
M.dir = vim.fs.dirname(vim.fs.dirname(vim.fs.dirname(vim.fs.dirname(here)))) .. "/docs/guias"
M.index = "00-indice.md"

--- os guias, em ordem (nomes de arquivo)
function M.list()
  local files = vim.fn.glob(M.dir .. "/*.md", false, true)
  table.sort(files)
  return vim.tbl_map(vim.fs.basename, files)
end

--- abre um guia (sem nome = o índice) numa aba nova
function M.open(name)
  name = (name and name ~= "") and name or M.index
  if not name:match("%.md$") then
    name = name .. ".md"
  end
  local file = M.dir .. "/" .. name
  if not vim.uv.fs_stat(file) then
    return vim.notify("Guia não encontrado: " .. name, vim.log.levels.WARN, { title = "Guias" })
  end
  vim.cmd.tabedit(vim.fn.fnameescape(file))
end

return M
