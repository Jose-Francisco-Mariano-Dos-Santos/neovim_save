------------------------------------------------------------------
-- SERVIDORES · SERVIÇOS: systemd, Docker e firewall (ufw), neste PC ou
-- num servidor. macOS (launchd, firewall de apps) e Windows (Get-Service,
-- Firewall do Windows) têm versões próprias no fim do arquivo.
------------------------------------------------------------------
local M = {}
local O = require("custom.base.sistema_operacional") -- diferenças entre Linux, macOS e Windows
local Lista = require("custom.base.janela_de_lista")
local Ssh = require("custom.servidores.ssh")
local ui = require("custom.base.avisos_e_perguntas")
local notify = ui.notifier("Servidores")
---------------------------------------------------------------
-- Serviços (systemd), Docker e firewall (ufw) — locais ou remotos
---------------------------------------------------------------
local function where(server)
  return server and (" · " .. server.name) or " · local"
end

--- liga o ufw liberando antes as portas em que o sshd escuta DE VERDADE (com
--- redirecionamento, a porta cadastrada não é a de dentro do servidor)
function M.firewall_on_script(port)
  local Preparar = require("custom.servidores.publicar.preparar_servidor")
  return table.concat({
    'command -v sudo >/dev/null || sudo() { "$@"; } # root sem sudo instalado',
    "command -v ufw >/dev/null || { echo 'ufw não instalado: menu do servidor → Preparar servidor → 3. Firewall'; exit 1; }",
    "# portas do SSH: a cadastrada e as do próprio sshd",
    Preparar.SSHD_PORTS,
    ('for p in %s $SSHD_PORTS; do sudo ufw allow "$p/tcp" || exit 1; done'):format(port),
    "echo; echo 'Em uso agora (o que não estiver liberado nas regras fecha para fora):'",
    'ss -tulnH 2>/dev/null | awk \'$5 !~ /^(127\\.|\\[::1\\])/ {print "  " $1 " " $5}\' | sort -u',
    "sudo ufw enable && sudo ufw status",
  }, "\n")
end

--- remove uma regra do ufw pelo número; a do SSH só com confirmação por extenso
function M.firewall_delete_script(port)
  local Preparar = require("custom.servidores.publicar.preparar_servidor")
  return table.concat({
    'command -v sudo >/dev/null || sudo() { "$@"; } # root sem sudo instalado',
    "sudo ufw status numbered",
    "printf 'Número da regra: '; read -r n",
    "case \"$n\" in ''|*[!0-9]*) echo 'cancelado'; exit 0 ;; esac",
    'regra=$(sudo ufw status numbered | grep -E "^\\[ *$n\\]")',
    '[ -n "$regra" ] || { echo "não há regra $n"; exit 1; }',
    "# a regra é a do SSH? (número, faixa 20:30, lista 22,80 ou o nome OpenSSH)",
    Preparar.SSHD_PORTS,
    "alvo=$(printf '%s' \"$regra\" | sed -E 's/^\\[ *[0-9]+\\] *//; s/ +(ALLOW|LIMIT|DENY|REJECT).*//; s/ \\(v6\\)//; s,/(tcp|udp),,')",
    "ssh=",
    'case "$alvo" in *OpenSSH*|*ssh*|*SSH*) ssh=1 ;; esac',
    ("for p in %s $SSHD_PORTS; do"):format(port),
    "  for a in $(printf '%s' \"$alvo\" | tr ',' ' '); do",
    '    case "$a" in',
    '      "$p") ssh=1 ;;',
    '      [0-9]*:[0-9]*) if [ "$p" -ge "${a%%:*}" ] && [ "$p" -le "${a##*:}" ]; then ssh=1; fi ;;',
    "    esac",
    "  done",
    "done",
    'case "$regra" in *DENY*|*REJECT*) ssh= ;; esac',
    'if [ -n "$ssh" ]; then',
    '  echo; echo "ATENÇÃO: esta regra libera o SSH ($alvo). Sem ela você pode ficar trancado para fora."',
    "  printf 'Digite SIM para remover mesmo assim: '; read -r r",
    "  [ \"$r\" = SIM ] || { echo 'cancelado: a regra continua'; exit 0; }",
    "fi",
    'sudo ufw delete "$n"',
  }, "\n")
end

--- other(erro) → outro comando para tentar quando o primeiro não existe lá, ou nil
local function output_view(title, server, sh, other)
  Lista.view({
    title = title .. where(server),
    render = function(set)
      local function show(ok, out, err)
        local again = not ok and other and other(out .. err)
        if again then
          other = nil
          return Ssh.run(server, again, show)
        end
        local lines = vim.split(vim.trim(out ~= "" and out or err), "\n")
        set(vim.tbl_map(function(l)
          return "  " .. l
        end, ok and lines or vim.list_extend({ "erro:" }, lines)))
      end
      Ssh.run(server, sh, show)
    end,
  })
end

M.output_view = output_view

local function sudo(server)
  -- remoto como root dispensa sudo
  return (server and server.user == "root") and "" or "sudo "
end

--- o que acontece se este serviço parar ou reiniciar → aviso|nil, proibido
--- Neste PC, os que derrubam a sessão gráfica (e o que não foi salvo) não rodam por aqui
function M.risk(unit, server, act)
  local base = unit:gsub("@.*", "")
  if base == "ssh" or base == "sshd" then
    return act == "stop"
      and (
        server and "É o SSH: você perde o acesso a este servidor."
        or "É o SSH: ninguém mais entra neste PC por ele."
      )
  end
  for _, n in ipairs({
    "NetworkManager",
    "networking",
    "systemd-networkd",
    "systemd-resolved",
    "wpa_supplicant",
    "iwd",
    "tailscaled",
  }) do
    if base == n then
      return "É a rede: a conexão pode cair" .. (server and ", e você perde o acesso ao servidor." or ".")
    end
  end
  if base == "docker" or base == "containerd" then
    return "Todos os containers param" .. (act == "stop" and "." or " e só voltam os que têm reinício automático.")
  end
  for _, n in ipairs({
    "dbus",
    "dbus-broker",
    "systemd-logind",
    "systemd-udevd",
    "systemd-journald",
    "polkit",
    "user",
    "display-manager",
    "gdm",
    "gdm3",
    "lightdm",
    "sddm",
    "lxdm",
    "greetd",
    "ly",
    "getty",
  }) do
    if base == n then
      return "É essencial para o sistema: "
        .. (server and "o servidor pode parar de responder." or "derruba a sua sessão, com tudo que não foi salvo."),
        not server
    end
  end
end

--- o mesmo para os serviços do Windows e do macOS → aviso|nil, proibido
function M.risk_other(name)
  local n = name:lower()
  if vim.startswith(n, "com.apple.") then
    return "É do próprio macOS.", true
  end
  local core = " rpcss dcomlaunch rpceptmapper lsm samss eventlog brokerinfrastructure systemeventsbroker power plugplay "
    .. "gpsvc profsvc usermanager coremessagingregistrar schedule winmgmt mpssvc bfe "
  if core:find(" " .. n .. " ", 1, true) then
    return "É essencial para o Windows.", true
  elseif (" dhcp dnscache wlansvc nsi netprofm nlasvc lanmanworkstation tailscale "):find(" " .. n .. " ", 1, true) then
    return "É a rede: a conexão pode cair."
  end
end

local function guard_other(label, name, run)
  return function()
    local why, blocked = M.risk_other(name)
    if blocked then
      return notify(("%s %s: não rodei. %s"):format(label, name, why), vim.log.levels.WARN)
    end
    ui.ask_yes(("%s %s?%s"):format(label, name, why and "\n" .. why or ""), run, true)
  end
end

--- reiniciar: o ssh só com a configuração válida (com erro, ele não voltaria)
function M.restart_command(unit, server)
  local s = sudo(server)
  local check = unit:match("^sshd?$") and s .. "sshd -t && " or ""
  return check .. s .. "systemctl restart " .. unit .. " && systemctl status --no-pager -n 5 " .. unit
end

--- serviços que você parou por aqui: somem do "rodando", mas continuam nesta lista
M.stopped_file = vim.fn.stdpath("state") .. "/servicos-parados.json"
local function stopped_store()
  M._stopped = M._stopped or require("custom.base.ajustes_salvos").abrir(M.stopped_file)
  return M._stopped
end

local function stopped_of(server)
  return stopped_store().pegar(server and server.name or "este PC")
end

--- saída do comando de M.services → { {unit, desc, state = "rodando"|"falhou"|"parado"} }
function M.parse_services(out)
  local list, seen = {}, {}
  local units, shown = out:match("^(.-)@@parados\n(.*)$")
  for line in (units or out):gmatch("[^\n]+") do
    local unit, active, desc = line:gsub("^[^%w@_]+", ""):match("^(%S+)%.service%s+%S+%s+(%S+)%s+%S+%s+(.*)$")
    if unit then
      seen[unit] = true
      list[#list + 1] = { unit = unit, desc = desc, state = active == "failed" and "falhou" or "rodando" }
    end
  end
  for block in ((shown or "") .. "\n\n"):gmatch("(.-)\n\n+") do
    local unit = block:match("Id=(%S+)%.service")
    if unit and not seen[unit] and not block:find("LoadState=not-found", 1, true) then
      seen[unit] = true
      list[#list + 1] = { unit = unit, desc = block:match("Description=([^\n]*)") or "", state = "parado" }
    end
  end
  local order = { falhou = 1, parado = 2, rodando = 3 }
  table.sort(list, function(a, b)
    if a.state ~= b.state then
      return order[a.state] < order[b.state]
    end
    return a.unit < b.unit
  end)
  return list
end

function M.services(server)
  if not server and not O.is_linux then
    return M.local_services_other()
  end
  local stopped = stopped_of(server)
  local cmd = "systemctl list-units --type=service --state=running,failed --no-legend --plain --no-pager"
  if next(stopped) then
    local units = vim.tbl_map(function(u)
      return "'" .. u .. ".service'"
    end, vim.tbl_keys(stopped))
    cmd = cmd
      .. " && echo @@parados && systemctl show --no-pager -p Id,Description,LoadState "
      .. table.concat(units, " ")
  end
  Ssh.run(server, cmd, function(ok, out, err)
    if not ok then
      if err:find("not found") or err:find("not been booted with systemd") or err:find("Failed to connect to bus") then
        err = ("%s não usa systemd (container, WSL ou outro sistema de inicialização): não há serviços systemd para listar"):format(
          server and server.name or "este PC"
        )
      end
      return notify(err, vim.log.levels.ERROR)
    end
    local list = M.parse_services(out)
    for _, s in ipairs(list) do
      if s.state == "rodando" and stopped[s.unit] then -- voltou a rodar
        stopped[s.unit] = nil
        stopped_store().salvar()
      end
    end
    vim.ui.select(list, {
      prompt = "Serviços: com falha, parados por aqui e rodando" .. where(server),
      format_item = function(s)
        local mark = s.state == "falhou" and "✗ falhou  " or s.state == "parado" and "○ parado  " or ""
        return ("%s%-32s %s"):format(mark, s.unit, s.desc)
      end,
    }, function(s)
      if not s then
        return
      end
      -- parar sempre pergunta; reiniciar só quando derruba mais do que o próprio serviço
      local function guarded(act, label, run)
        local why, blocked = M.risk(s.unit, server, act)
        if blocked then
          return notify(
            ("%s %s: não rodei. %s Se precisar mesmo, faça por um terminal."):format(label, s.unit, why),
            vim.log.levels.WARN
          )
        elseif not why and act == "restart" then
          return run()
        end
        ui.ask_yes(("%s %s%s?%s"):format(label, s.unit, where(server), why and "\n" .. why or ""), run, true)
      end
      local actions = {
        {
          "Status",
          function()
            output_view("systemctl status " .. s.unit, server, "systemctl status --no-pager -n 30 " .. s.unit)
          end,
        },
        {
          "Logs ao vivo",
          function()
            Ssh.term(server, sudo(server) .. "journalctl -u " .. s.unit .. " -f -n 200", "logs " .. s.unit)
          end,
        },
        {
          s.state == "rodando" and "Reiniciar" or "Iniciar",
          function()
            guarded("restart", s.state == "rodando" and "Reiniciar" or "Iniciar", function()
              Ssh.term(server, M.restart_command(s.unit, server), "restart " .. s.unit)
            end)
          end,
        },
        {
          "Parar",
          function()
            guarded("stop", "Parar", function()
              stopped[s.unit] = true
              stopped_store().salvar()
              Ssh.term(server, sudo(server) .. "systemctl stop " .. s.unit, "stop " .. s.unit)
            end)
          end,
        },
      }
      if s.state ~= "rodando" then
        table.remove(actions) -- já está parado
      end
      vim.ui.select(actions, {
        prompt = s.unit,
        format_item = function(a)
          return a[1]
        end,
      }, function(a)
        if a then
          a[2]()
        end
      end)
    end)
  end)
end

function M.docker(server)
  local format = "{{.Names}}\t{{.Image}}\t{{.Status}}\t{{.Ports}}"
  local function list_containers(cb)
    if server then
      return Ssh.run(server, "docker ps -a --format '" .. format .. "'", cb)
    end
    local ok = pcall(
      vim.system,
      { "docker", "ps", "-a", "--format", format },
      { text = true },
      vim.schedule_wrap(function(res)
        cb(res.code == 0, res.stdout or "", res.stderr or "")
      end)
    )
    if not ok then
      cb(false, "", "docker não encontrado neste PC")
    end
  end
  list_containers(function(ok, out, err)
    if not ok then
      if
        err:find("docker: command not found")
        or err:find("docker: not found")
        or err:find("docker não encontrado")
      then
        return notify(
          ("Docker não está instalado em %s. %s"):format(
            server and server.name or "este PC",
            server and "Instale pelo menu do servidor → Preparar servidor (segurança + Docker)"
              or "Instale com o DevCheck (:DevCheck) ou https://docs.docker.com/engine/install/"
          ),
          vim.log.levels.ERROR
        )
      end
      if err:find("permission denied") then
        err = err
          .. "\n→ o usuário não está no grupo docker: menu do servidor → Preparar servidor"
          .. " (ou no servidor: sudo usermod -aG docker $USER e entre de novo)"
      end
      return notify("docker: " .. err, vim.log.levels.ERROR)
    end
    local list = {}
    for line in out:gmatch("[^\n]+") do
      local f = vim.split(line, "\t")
      list[#list + 1] = { name = f[1], image = f[2], status = f[3], ports = f[4] or "" }
    end
    if #list == 0 then
      return notify("Nenhum container" .. where(server))
    end
    vim.ui.select(list, {
      prompt = "Containers" .. where(server),
      format_item = function(c)
        return ("%-24s %-28s %-22s %s"):format(c.name, c.image, c.status, c.ports)
      end,
    }, function(c)
      if not c then
        return
      end
      local actions = {
        {
          "Logs ao vivo",
          function()
            Ssh.term(server, "docker logs -f --tail 200 " .. c.name, "logs " .. c.name)
          end,
        },
        {
          "Shell dentro do container",
          function()
            Ssh.term(
              server,
              "docker exec -it " .. c.name .. ' sh -c "command -v bash >/dev/null && exec bash || exec sh"',
              "shell " .. c.name
            )
          end,
        },
        {
          "Reiniciar",
          function()
            Ssh.term(
              server,
              "docker restart " .. c.name .. " && docker ps --filter name=" .. c.name,
              "restart " .. c.name
            )
          end,
        },
        {
          "Parar",
          function()
            Ssh.term(server, "docker stop " .. c.name, "stop " .. c.name)
          end,
        },
        {
          "Iniciar",
          function()
            Ssh.term(server, "docker start " .. c.name, "start " .. c.name)
          end,
        },
        {
          "Uso de CPU/memória",
          function()
            output_view("docker stats " .. c.name, server, "docker stats --no-stream " .. c.name)
          end,
        },
      }
      vim.ui.select(actions, {
        prompt = c.name,
        format_item = function(a)
          return a[1]
        end,
      }, function(a)
        if a then
          a[2]()
        end
      end)
    end)
  end)
end

--- porta para o ufw: 8080, 8080/tcp, 8080/udp → ok, motivo
function M.check_ufw_port(p)
  local n, proto = p:match("^(%d+)/?(%a*)$")
  if n and ui.valid_port(n) and (proto == "" or proto == "tcp" or proto == "udp") then
    return true
  end
  return false,
    ("Porta inválida: “%s” — use um número de 1 a 65535, opcionalmente com /tcp ou /udp (ex: 8080/tcp)"):format(
      p
    )
end

--- IPv4/IPv6 com /máscara opcional (vai para um comando de shell) → ok, motivo
function M.check_ip(ip)
  if
    ip:match("^%d+%.%d+%.%d+%.%d+$")
    or ip:match("^%d+%.%d+%.%d+%.%d+/%d+$")
    or (ip:find(":") and ip:match("^[%x:]+/?%d*$"))
  then
    return true
  end
  return false, ("IP inválido: “%s” — ex: 192.168.0.20, ou a rede toda: 192.168.0.0/24"):format(ip)
end

function M.firewall(server)
  if not server and not O.is_linux then
    return M.local_firewall_other()
  end
  local s = sudo(server)
  local ssh_port = server and tonumber(server.port) or 22
  -- só aqui: executar_com_previa carrega o publicar/, que volta para a área
  local function Exec()
    return require("custom.servidores.executar_com_previa")
  end
  local actions = {
    {
      "Ver regras",
      function()
        Ssh.term(server, s .. "ufw status verbose", "ufw status")
      end,
    },
    {
      "Liberar porta",
      function()
        ui.input_valid("Porta a liberar (ex: 8080, 443, 5432/tcp): ", "", M.check_ufw_port, function(p)
          Ssh.term(server, s .. "ufw allow " .. p .. " && " .. s .. "ufw status", "ufw allow " .. p)
        end)
      end,
    },
    {
      "Liberar porta só para um IP",
      function()
        ui.input_valid("IP de origem (ex: 192.168.0.20 ou 192.168.0.0/24): ", "", M.check_ip, function(ip)
          ui.input_port("Porta: ", nil, function(p)
            Ssh.term(
              server,
              ("%sufw allow from %s to any port %d && %sufw status"):format(s, ip, p, s),
              "ufw allow " .. p
            )
          end)
        end)
      end,
    },
    {
      "Remover regra",
      function()
        Exec().run_script(server, M.firewall_delete_script(ssh_port), "ufw delete")
      end,
    },
    {
      "Ativar firewall",
      function()
        Exec().confirm_run(server, "Ativar firewall", M.firewall_on_script(ssh_port), nil, {
          "Libera o SSH (a porta cadastrada e as que o sshd usa de verdade) e liga o ufw.",
          "Mostra o que está em uso; para deixar outra porta aberta, use antes “Liberar porta”.",
        })
      end,
    },
  }
  vim.ui.select(actions, {
    prompt = "Firewall (ufw)" .. where(server),
    format_item = function(a)
      return a[1]
    end,
  }, function(a)
    if a then
      a[2]()
    end
  end)
end

--- escolhe uma ação de uma lista {rótulo, função}
local function pick(actions, prompt)
  vim.ui.select(actions, {
    prompt = prompt,
    format_item = function(a)
      return a[1]
    end,
  }, function(a)
    if a then
      a[2]()
    end
  end)
end

local function ps(cmd)
  return { "powershell.exe", "-NoProfile", "-ExecutionPolicy", "Bypass", "-Command", cmd }
end

--- Serviços deste PC no macOS (launchctl) e no Windows (Get-Service)
function M.local_services_other()
  if O.is_win then
    local list_cmd =
      ps("Get-Service | Where-Object Status -eq 'Running' | ForEach-Object { \"$($_.Name)`t$($_.DisplayName)\" }")
    vim.system(
      list_cmd,
      { text = true },
      vim.schedule_wrap(function(res)
        local list = {}
        for line in (res.stdout or ""):gmatch("[^\r\n]+") do
          local name, desc = line:match("^([^\t]+)\t(.*)$")
          if name then
            list[#list + 1] = { name = name, desc = desc }
          end
        end
        vim.ui.select(list, {
          prompt = "Serviços rodando · Windows",
          format_item = function(x)
            return ("%-32s %s"):format(x.name, x.desc)
          end,
        }, function(x)
          if not x then
            return
          end
          local n = x.name:gsub("'", "''")
          pick({
            {
              "Status",
              function()
                Ssh.term(
                  nil,
                  ps(("Get-Service '%s' | Format-List *; Read-Host 'Enter para fechar'"):format(n)),
                  "status " .. x.name
                )
              end,
            },
            {
              "Eventos da última hora",
              function()
                Ssh.term(
                  nil,
                  ps(
                    ("Get-WinEvent -FilterHashtable @{LogName='System'; StartTime=(Get-Date).AddHours(-1)} -ErrorAction SilentlyContinue | Where-Object Message -match '%s' | Select-Object -First 30 | Format-List TimeCreated,Message; Read-Host 'Enter para fechar'"):format(
                      n
                    )
                  ),
                  "eventos " .. x.name
                )
              end,
            },
            {
              "Reiniciar (administrador)",
              guard_other("Reiniciar", x.name, function()
                Ssh.term(
                  nil,
                  O.script_cmd(
                    ("Restart-Service '%s'; Get-Service '%s'; Read-Host 'Enter para fechar'"):format(n, n),
                    true
                  ),
                  "restart " .. x.name
                )
              end),
            },
            {
              "Parar (administrador)",
              guard_other("Parar", x.name, function()
                Ssh.term(
                  nil,
                  O.script_cmd(
                    ("Stop-Service '%s'; Get-Service '%s'; Read-Host 'Enter para fechar'"):format(n, n),
                    true
                  ),
                  "stop " .. x.name
                )
              end),
            },
          }, x.name)
        end)
      end)
    )
    return
  end
  -- macOS: agentes/daemons do launchd com processo rodando
  vim.system(
    { "launchctl", "list" },
    { text = true },
    vim.schedule_wrap(function(res)
      local list = {}
      for line in (res.stdout or ""):gmatch("[^\n]+") do
        local pid, status, label = line:match("^(%S+)%s+(%S+)%s+(%S+)$")
        if pid and pid:match("^%d+$") then
          list[#list + 1] = { label = label, pid = pid, status = status }
        end
      end
      table.sort(list, function(a, b)
        return a.label < b.label
      end)
      vim.ui.select(list, {
        prompt = "Serviços rodando · macOS (launchd)",
        format_item = function(x)
          return ("%-48s pid %s"):format(x.label, x.pid)
        end,
      }, function(x)
        if not x then
          return
        end
        local q = O.quote(x.label)
        pick({
          {
            "Status",
            function()
              Ssh.term(
                nil,
                "launchctl print gui/$(id -u)/" .. q .. " 2>/dev/null || launchctl print system/" .. q,
                "status " .. x.label
              )
            end,
          },
          {
            "Logs ao vivo",
            function()
              Ssh.term(
                nil,
                "log stream --style compact --predicate "
                  .. O.quote('subsystem == "' .. x.label .. '" OR processIdentifier == ' .. x.pid),
                "logs " .. x.label
              )
            end,
          },
          {
            "Reiniciar",
            guard_other("Reiniciar", x.label, function()
              Ssh.term(
                nil,
                "launchctl kickstart -k gui/$(id -u)/" .. q .. " || sudo launchctl kickstart -k system/" .. q,
                "restart " .. x.label
              )
            end),
          },
          {
            "Parar",
            guard_other("Parar", x.label, function()
              Ssh.term(nil, "launchctl stop " .. q .. " || sudo launchctl stop " .. q, "stop " .. x.label)
            end),
          },
        }, x.label)
      end)
    end)
  )
end

--- Firewall deste PC no Windows (Firewall do Windows) e no macOS (firewall de apps)
function M.local_firewall_other()
  if O.is_win then
    return pick({
      {
        "Ver estado e regras de entrada ativas",
        function()
          Ssh.term(
            nil,
            ps(
              "Get-NetFirewallProfile | Format-Table Name,Enabled; Get-NetFirewallRule -Direction Inbound -Enabled True -Action Allow | Select-Object -First 60 DisplayName,Profile | Format-Table -AutoSize; Read-Host 'Enter para fechar'"
            ),
            "firewall"
          )
        end,
      },
      {
        "Liberar porta só para a rede local (administrador)",
        function()
          ui.input_port("Porta TCP: ", nil, function(p)
            local script = O.firewall_allow_lan(p)
            Ssh.term(nil, O.script_cmd(script, true), "liberar " .. p)
          end)
        end,
      },
      {
        "Remover regras criadas pelo Neovim (administrador)",
        function()
          Ssh.term(
            nil,
            O.script_cmd(
              "Get-NetFirewallRule -Name 'nvim-*' -ErrorAction SilentlyContinue | Remove-NetFirewallRule; Write-Host 'Regras nvim-* removidas'; Read-Host 'Enter para fechar'",
              true
            ),
            "firewall"
          )
        end,
      },
      {
        "Ativar o firewall (administrador)",
        function()
          Ssh.term(
            nil,
            O.script_cmd(
              "Set-NetFirewallProfile -All -Enabled True; Get-NetFirewallProfile | Format-Table Name,Enabled; Read-Host 'Enter para fechar'",
              true
            ),
            "firewall"
          )
        end,
      },
    }, "Firewall do Windows")
  end
  local fw = "/usr/libexec/ApplicationFirewall/socketfilterfw"
  pick({
    {
      "Ver estado e apps permitidos",
      function()
        Ssh.term(nil, fw .. " --getglobalstate; " .. fw .. " --getstealthmode; " .. fw .. " --listapps", "firewall")
      end,
    },
    {
      "Ativar o firewall",
      function()
        Ssh.term(nil, "sudo " .. fw .. " --setglobalstate on && " .. fw .. " --getglobalstate", "firewall")
      end,
    },
    {
      "Permitir um programa (caminho)",
      function()
        ui.input_valid("Caminho do programa (ex: /opt/homebrew/bin/node): ", "", function(p)
          if vim.fn.executable(p) == 1 then
            return true
          end
          return false, "Programa não encontrado: " .. p .. " (use o caminho completo; descubra com: which node)"
        end, function(p)
          Ssh.term(
            nil,
            ("sudo %s --add %s && sudo %s --unblockapp %s"):format(fw, O.quote(p), fw, O.quote(p)),
            "firewall"
          )
        end, { completion = "file" })
      end,
    },
  }, "Firewall do macOS (por aplicativo)")
end

return M
