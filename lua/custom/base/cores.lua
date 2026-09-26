------------------------------------------------------------------
-- Núcleos de CPU para tarefas pesadas (indexação do clangd, build do CMake).
-- Usa todos quando há 1-2 núcleos (o clangd já indexa em prioridade baixa);
-- acima disso deixa 1 livre para o editor continuar responsivo.
------------------------------------------------------------------
local M = {}

function M.total()
  return vim.uv.available_parallelism()
end

function M.jobs()
  local n = M.total()
  return n <= 2 and n or n - 1
end

function M.describe()
  return ("%d de %d núcleo(s)"):format(M.jobs(), M.total())
end

return M
