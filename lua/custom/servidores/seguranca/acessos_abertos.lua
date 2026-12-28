------------------------------------------------------------------
-- SEGURANÇA · REGISTRO: o que o Neovim abriu (compartilhamentos, SSH deste
-- PC), com risco e PRAZO. Prazo vencido → pergunta; sem resposta em 2 min,
-- fecha sozinho. Ao sair do Neovim fecha tudo (menos o SSH, serviço do
-- sistema, lembrado em stdpath("state")/seguranca.json).
--
--   Registro.register({ id, label, audience, risk, url, ttl, close })
--   Registro.close(id[, motivo]) · Registro.items · Registro.summary()
--   Registro.track(processo, "cloudflared")   anota o PID: se o Neovim for morto,
--     a próxima abertura avisa que o programa (e o link dele) continua no ar
------------------------------------------------------------------
local M = {}
local api, uv = vim.api, vim.uv
local O = require("custom.base.sistema_operacional")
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

---------------------------------------------------------------
-- Programas abertos (cloudflared, ssh do pinggy, chisel, tor…): um arquivo por
-- Neovim, só com PID, nome e hora. Nunca o comando: pode ter senha.
---------------------------------------------------------------
local tracked = {} ---@type { proc: vim.SystemObj, nome: string, inicio: integer }[]

local function programs_dir()
  return vim.fs.dirname(M.config.state_file) .. "/programas-abertos"
end

local function save_programs()
  tracked = vim.tbl_filter(function(t)
    return not t.proc:is_closing()
  end, tracked)
  local file = ("%s/%d.json"):format(programs_dir(), uv.os_getpid())
  if #tracked == 0 then
    return os.remove(file)
  end
  vim.fn.mkdir(programs_dir(), "p")
  local f = io.open(file, "w")
  if f then
    f:write(vim.json.encode(vim.tbl_map(function(t)
      return { pid = t.proc.pid, nome = t.nome, inicio = t.inicio }
    end, tracked)))
    f:close()
  end
end

--- anota um processo do vim.system que põe algo no ar → o próprio processo
function M.track(proc, nome)
  if proc and proc.pid then
    tracked[#tracked + 1] = { proc = proc, nome = vim.fs.basename(nome), inicio = os.time() }
    save_programs()
  end
  return proc
end

--- "Python", "python3.13", "cloudflared.exe" → sem maiúsculas, versão nem extensão
local function plain(name)
  return ((name or ""):lower():gsub("%.exe$", ""):gsub("[%d%.]+$", ""))
end

--- Programas que continuam rodando sem o Neovim que os abriu
--- → cb({ {pid, nome, idade} }). Só entra se o PID ainda for o MESMO programa (nome e
--- hora de início) e o Neovim dono não existir mais (pode haver dois abertos).
function M.orphans(cb)
  local me = uv.os_getpid()
  local saved, pids = {}, { me }
  for name in vim.fs.dir(programs_dir()) do
    local owner = tonumber(name:match("^(%d+)%.json$"))
    if owner and owner ~= me then
      local path = programs_dir() .. "/" .. name
      local good, list = pcall(function()
        return vim.json.decode(table.concat(vim.fn.readfile(path), "\n"))
      end)
      saved[#saved + 1] = { owner = owner, path = path, list = good and type(list) == "table" and list or {} }
      pids[#pids + 1] = owner
      for _, p in ipairs(saved[#saved].list) do
        pids[#pids + 1] = p.pid
      end
    end
  end
  if #saved == 0 then
    return cb({})
  end
  O.process_names(pids, function(names)
    O.process_ages(pids, function(ages)
      if not (names[me] and ages[me]) then
        -- nem este Neovim apareceu (sem ps?): não dá para afirmar nada
        return cb({})
      end
      local found, now = {}, os.time()
      for _, s in ipairs(saved) do
        local mine = {}
        for _, p in ipairs(s.list) do
          local since = now - p.inicio
          local owner_alive = plain(names[s.owner]) == "nvim" and (ages[s.owner] or 0) + 5 >= since
          if
            not owner_alive
            and plain(names[p.pid]) == plain(p.nome)
            and ages[p.pid]
            and math.abs(ages[p.pid] - since) <= 120
          then
            mine[#mine + 1] = { pid = p.pid, nome = p.nome, idade = ages[p.pid] }
          end
        end
        if #mine == 0 and not names[s.owner] then
          os.remove(s.path) -- o Neovim e os programas dele já terminaram
        end
        vim.list_extend(found, mine)
      end
      cb(found)
    end)
  end)
end

--- avisa (uma vez por abertura) do que ficou no ar; só encerra se a pessoa escolher
function M.check_orphans()
  M.orphans(function(list)
    if #list == 0 then
      return
    end
    local names = vim.tbl_map(function(p)
      return ("%s (PID %d, há %s)"):format(p.nome, p.pid, M.human(p.idade))
    end, list)
    vim.ui.select({ "Deixar rodando", "Encerrar" }, {
      prompt = "O Neovim fechou sem encerrar: " .. table.concat(names, ", ") .. ". O link pode continuar no ar",
    }, function(choice)
      if choice ~= "Encerrar" then
        return
      end
      -- o tempo passou enquanto a pergunta estava aberta: confere de novo antes de encerrar
      M.orphans(function(again)
        local ended = {}
        for _, p in ipairs(again) do
          for _, old in ipairs(list) do
            if old.pid == p.pid and uv.kill(p.pid, 15) == 0 then
              ended[#ended + 1] = p.nome
            end
          end
        end
        notify(#ended > 0 and ("Encerrado: " .. table.concat(ended, ", ")) or "Já não havia nada para encerrar")
      end)
    end)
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
    -- link ainda sendo criado não está em M.items: encerra pelo processo
    for _, t in ipairs(tracked) do
      pcall(t.proc.kill, t.proc, 15)
    end
    tracked = {}
    save_programs()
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
