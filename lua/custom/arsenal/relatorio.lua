------------------------------------------------------------------
-- RELATÓRIO DO ARSENAL: quantas ferramentas de um time estão prontas neste PC e
-- a lista, por categoria, do que está instalado e do que falta.
--
--   M.counts(team)   prontas, total, e o mesmo por categoria (o painel usa)
--   M.report(team)   as linhas em markdown
--   M.show(team)     numa janela   (:RedTeam report, :BlueTeam report, R no painel)
------------------------------------------------------------------
local M = {}
local Catalogo = require("custom.arsenal.catalogo")
local Instalacao = require("custom.arsenal.instalacao")

--- Quantas ferramentas do time já estão neste PC.
---@return integer have, integer total, table<string, {have: integer, total: integer}> by_section, table<table, string> states estado de cada ferramenta
function M.counts(team)
  local have, total, by_section, states = 0, 0, {}, {}
  Catalogo.each(team, function(section, t)
    local s = by_section[section] or { have = 0, total = 0 }
    by_section[section] = s
    states[t] = Instalacao.status(t)
    local n = states[t] == "installed" and 1 or 0
    s.have, s.total = s.have + n, s.total + 1
    have, total = have + n, total + 1
  end)
  return have, total, by_section, states
end

--- Relatório em markdown do que está pronto e do que falta, por categoria.
---@return string[] linhas
function M.report(team)
  local have, total, by_section, states = M.counts(team)
  local out = { ("# %s — %d de %d ferramentas prontas"):format(team.title, have, total) }
  local current
  Catalogo.each(team, function(section, t)
    if section ~= current then
      current = section
      local s = by_section[section]
      vim.list_extend(out, { "", ("## %s (%d/%d)"):format(section, s.have, s.total) })
    end
    local mark = states[t] == "installed" and "x" or " "
    out[#out + 1] = ("- [%s] %-20s %s"):format(mark, t.name, t.desc)
  end)
  return out
end

--- Mostra o relatório numa janela de leitura (markdown).
function M.show(team)
  require("custom.servidores.executar_com_previa").explain(team.title .. " · o que está pronto", M.report(team))
end

return M
