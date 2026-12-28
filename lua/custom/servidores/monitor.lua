------------------------------------------------------------------
-- SERVIDORES · MONITOR: checagens (host:porta ou URL), monitor em segundo
-- plano e o aviso "󰒍 2 fora" da barra de status (plugins/web.lua).
------------------------------------------------------------------
local M = {}
local api, uv = vim.api, vim.uv
local Dados = require("custom.servidores.dados_salvos")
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
  if target:match("^https?://") then
    vim.system({
      "curl",
      "-sS",
      "-o",
      "/dev/null",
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
    local sock, timer, done = uv.new_tcp(), uv.new_timer(), false
    local function finish(ok, msg)
      if done then
        return
      end
      done = true
      timer:stop()
      timer:close()
      if not sock:is_closing() then
        sock:close()
      end
      cb(ok, msg)
    end
    timer:start(Dados.config.timeout, 0, function()
      finish(false, "tempo esgotado (porta filtrada?)")
    end)
    sock:connect(res[1].addr, res[1].port, function(e)
      if e then
        finish(false, e == "ECONNREFUSED" and "recusada (nada escutando)" or e)
      else
        finish(true, ("TCP aberta · %d ms"):format((uv.hrtime() - t0) / 1e6))
      end
    end)
  end)
end

M.results = {} ---@type table<string, {ok:boolean, detail:string, since:integer}>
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
      local prev = M.results[c.name]
      if not prev or prev.ok ~= ok then
        if prev and not quiet then
          notify(
            (ok and "✓ %s voltou (%s)" or "✗ %s caiu: %s"):format(c.name, detail),
            ok and vim.log.levels.INFO or vim.log.levels.ERROR
          )
        end
        M.results[c.name] = { ok = ok, detail = detail, since = os.time() }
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
    ui.input("Nome: ", target:gsub("^https?://", ""):match("^[^/:]+"), function(name)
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
          local r = M.results[c.name] or { ok = false, detail = "?", since = os.time() }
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
              return x.name ~= c.name
            end, data.checks)
            Dados.save(data)
            M.results[c.name] = nil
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
