------------------------------------------------------------------
-- SERVIDORES · MONITOR: checagens (host:porta ou URL), monitor em segundo
-- plano e o aviso "󰒍 2 fora" da barra de status (plugins/web.lua).
------------------------------------------------------------------
local M = {}
local api, uv = vim.api, vim.uv
local Dados = require("custom.servidores.dados_salvos")
local O = require("custom.base.sistema_operacional")
local Lista = require("custom.base.janela_de_lista")
local ui = require("custom.base.avisos_e_perguntas")
local notify = ui.notifier("Servidores")
---------------------------------------------------------------
-- Checagens (TCP host:porta ou URL http[s]) e monitor
---------------------------------------------------------------
--- cb(ok, detalhe) no loop principal
function M.check(target, cb)
  cb = vim.schedule_wrap(cb)
  local t0 = uv.hrtime()
  local url_only_port = false
  if target:match("^https?://") and not O.has("curl") then
    -- sem curl não dá para pedir a página: confere pelo menos se a porta atende
    local scheme, host = target:match("^(https?)://([^/?#]+)")
    host = host:gsub("^.*@", "")
    target = host:match("%]?:%d+$") and host or (host .. (scheme == "https" and ":443" or ":80"))
    url_only_port = true
  end
  if target:match("^https?://") then
    vim.system({
      "curl",
      "-sS",
      "-o",
      O.is_win and "NUL" or "/dev/null",
      "-L",
      "-w",
      "%{http_code}",
      "--max-time",
      tostring(Dados.config.timeout / 1000),
      target,
    }, { text = true }, function(res)
      local code = tonumber(res.stdout or "")
      local ms = (uv.hrtime() - t0) / 1e6
      if code and code >= 200 and code < 400 then
        cb(true, ("HTTP %d · %d ms"):format(code, ms))
      else
        cb(false, code and code > 0 and ("HTTP " .. code) or vim.trim(res.stderr or "sem resposta"))
      end
    end)
    return
  end
  local host, port = target:match("^%[?([^%]]+)%]?:(%d+)$")
  if not host then
    return cb(false, "alvo inválido (use host:porta ou URL)")
  end
  uv.getaddrinfo(host, port, { socktype = "stream" }, function(err, res)
    if err or not res or not res[1] then
      return cb(false, "DNS: " .. tostring(err))
    end
    local sock, timer, done = nil, uv.new_timer(), false
    local function finish(ok, msg)
      if done then
        return
      end
      done = true
      timer:stop()
      timer:close()
      if sock and not sock:is_closing() then
        sock:close()
      end
      cb(ok, msg)
    end
    timer:start(Dados.config.timeout, 0, function()
      finish(false, "tempo esgotado (porta filtrada?)")
    end)
    -- um nome pode ter vários endereços (localhost = ::1 e 127.0.0.1): tenta em ordem
    local function try(i)
      sock = uv.new_tcp()
      sock:connect(res[i].addr, res[i].port, function(e)
        if done then
          return
        elseif not e then
          return finish(
            true,
            ("TCP aberta · %d ms%s"):format(
              (uv.hrtime() - t0) / 1e6,
              url_only_port and " (sem curl: só a porta foi conferida)" or ""
            )
          )
        elseif res[i + 1] then
          sock:close()
          return try(i + 1)
        end
        finish(false, e == "ECONNREFUSED" and "recusada (nada escutando)" or e)
      end)
    end
    try(1)
  end)
end

M.results = {} ---@type table<string, {ok:boolean, detail:string, since:integer}>

--- duas checagens podem ter o mesmo nome (dois serviços no mesmo host)
local function result_key(c)
  return c.name .. "\n" .. c.target
end
M.result_key = result_key

--- nome sugerido para um alvo; se já houver um igual, a porta ou o caminho o distingue
function M.suggest_name(target, checks)
  local rest = target:gsub("^https?://", "")
  local host = rest:match("^%[([^%]]+)%]") or rest:match("^[^/:]+") or target
  for _, c in ipairs(checks) do
    if c.name == host then
      return rest
    end
  end
  return host
end
local monitor_timer

--- Checa todos; avisa quando algum muda de estado. cb() ao terminar.
function M.check_all(cb, quiet)
  local checks = Dados.load().checks
  local pending = #checks
  if pending == 0 then
    return cb and cb()
  end
  for _, c in ipairs(checks) do
    M.check(c.target, function(ok, detail)
      local prev = M.results[result_key(c)]
      if not prev or prev.ok ~= ok then
        if prev and not quiet then
          notify(
            (ok and "✓ %s voltou (%s)" or "✗ %s caiu: %s"):format(c.name, detail),
            ok and vim.log.levels.INFO or vim.log.levels.ERROR
          )
        end
        M.results[result_key(c)] = { ok = ok, detail = detail, since = os.time() }
      else
        prev.detail = detail
      end
      pending = pending - 1
      if pending == 0 and cb then
        cb()
      end
    end)
  end
end

function M.monitor_toggle()
  if monitor_timer then
    monitor_timer:stop()
    monitor_timer:close()
    monitor_timer = nil
    notify("Monitor desligado")
    return
  end
  if #Dados.load().checks == 0 then
    return notify("Nenhuma checagem cadastrada (:Servers checks → a)", vim.log.levels.WARN)
  end
  monitor_timer = assert(uv.new_timer())
  M.check_all(nil, true)
  monitor_timer:start(
    Dados.config.interval * 1000,
    Dados.config.interval * 1000,
    vim.schedule_wrap(function()
      M.check_all()
    end)
  )
  notify(("Monitor ligado: %d checagem(ns) a cada %ds"):format(#Dados.load().checks, Dados.config.interval))
end

function M.monitor_running()
  return monitor_timer ~= nil
end

--- Para a statusline: "󰒍 2 fora" quando o monitor achou algo fora do ar
function M.status()
  if not monitor_timer then
    return ""
  end
  local down = 0
  for _, r in pairs(M.results) do
    if not r.ok then
      down = down + 1
    end
  end
  return down > 0 and ("󰒍 %d fora"):format(down) or ""
end

local function ago(t)
  local s = os.time() - t
  return s < 60 and (s .. "s") or s < 3600 and (math.floor(s / 60) .. "min") or (math.floor(s / 3600) .. "h")
end

--- Confere o alvo de uma checagem → ok, motivo
function M.check_target(t)
  if t:match("^https?://[%w%.%-_:%[%]]+") then
    return true
  end
  local host, port = t:match("^%[?([^%]%s/]+)%]?:(%d+)$")
  if host and tonumber(port) and tonumber(port) <= 65535 then
    return true
  end
  local hint = t:find("/") and ("https://" .. t:gsub("^%a+://", "")) or (t .. ":443")
  return false,
    ("Alvo inválido: “%s” — use host:porta (ex: 1.2.3.4:5432) ou uma URL com http(s):// (ex: %s)"):format(
      t,
      hint
    )
end

--- Pergunta e salva uma checagem nova → cb()
function M.add_check(cb)
  ui.input_valid("Alvo (host:porta ou URL): ", "", M.check_target, function(target)
    ui.input("Nome: ", M.suggest_name(target, Dados.load().checks), function(name)
      if name == "" then
        name = target
      end
      local data = Dados.load()
      data.checks[#data.checks + 1] = { name = name, target = target }
      Dados.save(data)
      notify(("Checagem salva: %s (%s)"):format(name, target))
      if cb then
        cb()
      end
    end)
  end)
end

function M.checks_view()
  Lista.view({
    title = "Checagens e monitor",
    every = 10,
    render = function(set)
      M.check_all(function()
        local checks = Dados.load().checks
        local lines = {
          ("  Monitor: %s · intervalo %ds · %d checagem(ns)"):format(
            monitor_timer and "LIGADO" or "desligado",
            Dados.config.interval,
            #checks
          ),
          "",
        }
        local items, hl = {}, { { 0, "Title" } }
        for _, c in ipairs(checks) do
          local r = M.results[result_key(c)] or { ok = false, detail = "?", since = os.time() }
          lines[#lines + 1] = ("  %s %-18s %-40s %s (há %s)"):format(
            r.ok and "✓" or "✗",
            c.name,
            c.target,
            r.detail,
            ago(r.since)
          )
          items[#lines] = c
          hl[#hl + 1] = { #lines - 1, r.ok and "DiagnosticOk" or "DiagnosticError" }
        end
        if #checks == 0 then
          lines[#lines + 1] =
            "  (nenhuma) — tecla A adiciona: host:porta (ex: 1.2.3.4:5432) ou URL (https://site/health)"
        end
        set(lines, items, hl)
      end, true)
    end,
    keys = {
      {
        "A",
        function(_, v)
          M.add_check(v.refresh)
        end,
        "adicionar",
      },
      {
        "d",
        function(c, v)
          if c and vim.fn.confirm("Remover a checagem " .. c.name .. "?", "&Sim\n&Não", 2) == 1 then
            local data = Dados.load()
            data.checks = vim.tbl_filter(function(x)
              return result_key(x) ~= result_key(c)
            end, data.checks)
            Dados.save(data)
            M.results[result_key(c)] = nil
            v.refresh()
          end
        end,
        "remover",
      },
      {
        "m",
        function(_, v)
          M.monitor_toggle()
          v.refresh()
        end,
        "liga/desliga monitor",
      },
    },
  })
end

return M
