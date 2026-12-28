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
--- Argumentos do ssh até o destino (sem comando remoto)
local function ssh_base(s, opts)
  local cmd = { "ssh" }
  if opts and opts.batch then
    -- accept-new: servidor novo entra sem precisar abrir o terminal antes para
    -- dizer "yes"; chave que MUDOU continua bloqueada (possível ataque)
    vim.list_extend(cmd, { "-o", "BatchMode=yes", "-o", "ConnectTimeout=6", "-o", "StrictHostKeyChecking=accept-new" })
  else
    -- sem isto, servidor fora do alcance deixa o terminal vazio ~2 min
    vim.list_extend(cmd, { "-o", "ConnectTimeout=10" })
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
    .. " e usar 443 aqui (Corrigir IP/porta/usuário), ou usar a internet do celular neste PC"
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
  local function ask(why, problem)
    vim.ui.select({ "Tentar de novo", "Corrigir IP/porta/usuário", "Continuar mesmo assim", "Cancelar" }, {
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
      ask(M.ssh_error_hint(server, err), "não deixou entrar")
    end)
  end
  if not server.host then
    return login() -- alias sem HostName: o ssh resolve sozinho
  end
  local target = (server.host:find(":") and "[%s]:%s" or "%s:%s"):format(server.host, server.port or 22)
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
    ask(M.ssh_error_hint(server, stderr))
  end)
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
