------------------------------------------------------------------
-- SERVIDORES: portas, rede, SSH, checagens/monitor, túneis, serviços e logs.
--
-- Módulo independente (só Neovim 0.10+ e ferramentas padrão do Linux:
-- ss, ip, ssh, curl; systemctl/journalctl/docker/ufw quando existirem).
-- O snacks.nvim é opcional (terminal flutuante). Para levar para outra
-- config: copie este arquivo e chame require("...servers").open().
--
--   :Servers            menu principal
--   :Servers portas | rede | remoto | checks | tuneis | servicos | docker | firewall | monitor
--   :Servers preparar | deploy | stack | vps    (lua/custom/deploy.lua)
--   :Servers painel | exportar | importar | ocultos | seguranca | compartilhar | ssh-local
--
-- Dados (FORA do git, contêm IPs): stdpath("data")/servers.json
--   {
--     "servers": [{ "name": "vps", "host": "1.2.3.4", "user": "root", "port": 22, "key": "~/.ssh/id_ed25519" }],
--     "checks":  [{ "name": "API", "target": "https://api.site.com/health" },
--                 { "name": "Postgres", "target": "1.2.3.4:5432" }],
--     "tunnels": [{ "name": "pg", "server": "vps", "local": 15432, "remote_host": "127.0.0.1", "remote": 5432 }]
--   }
-- Os hosts do ~/.ssh/config também aparecem na lista de servidores.
-- Coletas remotas usam ssh -o BatchMode=yes (precisa de chave SSH; o menu do
-- servidor tem "Copiar minha chave" = ssh-copy-id). Ações interativas e com
-- sudo abrem num terminal, onde a senha pode ser digitada.
------------------------------------------------------------------
local M = {}
local api, uv = vim.api, vim.uv
local O = require("custom.os") -- diferenças entre Linux, macOS e Windows

M.config = {
  file = vim.fn.stdpath("data") .. "/servers.json",
  interval = 60, -- segundos entre checagens do monitor
  timeout = 5000, -- ms por checagem
}

function M.setup(opts)
  M.config = vim.tbl_deep_extend("force", M.config, opts or {})
end

local function notify(msg, level)
  vim.notify(msg, level or vim.log.levels.INFO, { title = "Servidores" })
end

---------------------------------------------------------------
-- Dados (servers.json)
---------------------------------------------------------------
function M.load()
  local f = io.open(M.config.file, "r")
  local data = {}
  if f then
    local ok, decoded = pcall(vim.json.decode, f:read("*a"))
    f:close()
    data = ok and type(decoded) == "table" and decoded or {}
  end
  data.servers = data.servers or {}
  data.checks = data.checks or {}
  data.tunnels = data.tunnels or {}
  data.deploys = data.deploys or {} -- lua/custom/deploy.lua
  data.stacks = data.stacks or {}
  data.hidden = data.hidden or {} -- hosts do ~/.ssh/config ocultos no painel
  return data
end

function M.save(data)
  vim.fn.mkdir(vim.fs.dirname(M.config.file), "p")
  local f = assert(io.open(M.config.file, "w"))
  -- uma entrada por linha: fácil de editar à mão
  local out = { "{" }
  local keys = { "servers", "checks", "tunnels", "deploys", "stacks", "hidden" }
  for i, k in ipairs(keys) do
    out[#out + 1] = ('  "%s": ['):format(k)
    local list = data[k] or {}
    for j, item in ipairs(list) do
      out[#out + 1] = "    " .. vim.json.encode(item) .. (j < #list and "," or "")
    end
    out[#out + 1] = "  ]" .. (i < #keys and "," or "")
  end
  out[#out + 1] = "}"
  f:write(table.concat(out, "\n") .. "\n")
  f:close()
end

--- Hosts do ~/.ssh/config (sem curingas)
local function ssh_config_hosts()
  local f = io.open(vim.fn.expand("~/.ssh/config"), "r")
  if not f then
    return {}
  end
  local hosts, current = {}, {}
  for line in f:lines() do
    local key, value = line:match("^%s*(%w+)%s*=?%s*(.-)%s*$")
    key = key and key:lower()
    if key == "host" then
      current = {}
      for name in value:gmatch("%S+") do
        if not name:find("[*?!]") then
          local h = { name = name, alias = name, from_ssh_config = true }
          hosts[#hosts + 1] = h
          current[#current + 1] = h
        end
      end
    elseif key == "hostname" or key == "user" or key == "port" then
      for _, h in ipairs(current) do
        h[key == "hostname" and "host" or key] = value
      end
    end
  end
  f:close()
  for _, h in ipairs(hosts) do
    h.host = h.host or h.name
  end
  return hosts
end

--- Separa o que o usuário digitou em Host/IP: tira "http://", "usuário@",
--- caminho e ":porta" → host, porta (ou nil), usuário (ou nil)
function M.parse_host(text)
  local t = vim.trim(text or ""):gsub("^%a[%w+.-]*://", "")
  local user
  local u, rest = t:match("^([^@/]+)@(.+)$")
  if u then
    user, t = u, rest
  end
  t = t:gsub("/.*$", "")
  local v6, p6 = t:match("^%[([^%]]+)%]:?(%d*)$")
  if v6 then
    return v6, tonumber(p6), user
  end
  local h, p = t:match("^([^:]+):(%d+)$")
  if h then
    return h, tonumber(p), user
  end
  return t, nil, user
end

--- IP de rede local (não é alcançável pela internet)
function M.is_private(host)
  local a, b = (host or ""):match("^(%d+)%.(%d+)%.%d+%.%d+$")
  a, b = tonumber(a), tonumber(b)
  if
    host == "localhost"
    or host == "::1"
    or a == 127
    or a == 10
    or (a == 192 and b == 168)
    or (a == 172 and b and b >= 16 and b <= 31)
  then
    return true
  end
  return false
end

--- o host é este próprio PC?
function M.is_this_pc(host)
  if host == "localhost" or host == "::1" or (host or ""):match("^127%.") then
    return true
  end
  for _, addrs in pairs(uv.interface_addresses() or {}) do
    for _, a in ipairs(addrs) do
      if a.ip == host then
        return true
      end
    end
  end
  return false
end

function M.servers()
  local data = M.load()
  local list = vim.deepcopy(data.servers)
  local names, hidden = {}, {}
  for _, n in ipairs(data.hidden) do
    hidden[n] = true
  end
  for _, s in ipairs(list) do
    names[s.name] = true
    -- cadastro antigo com "IP:porta" no host: usa só o IP
    if s.host and s.host:find(":%d+$") and not s.host:find(":.*:") then
      s.host = M.parse_host(s.host)
    end
  end
  for _, h in ipairs(ssh_config_hosts()) do
    if not names[h.name] and not hidden[h.name] then
      list[#list + 1] = h
    end
  end
  return list
end

local function server_by_name(name)
  for _, s in ipairs(M.servers()) do
    if s.name == name then
      return s
    end
  end
end
M.server_by_name = server_by_name

---------------------------------------------------------------
-- Execução local / remota
---------------------------------------------------------------
--- Argumentos do ssh até o destino (sem comando remoto)
local function ssh_base(s, opts)
  local cmd = { "ssh" }
  if opts and opts.batch then
    vim.list_extend(cmd, { "-o", "BatchMode=yes", "-o", "ConnectTimeout=6" })
  else
    -- sem isto, servidor fora do alcance deixa o terminal vazio ~2 min
    vim.list_extend(cmd, { "-o", "ConnectTimeout=10" })
  end
  if opts and opts.tty then
    cmd[#cmd + 1] = "-t"
  end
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

--- Roda `sh` (string de shell) local (server=nil) ou via ssh, sem interação.
--- cb(ok, stdout, stderr) no loop principal.
--- Rede /24 de um IPv4 ("192.168.1.17" → "192.168.1")
local function net24(ip)
  return (ip or ""):match("^(%d+%.%d+%.%d+)%.%d+$")
end

--- Dica em português para a falha do ssh (código 255): o servidor não é
--- alcançável é bem diferente de "falta a chave"
function M.ssh_error_hint(server, stderr)
  stderr = stderr or ""
  local host = server.host or server.alias or "?"
  if stderr:find("timed out") or stderr:find("No route to host") or stderr:find("Network is unreachable") then
    local mine = O.lan_ip()
    if M.is_private(host) and net24(host) and net24(mine) and net24(host) ~= net24(mine) then
      return ("%s é da rede %s.x e este PC está na %s.x: conecte-se à mesma rede do servidor, ou o IP dele mudou"):format(
        host,
        net24(host),
        net24(mine)
      )
    end
    if stderr:find("No route to host") and M.is_private(host) then
      return "nenhuma máquina ligada em "
        .. host
        .. " nesta rede: o servidor está desligado ou o IP mudou (confira no servidor com: ip -4 addr)"
    end
    return host .. " não responde: servidor desligado, IP errado ou firewall bloqueando a porta SSH"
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
  vim.ui.input({ prompt = "Host/IP: ", default = server.host or "" }, function(text)
    if not text or vim.trim(text) == "" then
      return
    end
    local host, typed_port, typed_user = M.parse_host(text)
    vim.ui.input({ prompt = "Porta SSH: ", default = tostring(typed_port or server.port or 22) }, function(port)
      if port == nil then
        return
      end
      vim.ui.input({ prompt = "Usuário: ", default = typed_user or server.user or "root" }, function(user)
        if user == nil then
          return
        end
        local data = M.load()
        for _, s in ipairs(data.servers) do
          if s.name == server.name then
            s.host, s.port, s.user = host, tonumber(port) or 22, user ~= "" and user or nil
          end
        end
        M.save(data)
        notify(("%s agora é %s@%s:%s"):format(server.name, user, host, port))
        if cb then
          cb(server_by_name(server.name))
        end
      end)
    end)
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
  M.check(target, function(ok, detail)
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

---------------------------------------------------------------
-- Janela de lista genérica (flutuante, com atalhos e atualização)
---------------------------------------------------------------
---@class ServersView
---@field title string
---@field render fun(cb: fun(lines: string[], items?: table<integer, any>, hl?: {[1]:integer, [2]:string}[]))
---@field keys? {[1]:string, [2]:fun(item:any, view:table), [3]:string}[]
---@field every? integer auto-atualização em segundos (tecla "a" liga/desliga)
---@field footer? string[] itens do rodapé (padrão: todas as teclas)
---@field fit? boolean altura acompanha o conteúdo

local ns = api.nvim_create_namespace("custom_servers")

function M.view(opts)
  local buf = api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].filetype = "servers"
  local width = math.min(120, vim.o.columns - 4)
  local height = math.min(32, vim.o.lines - 6)
  local help = { "q sair", "r atualizar" }
  if opts.every then
    help[#help + 1] = "a auto"
  end
  if opts.footer then
    vim.list_extend(help, opts.footer)
  else
    for _, k in ipairs(opts.keys or {}) do
      help[#help + 1] = k[1] .. " " .. k[3]
    end
  end
  -- o rodapé nunca passa da borda: tira itens do fim e indica com "…"
  while #help > 2 and vim.fn.strdisplaywidth(" " .. table.concat(help, " · ") .. " ") > width - 4 do
    help[#help] = nil
    help[#help] = help[#help] and (help[#help]:gsub(" …$", "") .. " …") or nil
  end
  local win = api.nvim_open_win(buf, true, {
    relative = "editor",
    width = width,
    height = height,
    row = math.floor((vim.o.lines - height) / 2) - 1,
    col = math.floor((vim.o.columns - width) / 2),
    border = "rounded",
    style = "minimal",
    title = " " .. opts.title .. " ",
    title_pos = "center",
    footer = " " .. table.concat(help, " · ") .. " ",
    footer_pos = "center",
  })
  vim.wo[win].cursorline = true
  vim.wo[win].wrap = false

  local v = { buf = buf, win = win, items = {} }
  local timer, placed
  local function set(lines, items, hl)
    if not api.nvim_buf_is_valid(buf) then
      return
    end
    vim.bo[buf].modifiable = true
    api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    vim.bo[buf].modifiable = false
    if opts.fit and api.nvim_win_is_valid(win) then
      local h = math.max(8, math.min(#lines, vim.o.lines - 6))
      api.nvim_win_set_config(win, {
        relative = "editor",
        row = math.floor((vim.o.lines - h) / 2) - 1,
        col = math.floor((vim.o.columns - width) / 2),
        height = h,
      })
    end
    api.nvim_buf_clear_namespace(buf, ns, 0, -1)
    for _, h in ipairs(hl or {}) do
      if h[1] < #lines then
        api.nvim_buf_set_extmark(buf, ns, h[1], 0, { line_hl_group = h[2] })
      end
    end
    v.items = items or {}
    -- na primeira carga, o cursor vai para o primeiro item (pula o cabeçalho)
    if not placed and next(v.items) and api.nvim_win_is_valid(win) then
      placed = true
      local first = math.huge
      for l in pairs(v.items) do
        first = math.min(first, l)
      end
      api.nvim_win_set_cursor(win, { first, 0 })
    end
  end
  function v.refresh()
    opts.render(set)
  end
  function v.item()
    return v.items[api.nvim_win_get_cursor(win)[1]]
  end
  function v.close()
    if api.nvim_win_is_valid(win) then
      api.nvim_win_close(win, true)
    end
  end

  local function map(lhs, fn)
    vim.keymap.set("n", lhs, fn, { buffer = buf, nowait = true })
  end
  map("q", v.close)
  map("<Esc>", v.close)
  map("r", v.refresh)
  for _, k in ipairs(opts.keys or {}) do
    map(k[1], function()
      k[2](v.item(), v)
    end)
  end
  if opts.every then
    map("a", function()
      if timer then
        timer:stop()
        timer:close()
        timer = nil
        notify("Atualização automática desligada")
      else
        timer = assert(uv.new_timer())
        timer:start(opts.every * 1000, opts.every * 1000, vim.schedule_wrap(v.refresh))
        notify(("Atualizando a cada %ds"):format(opts.every))
      end
    end)
  end
  api.nvim_create_autocmd("BufWipeout", {
    buffer = buf,
    once = true,
    callback = function()
      if timer then
        timer:stop()
        timer:close()
      end
    end,
  })
  set({ "  carregando..." })
  v.refresh()
  return v
end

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
  return lines, items, hl
end

local function ss_cmd()
  return "ss -tulpnH 2>/dev/null || ss -tulnH"
end

--- Portas escutando nesta máquina
function M.local_ports()
  M.view({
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
  M.view({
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
        for l in (r.dns ~= "" and r.dns or "(não encontrado)"):gmatch("[^\n]+") do
          lines[#lines + 1] = "    " .. l
        end
        vim.list_extend(lines, { "", "  IP PÚBLICO", "    " .. (r.public ~= "" and r.public or "(sem internet?)") })
        hl[#hl + 1] = { #lines - 2, "Title" }
        set(lines, {}, hl)
      end)
    end,
  })
end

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
      tostring(M.config.timeout / 1000),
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
    timer:start(M.config.timeout, 0, function()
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
  local checks = M.load().checks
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
  if #M.load().checks == 0 then
    return notify("Nenhuma checagem cadastrada (:Servers checks → a)", vim.log.levels.WARN)
  end
  monitor_timer = assert(uv.new_timer())
  M.check_all(nil, true)
  monitor_timer:start(
    M.config.interval * 1000,
    M.config.interval * 1000,
    vim.schedule_wrap(function()
      M.check_all()
    end)
  )
  notify(("Monitor ligado: %d checagem(ns) a cada %ds"):format(#M.load().checks, M.config.interval))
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

function M.checks_view()
  M.view({
    title = "Checagens e monitor",
    every = 10,
    render = function(set)
      M.check_all(function()
        local checks = M.load().checks
        local lines = {
          ("  Monitor: %s · intervalo %ds · %d checagem(ns)"):format(
            monitor_timer and "LIGADO" or "desligado",
            M.config.interval,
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
          vim.ui.input({ prompt = "Alvo (host:porta ou URL): " }, function(target)
            if not target or target == "" then
              return
            end
            vim.ui.input({ prompt = "Nome: ", default = target:gsub("^https?://", ""):match("^[^/:]+") }, function(name)
              if name and name ~= "" then
                local data = M.load()
                data.checks[#data.checks + 1] = { name = name, target = target }
                M.save(data)
                v.refresh()
              end
            end)
          end)
        end,
        "adicionar",
      },
      {
        "d",
        function(c, v)
          if c and vim.fn.confirm("Remover a checagem " .. c.name .. "?", "&Sim\n&Não", 2) == 1 then
            local data = M.load()
            data.checks = vim.tbl_filter(function(x)
              return x.name ~= c.name
            end, data.checks)
            M.save(data)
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

---------------------------------------------------------------
-- Túneis SSH (porta remota -> localhost)
---------------------------------------------------------------
M.active = {} ---@type table<string, {tunnel:table, proc:vim.SystemObj}>

local function tunnel_key(t)
  return ("%s:%d"):format(t.server, t["local"])
end

function M.tunnel_start(t, cb)
  local server = server_by_name(t.server)
  if not server then
    return notify("Servidor não encontrado: " .. tostring(t.server), vim.log.levels.ERROR)
  end
  if M.active[tunnel_key(t)] then
    return notify("Túnel já ativo: localhost:" .. t["local"])
  end
  M.check("127.0.0.1:" .. t["local"], function(busy)
    if busy then
      return notify(("A porta local %d já está em uso"):format(t["local"]), vim.log.levels.ERROR)
    end
    local cmd = ssh_base(server, { batch = true })
    table.insert(cmd, 2, "-N") -- sem shell remoto, só o encaminhamento
    local dest = table.remove(cmd)
    vim.list_extend(cmd, {
      "-o",
      "ExitOnForwardFailure=yes",
      "-o",
      "ServerAliveInterval=30",
      "-L",
      ("%d:%s:%d"):format(t["local"], t.remote_host or "127.0.0.1", t.remote),
      dest,
    })
    local key = tunnel_key(t)
    local proc = vim.system(
      cmd,
      { text = true },
      vim.schedule_wrap(function(res)
        if M.active[key] then
          M.active[key] = nil
          notify(
            ("Túnel %s encerrado (código %d) %s"):format(t.name or key, res.code, vim.trim(res.stderr or "")),
            vim.log.levels.WARN
          )
        end
      end)
    )
    M.active[key] = { tunnel = t, proc = proc }
    vim.defer_fn(function()
      if M.active[key] then
        notify(
          ("Túnel ativo: localhost:%d → %s %s:%d"):format(
            t["local"],
            t.server,
            t.remote_host or "127.0.0.1",
            t.remote
          )
        )
      end
      if cb then
        cb()
      end
    end, 2000)
  end)
end

function M.tunnel_stop(t)
  local key = tunnel_key(t)
  local a = M.active[key]
  if a then
    M.active[key] = nil
    a.proc:kill("sigterm")
    notify("Túnel fechado: localhost:" .. t["local"])
  end
end

vim.api.nvim_create_autocmd("VimLeavePre", {
  group = vim.api.nvim_create_augroup("custom_servers_tunnels", { clear = true }),
  callback = function()
    for _, a in pairs(M.active) do
      pcall(function()
        a.proc:kill("sigterm")
      end)
    end
  end,
})

--- Pergunta os dados de um túnel novo (porta remota já conhecida é opcional)
function M.tunnel_new(server, remote_port, cb)
  local function ask_ports(s)
    vim.ui.input(
      { prompt = "Porta remota (no servidor): ", default = remote_port and tostring(remote_port) or "" },
      function(rp)
        rp = tonumber(rp)
        if not rp then
          return
        end
        vim.ui.input(
          { prompt = "Porta local (nesta máquina): ", default = tostring(rp < 1024 and rp + 10000 or rp) },
          function(lp)
            lp = tonumber(lp)
            if not lp then
              return
            end
            local t = {
              name = ("%s %d"):format(s.name, rp),
              server = s.name,
              ["local"] = lp,
              remote_host = "127.0.0.1",
              remote = rp,
            }
            if vim.fn.confirm("Salvar este túnel na lista?", "&Sim\n&Não", 1) == 1 then
              local data = M.load()
              data.tunnels[#data.tunnels + 1] = t
              M.save(data)
            end
            M.tunnel_start(t, cb)
          end
        )
      end
    )
  end
  if server then
    return ask_ports(server)
  end
  M.pick_server(ask_ports)
end

function M.tunnels_view()
  M.view({
    title = "Túneis SSH",
    render = function(set)
      local lines = { "  Túnel = acessar uma porta do servidor como se fosse local (ssh -L)", "" }
      local items, hl = {}, { { 0, "Comment" } }
      local seen = {}
      local list = vim.deepcopy(M.load().tunnels)
      for _, a in pairs(M.active) do
        list[#list + 1] = a.tunnel
      end
      for _, t in ipairs(list) do
        local key = tunnel_key(t)
        if not seen[key] then
          seen[key] = true
          local on = M.active[key] ~= nil
          lines[#lines + 1] = ("  %s %-20s localhost:%-6d → %s %s:%d"):format(
            on and "●" or "○",
            t.name or key,
            t["local"],
            t.server,
            t.remote_host or "127.0.0.1",
            t.remote
          )
          items[#lines] = t
          hl[#hl + 1] = { #lines - 1, on and "DiagnosticOk" or "Comment" }
        end
      end
      if #list == 0 then
        lines[#lines + 1] = "  (nenhum) — tecla A cria um"
      end
      set(lines, items, hl)
    end,
    keys = {
      {
        "<CR>",
        function(t, v)
          if not t then
            return
          end
          if M.active[tunnel_key(t)] then
            M.tunnel_stop(t)
            v.refresh()
          else
            M.tunnel_start(t, v.refresh)
          end
        end,
        "liga/desliga",
      },
      {
        "A",
        function(_, v)
          M.tunnel_new(nil, nil, v.refresh)
        end,
        "novo",
      },
      {
        "o",
        function(t)
          if t then
            vim.ui.open(("http://localhost:%d"):format(t["local"]))
          end
        end,
        "abrir no navegador",
      },
      {
        "d",
        function(t, v)
          if t and vim.fn.confirm("Remover o túnel salvo " .. (t.name or "") .. "?", "&Sim\n&Não", 2) == 1 then
            M.tunnel_stop(t)
            local data = M.load()
            data.tunnels = vim.tbl_filter(function(x)
              return tunnel_key(x) ~= tunnel_key(t)
            end, data.tunnels)
            M.save(data)
            v.refresh()
          end
        end,
        "remover",
      },
    },
  })
end

---------------------------------------------------------------
-- Serviços (systemd), Docker e firewall (ufw) — locais ou remotos
---------------------------------------------------------------
local function where(server)
  return server and (" · " .. server.name) or " · local"
end

local function output_view(title, server, sh)
  M.view({
    title = title .. where(server),
    render = function(set)
      M.run(server, sh, function(ok, out, err)
        local lines = vim.split(vim.trim(out ~= "" and out or err), "\n")
        set(vim.tbl_map(function(l)
          return "  " .. l
        end, ok and lines or vim.list_extend({ "erro:" }, lines)))
      end)
    end,
  })
end

local function sudo(server)
  -- remoto como root dispensa sudo
  return (server and server.user == "root") and "" or "sudo "
end

function M.services(server)
  if not server and not O.is_linux then
    return M.local_services_other()
  end
  M.run(
    server,
    "systemctl list-units --type=service --state=running --no-legend --plain --no-pager",
    function(ok, out, err)
      if not ok then
        return notify(err, vim.log.levels.ERROR)
      end
      local list = {}
      for line in out:gmatch("[^\n]+") do
        local unit, desc = line:match("^(%S+)%.service%s+%S+%s+%S+%s+%S+%s+(.*)$")
        if unit then
          list[#list + 1] = { unit = unit, desc = desc }
        end
      end
      vim.ui.select(list, {
        prompt = "Serviços rodando" .. where(server),
        format_item = function(s)
          return ("%-32s %s"):format(s.unit, s.desc)
        end,
      }, function(s)
        if not s then
          return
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
              M.term(server, sudo(server) .. "journalctl -u " .. s.unit .. " -f -n 200", "logs " .. s.unit)
            end,
          },
          {
            "Reiniciar",
            function()
              M.term(
                server,
                sudo(server) .. "systemctl restart " .. s.unit .. " && systemctl status --no-pager -n 5 " .. s.unit,
                "restart " .. s.unit
              )
            end,
          },
          {
            "Parar",
            function()
              M.term(server, sudo(server) .. "systemctl stop " .. s.unit, "stop " .. s.unit)
            end,
          },
        }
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
    end
  )
end

function M.docker(server)
  local format = "{{.Names}}\t{{.Image}}\t{{.Status}}\t{{.Ports}}"
  local function list_containers(cb)
    if server then
      return M.run(server, "docker ps -a --format '" .. format .. "'", cb)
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
            M.term(server, "docker logs -f --tail 200 " .. c.name, "logs " .. c.name)
          end,
        },
        {
          "Shell dentro do container",
          function()
            M.term(
              server,
              "docker exec -it " .. c.name .. ' sh -c "command -v bash >/dev/null && exec bash || exec sh"',
              "shell " .. c.name
            )
          end,
        },
        {
          "Reiniciar",
          function()
            M.term(
              server,
              "docker restart " .. c.name .. " && docker ps --filter name=" .. c.name,
              "restart " .. c.name
            )
          end,
        },
        {
          "Parar",
          function()
            M.term(server, "docker stop " .. c.name, "stop " .. c.name)
          end,
        },
        {
          "Iniciar",
          function()
            M.term(server, "docker start " .. c.name, "start " .. c.name)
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

function M.firewall(server)
  if not server and not O.is_linux then
    return M.local_firewall_other()
  end
  local s = sudo(server)
  local actions = {
    {
      "Ver regras",
      function()
        M.term(server, s .. "ufw status verbose", "ufw status")
      end,
    },
    {
      "Liberar porta",
      function()
        vim.ui.input({ prompt = "Porta a liberar (ex: 8080/tcp, 443, 5432/tcp): " }, function(p)
          if p and p:match("^%d+[/%a]*$") then
            M.term(server, s .. "ufw allow " .. p .. " && " .. s .. "ufw status", "ufw allow " .. p)
          end
        end)
      end,
    },
    {
      "Liberar porta só para um IP",
      function()
        vim.ui.input({ prompt = "IP de origem: " }, function(ip)
          vim.ui.input({ prompt = "Porta: " }, function(p)
            -- o IP vai para um comando de shell: só IPv4/IPv6 (com /máscara opcional)
            if ip and ip:match("^[%x:.]+/?%d*$") and ip:find("[.:]") and p and p:match("^%d+$") then
              M.term(
                server,
                ("%sufw allow from %s to any port %s && %sufw status"):format(s, ip, p, s),
                "ufw allow " .. p
              )
            end
          end)
        end)
      end,
    },
    {
      "Remover regra",
      function()
        M.term(
          server,
          s .. "ufw status numbered && printf 'Número da regra: ' && read n && " .. s .. "ufw delete $n",
          "ufw delete"
        )
      end,
    },
    {
      "Ativar firewall",
      function()
        -- libera a porta SSH de verdade (não só a regra OpenSSH = 22): senão
        -- um servidor com SSH em outra porta tranca você para fora
        local port = server and tostring(server.port or 22) or "22"
        M.term(server, ("%sufw allow %s/tcp && %sufw enable && %sufw status"):format(s, port, s, s), "ufw enable")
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
                M.term(
                  nil,
                  ps(("Get-Service '%s' | Format-List *; Read-Host 'Enter para fechar'"):format(n)),
                  "status " .. x.name
                )
              end,
            },
            {
              "Eventos da última hora",
              function()
                M.term(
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
              function()
                M.term(
                  nil,
                  O.script_cmd(
                    ("Restart-Service '%s'; Get-Service '%s'; Read-Host 'Enter para fechar'"):format(n, n),
                    true
                  ),
                  "restart " .. x.name
                )
              end,
            },
            {
              "Parar (administrador)",
              function()
                M.term(
                  nil,
                  O.script_cmd(
                    ("Stop-Service '%s'; Get-Service '%s'; Read-Host 'Enter para fechar'"):format(n, n),
                    true
                  ),
                  "stop " .. x.name
                )
              end,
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
              M.term(
                nil,
                "launchctl print gui/$(id -u)/" .. q .. " 2>/dev/null || launchctl print system/" .. q,
                "status " .. x.label
              )
            end,
          },
          {
            "Logs ao vivo",
            function()
              M.term(
                nil,
                "log stream --style compact --predicate "
                  .. O.quote('subsystem == "' .. x.label .. '" OR processIdentifier == ' .. x.pid),
                "logs " .. x.label
              )
            end,
          },
          {
            "Reiniciar",
            function()
              M.term(
                nil,
                "launchctl kickstart -k gui/$(id -u)/" .. q .. " || sudo launchctl kickstart -k system/" .. q,
                "restart " .. x.label
              )
            end,
          },
          {
            "Parar",
            function()
              M.term(nil, "launchctl stop " .. q .. " || sudo launchctl stop " .. q, "stop " .. x.label)
            end,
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
          M.term(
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
          vim.ui.input({ prompt = "Porta TCP: " }, function(p)
            if tonumber(p) then
              local script = O.firewall_allow_lan(tonumber(p))
              M.term(nil, O.script_cmd(script, true), "liberar " .. p)
            end
          end)
        end,
      },
      {
        "Remover regras criadas pelo Neovim (administrador)",
        function()
          M.term(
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
          M.term(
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
        M.term(nil, fw .. " --getglobalstate; " .. fw .. " --getstealthmode; " .. fw .. " --listapps", "firewall")
      end,
    },
    {
      "Ativar o firewall",
      function()
        M.term(nil, "sudo " .. fw .. " --setglobalstate on && " .. fw .. " --getglobalstate", "firewall")
      end,
    },
    {
      "Permitir um programa (caminho)",
      function()
        vim.ui.input({ prompt = "Caminho do programa (ex: /opt/homebrew/bin/node): ", completion = "file" }, function(p)
          if p and p ~= "" then
            M.term(
              nil,
              ("sudo %s --add %s && sudo %s --unblockapp %s"):format(fw, O.quote(p), fw, O.quote(p)),
              "firewall"
            )
          end
        end)
      end,
    },
  }, "Firewall do macOS (por aplicativo)")
end

---------------------------------------------------------------
-- Servidores remotos
---------------------------------------------------------------
function M.remote_ports(server)
  M.view({
    title = "Portas · " .. server.name,
    every = 10,
    render = function(set)
      M.run(server, ss_cmd(), function(ok, out, err)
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
            M.tunnel_new(server, e.port)
          end
        end,
        "túnel p/ esta porta",
      },
      {
        "c",
        function(e)
          if e then
            local target = server.host .. ":" .. e.port
            M.check(target, function(ok, detail)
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

local status_script = table.concat({
  'echo "== $(hostname) · $(uptime -p 2>/dev/null)"',
  "echo; echo '== CARGA'; cat /proc/loadavg; nproc | sed 's/^/núcleos: /'",
  "echo; echo '== MEMÓRIA'; free -h",
  "echo; echo '== DISCO'; df -h -x tmpfs -x devtmpfs -x squashfs 2>/dev/null || df -h",
  "echo; echo '== REDE'; ip -br addr 2>/dev/null",
  "echo; echo '== MAIS CPU'; ps -eo pid,user,%cpu,%mem,comm --sort=-%cpu | head -6",
}, "; ")

function M.add_server(cb)
  vim.ui.input({ prompt = "Nome (ex: vps-producao): " }, function(name)
    name = vim.trim(name or "")
    if name == "" then
      return
    end
    if server_by_name(name) then
      return notify("Já existe um servidor chamado " .. name, vim.log.levels.ERROR)
    end
    vim.ui.input({ prompt = "Host/IP (só o endereço, sem porta): " }, function(text)
      local host, typed_port, typed_user = M.parse_host(text)
      if host == "" then
        return
      end
      local notes = {}
      -- a porta digitada junto do IP costuma ser a da app (5500, 3000...), não a do SSH
      local ssh_like = { [22] = true, [2222] = true, [22222] = true }
      local default_port = "22"
      if typed_port then
        if ssh_like[typed_port] then
          default_port = tostring(typed_port)
          notes[#notes + 1] = ("Separei a porta %d do endereço (usada como porta SSH)."):format(typed_port)
        else
          notes[#notes + 1] = ("Separei :%d do endereço — parece a porta de uma app, não do SSH (que costuma ser 22)."):format(
            typed_port
          )
        end
      end
      if M.is_private(host) then
        notes[#notes + 1] = host .. " é um IP de rede local: só responde quando você estiver nessa mesma rede."
      end
      local function go()
        if #notes > 0 then
          notify(table.concat(notes, "\n"), vim.log.levels.WARN)
        end
        vim.ui.input({ prompt = "Usuário: ", default = typed_user or "root" }, function(user)
          if user == nil then
            return
          end
          vim.ui.input({ prompt = "Porta SSH: ", default = default_port }, function(port)
            if port == nil then
              return
            end
            vim.ui.input(
              { prompt = "Chave (vazio = padrão do ssh): ", default = "", completion = "file" },
              function(key)
                local data = M.load()
                data.servers[#data.servers + 1] = {
                  name = name,
                  host = host,
                  user = user ~= "" and user or nil,
                  port = tonumber(port) or 22,
                  key = key ~= "" and key or nil,
                }
                M.save(data)
                notify("Servidor salvo: " .. name .. " (" .. M.config.file .. ")")
                if cb then
                  cb(server_by_name(name))
                end
              end
            )
          end)
        end)
      end
      if M.is_this_pc(host) then
        local msg = host
          .. " é este próprio PC.\nApps rodando aqui já aparecem no painel em ESTE PC NA REDE LOCAL, sem cadastro.\nCadastrar mesmo assim?"
        if vim.fn.confirm(msg, "&Não\n&Sim", 1) ~= 2 then
          return
        end
      end
      go()
    end)
  end)
end

--- Remove um servidor da lista (e as apps, túneis e o stack ligados a ele).
--- As checagens ficam: são alvos soltos (host:porta ou URL), sem servidor.
--- Nada é apagado no servidor. Hosts do ~/.ssh/config são só ocultados.
function M.remove_server(server, done)
  local data = M.load()
  if server.from_ssh_config then
    local msg = ("Ocultar %s do painel?\nO ~/.ssh/config não é alterado (volte a mostrar em :Servers ocultos)."):format(
      server.name
    )
    if vim.fn.confirm(msg, "&Sim\n&Não", 2) == 1 then
      table.insert(data.hidden, server.name)
      M.save(data)
      notify(server.name .. " ocultado do painel")
      if done then
        done()
      end
    end
    return
  end
  local function mine(x)
    return x.server == server.name
  end
  local apps = vim.tbl_filter(mine, data.deploys)
  local tunnels = vim.tbl_filter(mine, data.tunnels)
  local lines = { ("Remover %s da lista?"):format(server.name) }
  if #apps + #tunnels > 0 then
    lines[#lines + 1] = ("Junto: %d app(s)%s e %d túnel(is) salvos."):format(
      #apps,
      #apps > 0
          and (" (" .. table.concat(
            vim.tbl_map(function(d)
              return d.name
            end, apps),
            ", "
          ) .. ")")
        or "",
      #tunnels
    )
  end
  lines[#lines + 1] = "Nada é apagado no servidor. Para desligar uma app lá, use d nela antes."
  if vim.fn.confirm(table.concat(lines, "\n"), "&Sim\n&Não", 2) ~= 1 then
    return
  end
  for _, t in ipairs(tunnels) do
    if M.active[("%s:%d"):format(t.server, t["local"])] then
      M.tunnel_stop(t)
    end
  end
  data.servers = vim.tbl_filter(function(s)
    return s.name ~= server.name
  end, data.servers)
  data.deploys = vim.tbl_filter(function(x)
    return x.server ~= server.name
  end, data.deploys)
  data.tunnels = vim.tbl_filter(function(x)
    return x.server ~= server.name
  end, data.tunnels)
  data.stacks = vim.tbl_filter(function(x)
    return x.server ~= server.name
  end, data.stacks)
  M.save(data)
  notify(("%s removido (%d app(s), %d túnel(is))"):format(server.name, #apps, #tunnels))
  if done then
    done()
  end
end

--- Volta a mostrar hosts do ~/.ssh/config que foram ocultados
function M.hidden_menu()
  local data = M.load()
  if #data.hidden == 0 then
    return notify("Nenhum host do ~/.ssh/config está oculto")
  end
  vim.ui.select(data.hidden, { prompt = "Mostrar de novo no painel" }, function(name)
    if name then
      data.hidden = vim.tbl_filter(function(n)
        return n ~= name
      end, data.hidden)
      M.save(data)
      notify(name .. " volta a aparecer no painel")
    end
  end)
end

function M.pick_server(cb)
  local items = M.servers()
  table.insert(items, 1, { name = "+ Adicionar servidor", add = true })
  vim.ui.select(items, {
    prompt = "Servidores",
    format_item = function(s)
      if s.add then
        return s.name
      end
      return ("%-20s %s%s%s"):format(
        s.name,
        s.user and (s.user .. "@") or "",
        s.host or "",
        s.from_ssh_config and "  (~/.ssh/config)" or ""
      )
    end,
  }, function(s)
    if not s then
      return
    end
    if s.add then
      return M.add_server(cb)
    end
    cb(s)
  end)
end

--- Roda um comando no servidor e mostra a saída numa janela
--- (r repete, e edita o comando, y copia a saída). Histórico por servidor.
M.cmd_history = {} ---@type table<string, string[]>
function M.run_command(server)
  local hist = M.cmd_history[server.name] or {}
  M.cmd_history[server.name] = hist
  local function ask(default)
    vim.ui.input(
      { prompt = ("Comando em %s: "):format(server.name), default = default or hist[#hist] or "" },
      function(cmd)
        if not cmd or vim.trim(cmd) == "" then
          return
        end
        cmd = vim.trim(cmd)
        hist = vim.tbl_filter(function(c)
          return c ~= cmd
        end, hist)
        hist[#hist + 1] = cmd
        M.cmd_history[server.name] = hist
        local output = ""
        M.view({
          title = ("$ %s%s"):format(cmd:sub(1, 60), where(server)),
          fit = true,
          render = function(set)
            local t0 = uv.hrtime()
            set({ "  rodando…" })
            M.run(server, cmd, function(ok, out, err)
              output = vim.trim(out .. (err ~= "" and ("\n" .. err) or ""))
              local ms = (uv.hrtime() - t0) / 1e6
              local lines = { ("  %s  %s · %d ms"):format(ok and "✔ ok" or "✖ erro", server.name, ms), "" }
              for _, l in ipairs(vim.split(output ~= "" and output or "(sem saída)", "\n")) do
                lines[#lines + 1] = "  " .. l
              end
              set(lines, {}, { { 0, ok and "DiagnosticOk" or "DiagnosticError" } })
            end)
          end,
          keys = {
            {
              "e",
              function(_, v)
                v.close()
                ask(cmd)
              end,
              "editar",
            },
            {
              "y",
              function()
                vim.fn.setreg("+", output)
                notify("Saída copiada")
              end,
              "copiar",
            },
            {
              "h",
              function(_, v)
                v.close()
                vim.ui.select(
                  vim.fn.reverse(vim.deepcopy(hist)),
                  { prompt = "Histórico · " .. server.name },
                  function(c)
                    if c then
                      ask(c)
                    end
                  end
                )
              end,
              "histórico",
            },
          },
        })
      end
    )
  end
  ask()
end

function M.server_menu(server)
  local actions = {
    {
      "Abrir SSH (terminal)",
      function()
        M.term(server, nil, "ssh")
      end,
    },
    {
      "Executar comando (resultado numa janela)",
      function()
        M.run_command(server)
      end,
    },
    {
      "Status (carga, memória, disco, rede)",
      function()
        output_view("Status", server, status_script)
      end,
    },
    {
      "Portas escutando",
      function()
        M.remote_ports(server)
      end,
    },
    {
      "Serviços (systemd)",
      function()
        M.services(server)
      end,
    },
    {
      "Docker",
      function()
        M.docker(server)
      end,
    },
    {
      "Firewall (ufw)",
      function()
        M.firewall(server)
      end,
    },
    {
      "Preparar servidor (segurança + Docker)",
      function()
        require("custom.deploy").prepare(server)
      end,
    },
    {
      "Stack de containers (Postgres, Redis, proxy/HTTPS)",
      function()
        require("custom.deploy").stack_menu(server)
      end,
    },
    {
      "Oracle Cloud: abrir portas (Security List)",
      function()
        require("custom.deploy").oci_ports(server)
      end,
    },
    {
      "Novo túnel (porta remota → local)",
      function()
        M.tunnel_new(server)
      end,
    },
    {
      "Testar uma porta daqui",
      function()
        vim.ui.input({ prompt = "Porta: " }, function(p)
          if p and p:match("^%d+$") then
            M.check(server.host .. ":" .. p, function(ok, detail)
              notify(("%s:%s → %s"):format(server.host, p, detail), ok and vim.log.levels.INFO or vim.log.levels.WARN)
            end)
          end
        end)
      end,
    },
    {
      "Chaves SSH autorizadas (quem entra neste servidor)",
      function()
        require("custom.chaves").open(server)
      end,
    },
    {
      "Copiar minha chave SSH (ssh-copy-id)",
      function()
        if O.has("ssh-copy-id") then
          local cmd = ssh_base(server)
          cmd[1] = "ssh-copy-id"
          return M.term(nil, cmd, "ssh-copy-id")
        end
        -- sem ssh-copy-id (Windows): manda a chave pública pelo próprio ssh
        local pub = vim.fn.glob("~/.ssh/id_ed25519.pub")
        pub = pub ~= "" and pub or vim.fn.glob("~/.ssh/id_rsa.pub")
        if pub == "" then
          return notify("Nenhuma chave em ~/.ssh (crie com: ssh-keygen -t ed25519)", vim.log.levels.WARN)
        end
        local remote =
          "mkdir -p ~/.ssh && chmod 700 ~/.ssh && cat >> ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys && echo chave-copiada"
        local argv = vim.tbl_map(O.quote, vim.list_extend(ssh_base(server), { remote }))
        local reader = O.is_win and ("type " .. O.quote(pub)) or ("cat " .. O.quote(pub))
        M.term(nil, reader .. " | " .. table.concat(argv, " "), "copiar chave")
      end,
    },
  }
  if not server.from_ssh_config then
    actions[#actions + 1] = {
      "Corrigir IP/porta/usuário",
      function()
        M.edit_server(server)
      end,
    }
  end
  actions[#actions + 1] = {
    server.from_ssh_config and "Ocultar do painel (não altera o ~/.ssh/config)"
      or "Remover da lista (com as apps e túneis dele)",
    function()
      M.remove_server(server)
    end,
  }
  -- estas funcionam com o servidor fora do ar (não usam o SSH dele)
  local offline_ok = {
    ["Testar uma porta daqui"] = true,
    ["Oracle Cloud: abrir portas (Security List)"] = true,
    ["Corrigir IP/porta/usuário"] = true,
    [actions[#actions][1]] = true, -- remover/ocultar
  }
  vim.ui.select(actions, {
    prompt = server.name .. " (" .. (server.user and (server.user .. "@") or "") .. (server.host or "") .. ")",
    format_item = function(a)
      return a[1]
    end,
  }, function(a)
    if not a then
      return
    elseif offline_ok[a[1]] then
      return a[2]()
    end
    -- testa antes: fora do alcance, explica em vez de abrir uma tela vazia
    M.ensure_reachable(server, function(s)
      if s ~= server then
        return M.server_menu(s) -- endereço corrigido: menu de novo com os dados novos
      end
      a[2]()
    end)
  end)
end

function M.remote()
  M.pick_server(M.server_menu)
end

---------------------------------------------------------------
-- Exportar / importar (levar os servidores para outra máquina)
---------------------------------------------------------------
--- troca IPs públicos por "IP" (mantém 127.0.0.1 e 0.0.0.0), inclusive no formato do sslip.io
local function strip_ips(v)
  if type(v) == "string" then
    v = v:gsub("(%d+)%.(%d+)%.(%d+)%.(%d+)", function(...)
      local ip = table.concat({ ... }, ".")
      return (ip == "127.0.0.1" or ip == "0.0.0.0") and ip or "IP"
    end)
    return (v:gsub("%d+%-%d+%-%d+%-%d+%.sslip%.io", "IP.sslip.io"))
  elseif type(v) == "table" then
    local out = {}
    for k, x in pairs(v) do
      out[k] = strip_ips(x)
    end
    return out
  end
  return v
end

--- Exporta servers.json para um arquivo (com ou sem os IPs)
function M.export()
  vim.ui.select({
    { false, "Sem IPs (modelo para compartilhar: nomes, usuários, deploys e checagens)" },
    { true, "Completo (com IPs — só para outra máquina SUA; não publique)" },
  }, {
    prompt = "Exportar servidores",
    format_item = function(x)
      return x[2]
    end,
  }, function(choice)
    if not choice then
      return
    end
    vim.ui.input(
      { prompt = "Salvar em: ", default = vim.fn.expand("~/servidores-exportados.json"), completion = "file" },
      function(path)
        if not path or path == "" then
          return
        end
        local data = M.load()
        if not choice[1] then
          data = strip_ips(data)
        end
        data.exportado = { em = os.date("%Y-%m-%d %H:%M"), com_ips = choice[1] }
        local f = io.open(vim.fn.expand(path), "w")
        if not f then
          return notify("Não consegui gravar em " .. path, vim.log.levels.ERROR)
        end
        f:write(vim.json.encode(data))
        f:close()
        notify(
          ("Exportado para %s (%d servidor(es), %d deploy(s))%s"):format(
            path,
            #data.servers,
            #data.deploys,
            choice[1] and " — contém IPs" or " — sem IPs"
          )
        )
      end
    )
  end)
end

--- Importa um arquivo exportado, somando ao que já existe (não sobrescreve nada)
function M.import()
  vim.ui.input(
    { prompt = "Arquivo exportado: ", default = vim.fn.expand("~/servidores-exportados.json"), completion = "file" },
    function(path)
      if not path or path == "" then
        return
      end
      local f = io.open(vim.fn.expand(path), "r")
      if not f then
        return notify("Arquivo não encontrado: " .. path, vim.log.levels.ERROR)
      end
      local ok, incoming = pcall(vim.json.decode, f:read("*a"))
      f:close()
      if not ok or type(incoming) ~= "table" then
        return notify("Arquivo inválido (não é um JSON exportado)", vim.log.levels.ERROR)
      end
      local data = M.load()
      -- chave de identidade de cada tipo de item: igual = já existe, é pulado
      local ids = {
        servers = function(x)
          return x.name
        end,
        checks = function(x)
          return x.target
        end,
        tunnels = function(x)
          return (x.server or "") .. ":" .. tostring(x["local"])
        end,
        deploys = function(x)
          return (x.name or "") .. "@" .. (x.server or "")
        end,
        stacks = function(x)
          return x.server
        end,
      }
      local added, skipped, fill = {}, 0, {}
      for kind, id in pairs(ids) do
        local have = {}
        for _, x in ipairs(data[kind]) do
          have[id(x)] = true
        end
        added[kind] = 0
        for _, x in ipairs(incoming[kind] or {}) do
          if have[id(x)] then
            skipped = skipped + 1
          else
            table.insert(data[kind], x)
            added[kind] = added[kind] + 1
            if kind == "servers" and (x.host == nil or x.host == "" or x.host == "IP") then
              fill[#fill + 1] = x.name
            end
          end
        end
      end
      M.save(data)
      local msg = ("Importado: %d servidor(es), %d deploy(s), %d checagem(ns), %d túnel(is); %d já existiam (mantidos)"):format(
        added.servers,
        added.deploys,
        added.checks,
        added.tunnels,
        skipped
      )
      if #fill > 0 then
        msg = msg .. "\nPreencha o IP de: " .. table.concat(fill, ", ") .. " (:Servers editar)"
      end
      notify(msg, #fill > 0 and vim.log.levels.WARN or vim.log.levels.INFO)
    end
  )
end

---------------------------------------------------------------
-- Menu principal
---------------------------------------------------------------
M.sections = {
  {
    "painel",
    "Painel: servidores, apps, containers e rede (visão geral)",
    function()
      require("custom.painel").open()
    end,
  },
  { "portas", "Portas locais (o que está escutando)", M.local_ports },
  { "rede", "Rede local (IPs, gateway, DNS, IP público)", M.network },
  { "remoto", "Servidores (SSH)", M.remote },
  { "checks", "Checagens e monitor", M.checks_view },
  { "tuneis", "Túneis SSH", M.tunnels_view },
  {
    "servicos",
    "Serviços locais (systemd)",
    function()
      M.services(nil)
    end,
  },
  {
    "docker",
    "Docker local",
    function()
      M.docker(nil)
    end,
  },
  {
    "firewall",
    "Firewall local (ufw)",
    function()
      M.firewall(nil)
    end,
  },
  {
    "preparar",
    "Preparar servidor novo (segurança + Docker)",
    function()
      require("custom.deploy").prepare()
    end,
  },
  {
    "deploy",
    "Publicar / deploy do projeto atual",
    function()
      require("custom.deploy").project()
    end,
  },
  {
    "stack",
    "Stack de containers de um servidor",
    function()
      require("custom.deploy").stack_menu()
    end,
  },
  {
    "vps",
    "Criar VPS na Oracle Cloud (Free Tier)",
    function()
      require("custom.deploy").oci_create()
    end,
  },
  { "monitor", "Ligar/desligar monitor", M.monitor_toggle },
  {
    "editar",
    "Editar servers.json",
    function()
      vim.cmd.edit(vim.fn.fnameescape(M.config.file))
    end,
  },
  {
    "seguranca",
    "Segurança: o que este PC está expondo (riscos)",
    function()
      require("custom.seguranca").open()
    end,
  },
  {
    "compartilhar",
    "Compartilhar pasta ou app (rede local / internet, com prazo)",
    function()
      require("custom.compartilhar").open()
    end,
  },
  {
    "ssh-local",
    "Este PC: permitir acesso SSH (só chave, rede local, com prazo)",
    function()
      require("custom.seguranca").local_ssh()
    end,
  },
  {
    "chaves",
    "Este PC: chaves SSH autorizadas (quem pode entrar)",
    function()
      require("custom.chaves").open()
    end,
  },
  { "exportar", "Exportar servidores (levar para outra máquina)", M.export },
  { "importar", "Importar servidores de um arquivo exportado", M.import },
  { "ocultos", "Mostrar de novo hosts do ~/.ssh/config ocultados", M.hidden_menu },
}

function M.open(section)
  for _, s in ipairs(M.sections) do
    if s[1] == section then
      return s[3]()
    end
  end
  vim.ui.select(M.sections, {
    prompt = "Servidores e rede",
    format_item = function(s)
      local extra = s[1] == "monitor" and (monitor_timer and "  [ligado]" or "  [desligado]") or ""
      return s[2] .. extra
    end,
  }, function(s)
    if s then
      s[3]()
    end
  end)
end

return M
