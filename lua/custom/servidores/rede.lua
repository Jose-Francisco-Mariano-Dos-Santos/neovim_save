------------------------------------------------------------------
-- SERVIDORES · REDE: portas escutando (neste PC ou num servidor) e a rede
-- local deste PC (IPs, gateway, DNS, IP público).
------------------------------------------------------------------
local M = {}
local api, uv = vim.api, vim.uv
local O = require("custom.base.os") -- diferenças entre Linux, macOS e Windows
local Lista = require("custom.base.lista")
local Monitor = require("custom.servidores.monitor")
local Ssh = require("custom.servidores.ssh")
local Tuneis = require("custom.servidores.tuneis")
local notify = require("custom.base.ui").notifier("Servidores")
---------------------------------------------------------------
-- Portas (ss) — locais ou de um servidor
---------------------------------------------------------------
--- Interpreta `ss -tulpnH` (Linux, também dos servidores): {proto, port, addrs, exp, proc, pid}
M.parse_ss = O.parse_ss

local function ports_lines(list, header)
  local lines =
    { header, "", ("  %-5s %6s  %-6s  %-28s %s"):format("PROTO", "PORTA", "ACESSO", "ENDEREÇOS", "PROCESSO (PID)") }
  local items, hl = {}, { { 0, "Title" }, { 2, "Comment" } }
  for _, e in ipairs(list) do
    lines[#lines + 1] = ("  %-5s %6d  %-6s  %-28s %s"):format(
      e.proto,
      e.port,
      e.exp,
      table.concat(e.addrs, ", "):sub(1, 28),
      e.proc and (e.proc .. " (" .. e.pid .. ")") or "—"
    )
    items[#lines] = e
    if e.exp == "todas" then
      hl[#hl + 1] = { #lines - 1, "DiagnosticWarn" }
    end
  end
  lines[#lines + 1] = ""
  lines[#lines + 1] =
    "  ACESSO: local = só esta máquina · rede = um IP específico · todas = aberta em todas as interfaces"
  hl[#hl + 1] = { #lines - 1, "Comment" }
  if vim.iter(list):any(function(e)
    return not e.proc
  end) then
    lines[#lines + 1] = "  PROCESSO —: é do sistema ou de outro usuário (só o administrador vê qual é)"
    hl[#hl + 1] = { #lines - 1, "Comment" }
  end
  return lines, items, hl
end

local function ss_cmd()
  return "ss -tulpnH 2>/dev/null || ss -tulnH"
end

--- Portas escutando nesta máquina
function M.local_ports()
  Lista.view({
    title = "Portas locais",
    every = 3,
    fit = true,
    render = function(set)
      O.listening_ports(function(list)
        local open = #vim.tbl_filter(function(e)
          return e.exp == "todas"
        end, list)
        set(ports_lines(list, ("  %d porta(s) escutando · %d aberta(s) em todas as interfaces"):format(#list, open)))
      end)
    end,
    keys = {
      {
        "K",
        function(e, v)
          if not (e and e.pid) then
            return notify("Processo desconhecido (de outro usuário? use sudo no terminal)", vim.log.levels.WARN)
          end
          if
            vim.fn.confirm(("Encerrar %s (PID %d, porta %d)?"):format(e.proc, e.pid, e.port), "&Sim\n&Não", 2) == 1
          then
            local ok, err = pcall(uv.kill, e.pid, "sigterm")
            notify(
              ok and ("Encerrado: " .. e.proc) or ("Falhou: " .. tostring(err)),
              ok and vim.log.levels.INFO or vim.log.levels.ERROR
            )
            vim.defer_fn(v.refresh, 500)
          end
        end,
        "encerrar processo",
      },
      {
        "o",
        function(e)
          if e then
            vim.ui.open(("http://localhost:%d"):format(e.port))
          end
        end,
        "abrir no navegador",
      },
      {
        "y",
        function(e)
          if e then
            vim.fn.setreg("+", tostring(e.port))
            notify("Copiado: " .. e.port)
          end
        end,
        "copiar porta",
      },
    },
  })
end

---------------------------------------------------------------
-- Rede local
---------------------------------------------------------------
--- roda vários comandos (listas de argumentos) ao mesmo tempo → cb({chave = saída})
local function parallel(tasks, cb)
  local results, pending = {}, vim.tbl_count(tasks)
  for key, argv in pairs(tasks) do
    local ok = pcall(
      vim.system,
      argv,
      { text = true },
      vim.schedule_wrap(function(res)
        results[key] = res.code == 0 and vim.trim(res.stdout or "") or ""
        pending = pending - 1
        if pending == 0 then
          cb(results)
        end
      end)
    )
    if not ok then -- programa não existe neste sistema
      results[key] = ""
      pending = pending - 1
    end
  end
  if pending == 0 then
    cb(results)
  end
end

--- gateway e DNS: o comando muda em cada sistema
local function net_tasks()
  local t = { public = { "curl", "-s", "--max-time", "4", "https://api.ipify.org" } }
  if O.is_win then
    t.route = {
      "powershell.exe",
      "-NoProfile",
      "-Command",
      'Get-NetRoute -DestinationPrefix 0.0.0.0/0 | Sort-Object RouteMetric | ForEach-Object { "$($_.NextHop) via $($_.InterfaceAlias)" }',
    }
    t.dns = {
      "powershell.exe",
      "-NoProfile",
      "-Command",
      "Get-DnsClientServerAddress -AddressFamily IPv4 | Where-Object ServerAddresses | ForEach-Object { \"$($_.InterfaceAlias): $($_.ServerAddresses -join ', ')\" }",
    }
  elseif O.is_mac then
    t.route = { "sh", "-c", "route -n get default 2>/dev/null | awk '/gateway|interface/ {print $1, $2}'" }
    t.dns = { "sh", "-c", "scutil --dns | awk '/nameserver/ {print $3}' | sort -u" }
  else
    t.route = { "sh", "-c", "ip route show default 2>/dev/null" }
    t.dns = { "sh", "-c", "resolvectl dns 2>/dev/null || grep '^nameserver' /etc/resolv.conf" }
  end
  return t
end

function M.network()
  Lista.view({
    title = "Rede local",
    fit = true,
    render = function(set)
      parallel(net_tasks(), function(r)
        local lines = { ("  Máquina: %s (%s)"):format(uv.os_gethostname(), O.name), "", "  INTERFACES (IPv4)" }
        local hl = { { 2, "Title" } }
        local lan = O.lan_ip()
        for name, addrs in pairs(uv.interface_addresses() or {}) do
          for _, a in ipairs(addrs) do
            if a.family == "inet" or a.family == "ipv4" then
              lines[#lines + 1] = ("    %-18s %-16s%s"):format(
                name,
                a.ip,
                a.ip == lan and "  ← rede local" or (a.internal and "  (só este PC)" or "")
              )
            end
          end
        end
        vim.list_extend(lines, { "", "  ROTA PADRÃO (gateway)" })
        hl[#hl + 1] = { #lines - 1, "Title" }
        for l in (r.route ~= "" and r.route or "(não encontrada)"):gmatch("[^\n]+") do
          lines[#lines + 1] = "    " .. l
        end
        vim.list_extend(lines, { "", "  DNS" })
        hl[#hl + 1] = { #lines - 1, "Title" }
        -- resolvectl lista também interfaces sem DNS ("Link 3 (docker0):"): só as que têm
        local dns = {}
        for l in r.dns:gmatch("[^\n]+") do
          if not l:match(":%s*$") then
            dns[#dns + 1] = "    " .. l
          end
        end
        vim.list_extend(lines, #dns > 0 and dns or { "    (não encontrado)" })
        vim.list_extend(lines, { "", "  IP PÚBLICO", "    " .. (r.public ~= "" and r.public or "(sem internet?)") })
        hl[#hl + 1] = { #lines - 2, "Title" }
        set(lines, {}, hl)
      end)
    end,
  })
end

---------------------------------------------------------------
-- Portas de um servidor
---------------------------------------------------------------
function M.remote_ports(server)
  Lista.view({
    title = "Portas · " .. server.name,
    every = 10,
    render = function(set)
      Ssh.run(server, ss_cmd(), function(ok, out, err)
        if not ok then
          return set(vim.split("  erro: " .. err, "\n"))
        end
        local list = M.parse_ss(out)
        set(ports_lines(list, ("  %s (%s) · %d porta(s) escutando"):format(server.name, server.host, #list)))
      end)
    end,
    keys = {
      {
        "t",
        function(e)
          if e then
            Tuneis.tunnel_new(server, e.port)
          end
        end,
        "túnel p/ esta porta",
      },
      {
        "c",
        function(e)
          if e then
            local target = server.host .. ":" .. e.port
            Monitor.check(target, function(ok, detail)
              notify(("%s daqui: %s"):format(target, detail), ok and vim.log.levels.INFO or vim.log.levels.WARN)
            end)
          end
        end,
        "testar daqui (firewall)",
      },
      {
        "o",
        function(e)
          if e then
            vim.ui.open(("http://%s:%d"):format(server.host, e.port))
          end
        end,
        "abrir no navegador",
      },
    },
  })
end

return M
