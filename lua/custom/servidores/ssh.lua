------------------------------------------------------------------
-- SERVIDORES · SSH: montar o comando ssh, rodar algo no servidor (ou
-- local), abrir um terminal, testar a conexão antes de agir e explicar em
-- português por que o SSH falhou.
--
-- Coletas usam ssh -o BatchMode=yes (precisa de chave; o menu do servidor
-- tem "Copiar minha chave"). Ações com senha/sudo abrem num terminal.
------------------------------------------------------------------
local M = {}
local O = require("custom.base.sistema_operacional") -- diferenças entre Linux, macOS e Windows
local Dados = require("custom.servidores.dados_salvos")
local Monitor = require("custom.servidores.monitor")
local ui = require("custom.base.avisos_e_perguntas")
local notify = ui.notifier("Servidores")
---------------------------------------------------------------
-- Execução local / remota
---------------------------------------------------------------
-- servidores que o ssh alcança por ProxyJump/ProxyCommand (visto pelo M.route)
M.proxied = {} ---@type table<string, boolean>

--- Argumentos do ssh até o destino (sem comando remoto)
local function ssh_base(s, opts)
  local cmd = { "ssh" }
  local proxied = M.proxied[s.alias or s.host] -- por um salto ou pelo Tor, entrar demora mais
  if opts and opts.batch then
    -- accept-new: servidor novo entra sem precisar abrir o terminal antes para
    -- dizer "yes"; chave que MUDOU continua bloqueada (possível ataque)
    vim.list_extend(cmd, {
      "-o",
      "BatchMode=yes",
      "-o",
      "ConnectTimeout=" .. (proxied and 30 or 6),
      "-o",
      "StrictHostKeyChecking=accept-new",
    })
    -- a rede caiu no meio: desiste em ~45 s. Comando demorado não é cortado, o servidor responde
    vim.list_extend(cmd, { "-o", "ServerAliveInterval=15", "-o", "ServerAliveCountMax=3" })
  else
    -- sem isto, servidor fora do alcance deixa o terminal vazio ~2 min
    vim.list_extend(cmd, { "-o", "ConnectTimeout=" .. (proxied and 30 or 10) })
    -- a rede caiu: sem isto o terminal congela. Tolera 5 min para uma queda curta não
    -- matar um Aplicar em andamento no servidor
    vim.list_extend(cmd, { "-o", "ServerAliveInterval=30", "-o", "ServerAliveCountMax=10" })
  end
  if opts and opts.tty then
    cmd[#cmd + 1] = "-t"
  end
  vim.list_extend(cmd, Dados.config.ssh_options or {})
  if not s.alias then
    if s.port and tostring(s.port) ~= "22" then
      vim.list_extend(cmd, { "-p", tostring(s.port) })
    end
    if s.key and s.key ~= "" then
      vim.list_extend(cmd, { "-i", vim.fn.expand(s.key) })
    end
  end
  cmd[#cmd + 1] = s.alias or ((s.user and s.user ~= "" and (s.user .. "@") or "") .. s.host)
  return cmd
end
M.ssh_base = ssh_base

--- saída do `ssh -G` → { host, port, proxy? } (proxy = o salto ou comando usado)
function M.parse_route(text)
  local r = {}
  for line in (text or ""):gmatch("[^\r\n]+") do
    local k, v = line:match("^(%S+)%s+(.+)$")
    if k == "hostname" then
      r.host = v
    elseif k == "port" then
      r.port = tonumber(v)
    elseif (k == "proxyjump" or k == "proxycommand") and v ~= "none" then
      r.proxy = v
    end
  end
  return r
end

--- por onde o ssh vai até o servidor, segundo o ~/.ssh/config. Só lê a configuração, sem
--- conectar nem travar a tela → cb({ host?, port?, proxy? }); {} se não deu para saber
function M.route(server, cb)
  local key = server.alias or server.host
  local cmd = ssh_base(server, { batch = true })
  table.insert(cmd, 2, "-G")
  local ok = pcall(
    vim.system,
    cmd,
    { text = true, timeout = 5000 },
    vim.schedule_wrap(function(res)
      local r = res.code == 0 and M.parse_route(res.stdout) or {}
      if key then
        M.proxied[key] = r.proxy ~= nil or nil
      end
      cb(r)
    end)
  )
  if not ok then
    cb({})
  end
end

--- túnel da Central (~/.local/bin/tunel) que sabe levar o SSH de um servidor → caminho ou nil
function M.tunnel_bin()
  local bin = vim.fn.exepath("tunel")
  bin = bin ~= "" and bin or vim.fn.expand("~/.local/bin/tunel")
  if vim.fn.executable(bin) ~= 1 or vim.fn.executable("socat") ~= 1 then
    return nil
  end
  local f = io.open(bin, "r")
  local text = f and f:read("*a") or ""
  if f then
    f:close()
  end
  return text:find("servidores_cmd", 1, true) and bin or nil
end

--- o túnel serve para este servidor? (pelo Tor só se chega a endereço público)
local function tunnel_helps(server)
  return server.host and not Dados.is_private(server.host) and M.tunnel_bin() ~= nil
end

--- a falha tem cara de rede que bloqueia SSH?
function M.looks_blocked(stderr)
  for _, p in ipairs({
    "timed out",
    "Connection reset",
    "Connection closed",
    "kex_exchange_identification",
    "banner exchange",
    "Network is unreachable",
  }) do
    if (stderr or ""):find(p, 1, true) then
      return true
    end
  end
  return false
end

--- Rede /24 de um IPv4 ("192.168.1.17" → "192.168.1")
local function net24(ip)
  return (ip or ""):match("^(%d+%.%d+%.%d+)%.%d+$")
end

--- Dica em português para a falha do ssh (código 255): o servidor não é
--- alcançável é bem diferente de "falta a chave"
--- o servidor responde em outra porta comum (443/80)? → porta ou nil.
--- Espera no máximo ~3 s (só é chamado depois de uma falha de conexão).
local function other_port_answers(host, ssh_port)
  for _, p in ipairs({ 443, 80 }) do
    if p ~= ssh_port then
      local res
      Monitor.check(("%s:%d"):format(host, p), function(up)
        res = up
      end)
      vim.wait(1500, function()
        return res ~= nil
      end, 20)
      if res then
        return p
      end
    end
  end
end

--- Texto para "a porta SSH não chega": se o servidor responde na 443/80,
--- quem bloqueia é a rede deste PC (escola, empresa, Wi-Fi público).
local function blocked_by_network(host, port)
  local other = other_port_answers(host, port)
  if not other then
    return nil
  end
  return (
    "%s responde na porta %d, mas a porta SSH %d não chega: a rede deste PC (escola, empresa, Wi-Fi público)"
    .. " provavelmente bloqueia essa porta. Alternativas: fazer o SSH do servidor escutar também na porta 443"
    .. " e usar 443 aqui (Corrigir IP/porta/usuário), ligar o túnel da Central (Tor) ou usar a internet do celular"
  ):format(host, other, port)
end

--- Explica uma falha do ssh. `quick`: sem a checagem de rede (≈3 s), para
--- telas que explicam vários servidores de uma vez (painel).
function M.ssh_error_hint(server, stderr, quick)
  stderr = stderr or ""
  local host = server.host or server.alias or "?"
  local port = tonumber(server.port) or 22
  local unreachable = stderr:find("timed out")
    or stderr:find("No route to host")
    or stderr:find("Network is unreachable")
  if not quick and server.host and (unreachable or stderr:find("Connection refused")) then
    local blocked = blocked_by_network(server.host, port)
    if blocked then
      return blocked
    end
  end
  if unreachable then
    local mine = O.lan_ip()
    if Dados.is_private(host) and net24(host) and net24(mine) and net24(host) ~= net24(mine) then
      return ("%s é da rede %s.x e este PC está na %s.x: conecte-se à mesma rede do servidor, ou o IP dele mudou"):format(
        host,
        net24(host),
        net24(mine)
      )
    end
    if stderr:find("No route to host") and Dados.is_private(host) then
      return "nenhuma máquina ligada em "
        .. host
        .. " nesta rede: o servidor está desligado ou o IP mudou (confira no servidor com: ip -4 addr)"
    end
    return host
      .. " não responde: servidor desligado, IP errado, firewall do servidor"
      .. " ou a rede deste PC bloqueando a porta SSH (escolas e empresas costumam bloquear)"
  elseif stderr:find("Connection refused") then
    return "a máquina responde, mas nada escuta na porta SSH "
      .. tostring(server.port or 22)
      .. " (SSH desligado ou porta errada)"
  elseif stderr:find("Could not resolve") or stderr:find("Name or service not known") then
    return "o nome " .. host .. " não existe no DNS: confira o endereço"
  elseif stderr:find("Permission denied") then
    if server.user == "root" then
      -- o "Preparar servidor" e o Ubuntu desktop usam PermitRootLogin no
      return "o servidor não aceita entrar como root (PermitRootLogin no) ou a chave não está autorizada:"
        .. " troque o usuário em Corrigir IP/porta/usuário (ex: o seu usuário de lá)"
    end
    return "a chave deste aparelho não está autorizada no destino: menu do servidor → Copiar minha chave"
      .. " (destino é um PC com este Neovim? lá: <leader>kh → Receber)"
  elseif stderr:find("Host key verification failed") or stderr:find("REMOTE HOST IDENTIFICATION HAS CHANGED") then
    return "a chave do servidor mudou ou é desconhecida: abra o SSH (terminal) uma vez para confirmar"
  elseif M.looks_blocked(stderr) then
    return "a conexão abriu e foi cortada antes do login: típico de rede que bloqueia SSH (escola, empresa,"
      .. " Wi-Fi público), ou do servidor barrando este IP por um tempo (fail2ban). Saídas: "
      .. (tunnel_helps(server) and "o túnel da Central (Tor), " or "")
      .. "a internet do celular, ou o SSH do servidor na porta 443"
  end
  return "falha no SSH"
end

--- Corrige o endereço/porta/usuário de um servidor salvo → cb(servidor atualizado)
function M.edit_server(server, cb)
  if server.from_ssh_config then
    return notify(
      ("%s vem do ~/.ssh/config: corrija HostName/Port lá (Host %s)"):format(server.name, server.name),
      vim.log.levels.WARN
    )
  end
  ui.input_valid("Host/IP: ", server.host or "", Dados.check_host, function(text)
    local host, typed_port, typed_user = Dados.parse_host(text)
    ui.input_port("Porta SSH: ", typed_port or server.port or 22, function(port)
      ui.input("Usuário: ", typed_user or server.user or "root", function(user)
        local data = Dados.load()
        for _, s in ipairs(data.servers) do
          if s.name == server.name then
            s.host, s.port, s.user = host, port, user ~= "" and user or nil
          end
        end
        Dados.save(data)
        notify(("%s agora é %s@%s:%d"):format(server.name, user ~= "" and user or "(usuário padrão)", host, port))
        if cb then
          cb(Dados.server_by_name(server.name))
        end
      end)
    end, { why = "a porta do SSH costuma ser 22" })
  end)
end

--- Testa se o servidor responde na porta SSH antes de uma ação.
--- Fora do ar: explica o motivo e oferece tentar de novo / corrigir / seguir.
--- opts.login: também entra de verdade (chave, sem senha) — para o que roda
--- em segundo plano, como o envio do código no deploy
function M.ensure_reachable(server, action, opts)
  opts = opts or {}
  local TUNNEL = "Passar este servidor pelo túnel da Central (Tor)"
  local function ask(why, problem, blocked)
    local items = { "Tentar de novo", "Corrigir IP/porta/usuário", "Continuar mesmo assim", "Cancelar" }
    if blocked and tunnel_helps(server) then
      table.insert(items, 2, TUNNEL)
    end
    vim.ui.select(items, {
      prompt = ("%s %s: %s"):format(server.name, problem or "não responde", why),
    }, function(choice)
      if choice == "Tentar de novo" then
        M.ensure_reachable(server, action, opts)
      elseif choice == "Corrigir IP/porta/usuário" then
        M.edit_server(server, function(s)
          if s then
            M.ensure_reachable(s, action, opts)
          end
        end)
      elseif choice == "Continuar mesmo assim" then
        action(server)
      elseif choice == TUNNEL then
        M.use_tunnel(server, function()
          M.ensure_reachable(server, action, opts)
        end)
      end
    end)
  end
  local function login()
    if not opts.login then
      return action(server)
    end
    M.run(server, "true", function(ok, _, err)
      if ok then
        return action(server)
      end
      ask(M.ssh_error_hint(server, err), "não deixou entrar", M.looks_blocked(err))
    end)
  end
  --- há um salto no caminho: a porta não se testa direto, quem testa é o próprio ssh
  local function through(proxy)
    notify(("Verificando %s (pelo ~/.ssh/config: %s)..."):format(server.name, proxy))
    local cmd = vim.list_extend(ssh_base(server, { batch = true }), { "true" })
    vim.system(
      cmd,
      { text = true, timeout = 60000 },
      vim.schedule_wrap(function(res)
        local err = res.stderr or ""
        -- pediu senha: chegou no servidor; só importa para o que roda em segundo plano
        if res.code ~= 255 and res.code ~= 124 or (not opts.login and err:find("Permission denied")) then
          return action(server)
        end
        local why = err:find("Permission denied") and M.ssh_error_hint(server, err, true)
          or (vim.trim(err):match("[^\n]*$") ~= "" and vim.trim(err):match("[^\n]*$") or "sem resposta em 60 s")
        ask(("%s\n(o caminho até ele passa por: %s)"):format(why, proxy))
      end)
    )
  end
  local function direct(host, port)
    local target = (host:find(":") and "[%s]:%s" or "%s:%s"):format(host, port)
    notify("Verificando " .. server.name .. " (" .. target .. ")...")
    Monitor.check(target, function(ok, detail)
      if ok then
        return login()
      end
      -- erros do teste de porta (libuv) → mesmas mensagens do ssh
      local stderr = detail
      if detail:find("tempo esgotado") then
        stderr = "timed out"
      elseif detail:find("recusada") then
        stderr = "Connection refused"
      elseif detail:find("EHOSTUNREACH") or detail:find("ENETUNREACH") then
        stderr = "No route to host"
      elseif detail:find("^DNS") then
        stderr = "Could not resolve"
      end
      ask(M.ssh_error_hint(server, stderr), nil, M.looks_blocked(stderr))
    end)
  end
  M.route(server, function(route)
    if route.proxy then
      return through(route.proxy)
    elseif not server.host then
      return login() -- alias sem HostName: o ssh resolve sozinho
    end
    direct(route.host or server.host, route.port or server.port or 22)
  end)
end

--- põe o servidor na lista do túnel da Central e liga o Tor; o comando mostra o que muda
--- no ~/.ssh/config e pergunta antes. done() só se deu certo
function M.use_tunnel(server, done)
  local bin = vim.fn.shellescape(M.tunnel_bin() or "tunel")
  local Exec = require("custom.servidores.executar_com_previa")
  Exec.confirm_run(
    nil,
    "SSH de " .. server.name .. " pelo túnel",
    ("%s servidores add %s && { %s _ssh-ativo || %s tor; }"):format(bin, vim.fn.shellescape(server.host), bin, bin),
    function(code)
      Exec.finished("Túnel")(code)
      if code == 0 then
        done()
      end
    end,
    {
      "Só o SSH deste servidor passa pelo Tor, e só com o túnel ligado (desligar: tunel down).",
      "Use só onde você tem permissão: escola ou empresa pode proibir túnel.",
    }
  )
end

--- Roda `sh` (string de shell) local (server=nil) ou via ssh, sem interação.
--- cb(ok, stdout, stderr) no loop principal.
function M.run(server, sh, cb)
  local cmd = server and vim.list_extend(ssh_base(server, { batch = true }), { sh }) or O.shell(sh)
  vim.system(
    cmd,
    { text = true },
    vim.schedule_wrap(function(res)
      local err = res.stderr or ""
      if server and res.code == 255 then
        err = err .. "\n(" .. M.ssh_error_hint(server, err) .. ")"
      end
      cb(res.code == 0, res.stdout or "", err)
    end)
  )
end

--- Abre um terminal (interativo: senha do sudo, logs ao vivo, shell).
--- Local (server=nil): `sh` é uma linha de shell, ou uma lista de argumentos.
function M.term(server, sh, title)
  local cmd
  if server then
    cmd = vim.list_extend(ssh_base(server, { tty = true }), sh and { sh } or {})
  else
    cmd = type(sh) == "table" and sh or O.shell(sh)
  end
  title = " " .. (title or (type(sh) == "string" and sh) or "ssh") .. (server and (" · " .. server.name) or "") .. " "
  if _G.Snacks and Snacks.terminal then
    Snacks.terminal.open(
      cmd,
      { auto_close = false, win = { position = "float", width = 0.9, height = 0.85, title = title } }
    )
  else
    vim.cmd.tabnew()
    vim.fn.jobstart(cmd, { term = true })
    vim.cmd.startinsert()
  end
end

return M
