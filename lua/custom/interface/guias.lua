------------------------------------------------------------------
-- GUIAS: páginas "como fazer" por objetivo (guias/*.md desta config),
-- do zero ao resultado, com ideias de como mostrar o que foi feito.
--
--   :Guias [arquivo] · <leader>Ug · h na tela inicial   → abre numa aba
--
-- Os links entre os guias seguem com <CR> (links.lua) e as tabelas aparecem
-- desenhadas (render-markdown). Guia novo: crie guias/NN-tema.md e ponha o
-- link no 00-indice.md (o teste confere links e índice).
------------------------------------------------------------------
local M = {}

-- pasta guias/ desta config (este arquivo é lua/custom/interface/guias.lua)
local here = vim.fs.normalize(debug.getinfo(1, "S").source:sub(2))
M.dir = vim.fs.dirname(vim.fs.dirname(vim.fs.dirname(vim.fs.dirname(here)))) .. "/guias"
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
