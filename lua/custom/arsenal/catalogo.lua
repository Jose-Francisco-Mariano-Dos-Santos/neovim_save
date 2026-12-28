------------------------------------------------------------------
-- CATÁLOGO DO ARSENAL: junta os times (red_team.lua, blue_team.lua) e sabe
-- percorrer e conferir a lista de cada um. Não instala nem abre nada.
--
--   M.teams         ids dos times, na ordem em que o painel alterna
--   M.get(id)       o catálogo de um time
--   M.each(team, fn) fn(categoria, ferramenta, id), na ordem da tela
--   M.lint(team)    problemas do catálogo (vazio = tudo certo)
--
-- Campos de cada ferramenta:
--   bin    executável que diz se já está instalada     name   nome na tela
--   desc   o que faz       repo   dono/projeto no GitHub (para conferir o código)
--   run    como abrir: a tela interativa quando tem, senão a ajuda
--   alt    outros nomes do executável (muda conforme quem empacotou)
--   native true = só vale executável compilado: há um script homônimo por aí
--   note   aviso mostrado na prévia, antes de instalar
-- De onde instalar (quem escolhe, por sistema, é instalacao.lua):
--   apt (texto ou lista de nomes) · brew · choco · snap · go · cargo · pipx ·
--   gem · npm · script = { linux =, mac =, needs = "curl" } (do próprio projeto)
-- Casos especiais:
--   data = true + paths   pacote de arquivos, sem executável: vale a pasta
--   web = true            abre no navegador; `run` é o endereço
------------------------------------------------------------------
local M = {}

M.teams = { "red_team", "blue_team" }

--- catálogo de um time: { id, title, key, accent, notice, sections, tools }
function M.get(id)
  return require("custom.arsenal." .. id)
end

--- Percorre as categorias na ordem da tela, chamando fn(categoria, ferramenta, id).
--- É a fonte única de iteração: contagem, painel e relatório usam esta função.
function M.each(team, fn)
  for _, sec in ipairs(team.sections) do
    for _, id in ipairs(sec[2]) do
      fn(sec[1], team.tools[id], id)
    end
  end
end

--- Confere o catálogo de um time e devolve os problemas (vazio = tudo certo).
---@return string[]
function M.lint(team)
  local problems, seen = {}, {}
  M.each(team, function(_, t, id)
    if not t then
      problems[#problems + 1] = id .. ": na categoria mas não existe em tools"
      return
    end
    if seen[id] then
      problems[#problems + 1] = id .. ": em duas categorias"
    end
    seen[id] = true
    for _, field in ipairs({ "bin", "name", "desc", "repo", "run" }) do
      if type(t[field]) ~= "string" or t[field] == "" then
        problems[#problems + 1] = id .. ": falta " .. field
      end
    end
    if type(t.repo) == "string" and not t.repo:match("^[%w._-]+/[%w._-]+$") then
      problems[#problems + 1] = id .. ": repo fora do formato dono/projeto"
    end
  end)
  for id in pairs(team.tools) do
    if not seen[id] then
      problems[#problems + 1] = id .. ": existe em tools mas fora de toda categoria"
    end
  end
  return problems
end

return M
