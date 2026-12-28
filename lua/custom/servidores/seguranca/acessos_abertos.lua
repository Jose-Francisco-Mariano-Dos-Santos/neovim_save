------------------------------------------------------------------
-- SEGURANÇA · REGISTRO: o que o Neovim abriu (compartilhamentos, SSH deste
-- PC), com risco e PRAZO. Prazo vencido → pergunta; sem resposta em 2 min,
-- fecha sozinho. Ao sair do Neovim fecha tudo (menos o SSH, serviço do
-- sistema, lembrado em stdpath("state")/seguranca.json).
--
--   Registro.register({ id, label, audience, risk, url, ttl, close })
--   Registro.close(id[, motivo]) · Registro.items · Registro.summary()
------------------------------------------------------------------
local M = {}
local api, uv = vim.api, vim.uv
local notify = require("custom.base.avisos_e_perguntas").notifier("Segurança")

local HIGH, MED, LOW = "✖", "▲", "●"
M.config = {
  ask_timeout = 120, -- segundos para responder antes de fechar sozinho
  watch_every = 15 * 60, -- varredura em segundo plano (segundos)
  long_running = 2 * 3600, -- avisa sobre algo aberto na rede há mais que isso
  state_file = vim.fn.stdpath("state") .. "/seguranca.json", -- o que sobrevive a sair do Neovim
}

M.icons = { alto = HIGH, medio = MED, baixo = LOW }
local HL = { alto = "DiagnosticError", medio = "DiagnosticWarn", baixo = "DiagnosticInfo" }

function M.read_state()
  local f = io.open(M.config.state_file, "r")
  if not f then
    return {}
  end
  local ok, data = pcall(vim.json.decode, f:read("*a"))
  f:close()
  return ok and type(data) == "table" and data or {}
end

function M.write_state(data)
  vim.fn.mkdir(vim.fs.dirname(M.config.state_file), "p")
  local f = io.open(M.config.state_file, "w")
  if f then
    f:write(vim.json.encode(data))
    f:close()
  end
end

--- "3h 12min", "42 min", "2 dias"
function M.human(secs)
  secs = math.max(0, math.floor(secs))
  if secs < 60 then
    return secs .. " s"
  elseif secs < 3600 then
    return math.floor(secs / 60) .. " min"
  elseif secs < 86400 then
    local h, m = math.floor(secs / 3600), math.floor(secs % 3600 / 60)
    return m > 0 and ("%dh %dmin"):format(h, m) or (h .. "h")
  end
  return math.floor(secs / 86400) .. " dia(s)"
end

---------------------------------------------------------------
-- Registro do que o Neovim abriu
---------------------------------------------------------------
---@class Exposure
---@field id string
---@field label string       o que é ("pasta fotos", "app porta 3000")
---@field audience string    "internet" | "rede local" | "só este PC"
---@field risk string        "alto" | "medio" | "baixo"
---@field url? string
---@field started integer    os.time()
---@field ttl? integer       segundos (nil = sem prazo)
---@field close fun()        fecha de verdade
---@field hits? integer      acessos (compartilhamentos)
---@field asking? boolean
---@field kind? string          "ssh-local" = serviço do sistema (não fecha ao sair)
---@field manual_close? boolean fechar pede confirmação/senha (sai da lista só se der certo)
---@field closing? integer|false fechamento em andamento desde (os.time()); não pergunta de novo

M.items = {} ---@type table<string, Exposure>

function M.register(e)
  e.started = e.started or os.time()
  M.items[e.id] = e
  require("custom.servidores.seguranca.verificacao_automatica").watch()
  return e
end

function M.unregister(id)
  M.items[id] = nil
end

function M.remaining(e)
  return e.ttl and (e.started + e.ttl - os.time()) or nil
end

--- fecha um item do Neovim (chama o close dele)
function M.close(id, why)
  local e = M.items[id]
  if not e then
    return
  end
  if e.manual_close then
    -- fechar pede confirmação/senha (ex: SSH deste PC com sudo): o item só
    -- sai da lista quando o close der certo, e não pergunta de novo
    e.closing = os.time() -- quando começou (cancelar a prévia não avisa de volta)
    notify(
      ("Para fechar %s%s confirme no terminal que abriu (precisa da senha)."):format(
        e.label,
        why and (" (" .. why .. "),") or ","
      ),
      vim.log.levels.WARN
    )
    pcall(e.close)
    return
  end
  M.items[id] = nil
  pcall(e.close)
  notify(("Fechado: %s%s"):format(e.label, why and (" (" .. why .. ")") or ""))
end

function M.close_all()
  for id in pairs(vim.deepcopy(M.items)) do
    M.close(id)
  end
end

--- prazo vencido: pergunta; sem resposta no tempo, fecha
function M.ask_expired(e)
  -- fechamento em andamento: não pergunta de novo, mas se ninguém confirmou
  -- em 10 min (prévia cancelada com q), volta a perguntar
  if e.asking or (e.closing and os.time() - e.closing < 600) then
    return
  end
  e.asking = true
  local answered = false
  local t = uv.new_timer()
  t:start(
    M.config.ask_timeout * 1000,
    0,
    vim.schedule_wrap(function()
      t:close()
      if not answered and M.items[e.id] then
        M.close(e.id, "sem resposta em " .. M.human(M.config.ask_timeout))
      end
    end)
  )
  vim.ui.select({ "Fechar agora", "Manter mais 30 min", "Manter mais 2 h", "Manter sem prazo" }, {
    prompt = ("%s %s está aberto (%s) há %s. Fechar?"):format(
      M.icons[e.risk],
      e.label,
      e.audience,
      M.human(os.time() - e.started)
    ),
  }, function(choice)
    answered = true
    e.asking = false
    if not M.items[e.id] then
      return -- já fechado pelo tempo
    end
    if choice == "Manter mais 30 min" then
      e.ttl = os.time() - e.started + 30 * 60
    elseif choice == "Manter mais 2 h" then
      e.ttl = os.time() - e.started + 2 * 3600
    elseif choice == "Manter sem prazo" then
      e.ttl = nil
    else
      M.close(e.id, "você escolheu fechar")
    end
  end)
end

api.nvim_create_autocmd("VimLeavePre", {
  group = api.nvim_create_augroup("custom_seguranca", { clear = true }),
  callback = function()
    for id, e in pairs(M.items) do
      if e.kind ~= "ssh-local" then
        pcall(e.close)
        M.items[id] = nil
      end
    end
  end,
})

--- resumo para o Painel: {alto, medio, baixo} só do que o Neovim abriu
function M.summary()
  local c = { alto = 0, medio = 0, baixo = 0 }
  for _, e in pairs(M.items) do
    c[e.risk] = c[e.risk] + 1
  end
  return c
end

return M
