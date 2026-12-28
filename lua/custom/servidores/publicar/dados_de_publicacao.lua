------------------------------------------------------------------
-- PUBLICAR · COMUM: dados de stack/deploy no servers.json e peças usadas
-- por preparar, stack, deploy e oracle.
------------------------------------------------------------------
local M = {}
local Dados = require("custom.servidores.dados_salvos")
local Remotos = require("custom.servidores.gerenciar_servidores")

--- aspas POSIX para o que roda no SERVIDOR (sempre bash, qualquer que seja o seu PC)
function M.sh(s)
  return "'" .. tostring(s):gsub("'", [['\'']]) .. "'"
end

--- " · servidor" para títulos
function M.where(server)
  return server and (" · " .. server.name) or ""
end

---------------------------------------------------------------
-- Dados (servers.json)
---------------------------------------------------------------
--- st.tirar = { postgres = true }: desmarcado de propósito neste PC (diferente
--- de "este PC não sabia que o servidor tem"); ver containers_do_servidor.compare
function M.stack_of(name)
  for _, st in ipairs(Dados.load().stacks) do
    if st.server == name then
      return st
    end
  end
  return { server = name, email = "" }
end

function M.save_stack(st)
  local data = Dados.load()
  data.stacks = vim.tbl_filter(function(x)
    return x.server ~= st.server
  end, data.stacks)
  data.stacks[#data.stacks + 1] = st
  Dados.save(data)
end

function M.deploys_of(server_name)
  return vim.tbl_filter(function(d)
    return d.server == server_name
  end, Dados.load().deploys)
end

function M.save_deploy(d)
  local data = Dados.load()
  data.deploys = vim.tbl_filter(function(x)
    return not (x.name == d.name and x.server == d.server)
  end, data.deploys)
  data.deploys[#data.deploys + 1] = d
  Dados.save(data)
end

function M.remove_deploy(d)
  local data = Dados.load()
  data.deploys = vim.tbl_filter(function(x)
    return not (x.name == d.name and x.server == d.server)
  end, data.deploys)
  Dados.save(data)
end

--- liga/desliga um banco ou o cloudflared na stack, lembrando que foi escolha
function M.stack_toggle(st, id, on)
  st[id] = on
  st.tirar = st.tirar or {}
  st.tirar[id] = not on or nil
  if not next(st.tirar) then
    st.tirar = nil
  end
end

--- servidor escolhido (ou já passado)
function M.with_server(server, cb)
  if server then
    return cb(server)
  end
  Remotos.pick_server(cb)
end

return M
