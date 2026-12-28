------------------------------------------------------------------
-- OS: tudo o que muda entre Linux, macOS e Windows fica aqui.
-- Os outros módulos (servidores/, executar_projeto, cmake,
-- executar_e_compactar, devcheck) só chamam estas funções.
--
--   portas abertas   Linux: ss        macOS: lsof      Windows: netstat + tasklist
--   IP da rede       vim.uv.interface_addresses() (igual nos três)
--   aleatório        vim.uv.random() (igual nos três)
--   shell local      sh/bash                          Windows: cmd / PowerShell
--   SSH deste PC     systemd          Remote Login     OpenSSH Server (PowerShell admin)
--   firewall local   ufw              (firewall de apps, pergunta sozinho)   Windows Defender Firewall
------------------------------------------------------------------
local M = {}
local uv = vim.uv

M.is_win = vim.fn.has("win32") == 1
M.is_mac = not M.is_win and vim.fn.has("mac") == 1
M.is_linux = not M.is_win and not M.is_mac
M.name = M.is_win and "Windows" or (M.is_mac and "macOS" or "Linux")
M.list_sep = M.is_win and ";" or ":"

--- nome do executável (".exe" no Windows)
function M.exe(name)
  return (M.is_win and not name:match("%.exe$")) and (name .. ".exe") or name
end

function M.has(bin)
  return vim.fn.executable(bin) == 1
end

--- Pastas onde os instaladores (DevCheck, rustup, juliaup, winget, Git) põem
--- programas e que muitas vezes não estão no PATH de quem abriu o Neovim
--- (~/.local/bin só entra no próximo login; /usr/sbin, onde ficam ufw e ss no
--- Debian, não está no PATH de usuário comum; o Git traz xxd/file em usr\bin).
--- A mesma lista do DevCheck (M.extra_dirs, que roda sem os módulos da config).
function M.extra_bin_dirs()
  local home = vim.fs.normalize(uv.os_homedir() or "~")
  if M.is_win then
    local la = vim.fs.normalize(vim.env.LOCALAPPDATA or (home .. "/AppData/Local"))
    local pf = vim.fs.normalize(vim.env.ProgramFiles or "C:/Program Files")
    return {
      la .. "/nvim-tools/bin",
      la .. "/Microsoft/WinGet/Links",
      home .. "/.cargo/bin",
      pf .. "/Git/usr/bin",
      la .. "/Programs/Git/usr/bin",
    }
  end
  return {
    home .. "/.local/bin",
    home .. "/.cargo/bin",
    home .. "/.juliaup/bin",
    home .. "/go/bin",
    "/usr/local/bin",
    "/usr/local/sbin",
    "/usr/sbin",
    "/sbin",
    "/opt/homebrew/bin",
    "/home/linuxbrew/.linuxbrew/bin",
    "/snap/bin",
  }
end

--- Acrescenta ao FIM do PATH do Neovim (e de tudo que ele abre) as pastas acima
--- que existem e faltam: o que já está no PATH continua tendo prioridade.
--- Devolve as pastas acrescentadas.
function M.extend_path()
  local have, added = {}, {}
  for d in (vim.env.PATH or ""):gmatch("[^" .. M.list_sep .. "]+") do
    have[vim.fs.normalize(d)] = true
  end
  for _, d in ipairs(M.extra_bin_dirs()) do
    if not have[d] and uv.fs_stat(d) then
      added[#added + 1] = d
      have[d] = true
    end
  end
  if #added > 0 then
    vim.env.PATH = (vim.env.PATH or "") .. M.list_sep .. table.concat(added, M.list_sep)
  end
  return added
end

--- Python 3 do sistema (python3 · python · py)
function M.python()
  for _, p in ipairs({ "python3", "python", "py" }) do
    if M.has(p) then
      return p
    end
  end
  return "python3"
end

--- comando (lista) que roda uma linha de shell local
function M.shell(cmd)
  if M.is_win then
    return { "cmd.exe", "/d", "/s", "/c", cmd }
  end
  return { "sh", "-c", cmd }
end

--- roda `cmd` e deixa um shell interativo aberto no mesmo terminal
function M.shell_and_stay(cmd)
  if M.is_win then
    return { "cmd.exe", "/d", "/s", "/k", cmd }
  end
  return { "sh", "-c", cmd .. '; echo; exec "${SHELL:-sh}"' }
end

-- pacotes que a distribuição oferece (lidos uma vez por sessão) e a leitura em curso
local apt_names, apt_job

local function apt_parse(res)
  if not apt_names then
    apt_names = {}
    for name in (res.stdout or ""):gmatch("[^\n]+") do
      apt_names[name] = true
    end
  end
  apt_job = nil
end

--- Lê a lista do apt em segundo plano (~0,2 s) e chama cb() quando chegar.
--- Não faz nada se já foi lida ou se não há apt.
function M.apt_preload(cb)
  if apt_names or apt_job or not M.has("apt-cache") then
    return
  end
  apt_job = vim.system(
    { "apt-cache", "pkgnames" },
    { text = true },
    vim.schedule_wrap(function(res)
      apt_parse(res)
      cb()
    end)
  )
end

--- Espera a leitura começada por apt_preload, se houver (antes de instalar).
function M.apt_wait()
  if apt_job then
    apt_parse(apt_job:wait())
  end
end

--- O apt desta distribuição tem o pacote? (Debian/Ubuntu e derivados).
--- Enquanto a lista está sendo lida, responde que sim.
function M.apt_has(package)
  if not apt_names then
    if apt_job then
      return true
    end
    apt_parse(M.has("apt-cache") and vim.system({ "apt-cache", "pkgnames" }, { text = true }):wait() or {})
  end
  return apt_names[package] == true
end

--- aspas para o shell local (sh: '...' · cmd: "...")
function M.quote(arg)
  arg = tostring(arg)
  if M.is_win then
    return '"' .. arg:gsub('"', '""') .. '"'
  end
  return "'" .. arg:gsub("'", [['\'']]) .. "'"
end

--- junta partes de um comando longo com continuação de linha do shell local
function M.join_lines(parts)
  return table.concat(parts, M.is_win and " ^\n" or " \\\n")
end

--- desfaz as continuações (cmd /c só lê uma linha)
function M.one_line(text)
  return (text:gsub(" %^\r?\n%s*", " "):gsub(" \\\r?\n%s*", " "))
end

--- executa uma linha de shell local em segundo plano → cb(ok, stdout, stderr)
function M.run(cmd, cb)
  vim.system(
    M.shell(M.one_line(cmd)),
    { text = true },
    vim.schedule_wrap(function(res)
      cb(res.code == 0, res.stdout or "", res.stderr or "")
    end)
  )
end

---------------------------------------------------------------
-- Scripts locais (terminal): sh/bash no Unix, PowerShell no Windows
---------------------------------------------------------------
--- Lista de comando para rodar `script` local num terminal.
--- Unix: bash (ou sh). Windows: PowerShell; com admin=true abre uma janela
--- elevada (UAC) e espera ela terminar.
function M.script_cmd(script, admin)
  if not M.is_win then
    local sh = M.has("bash") and "bash" or "sh"
    return { sh, "-c", script }
  end
  local file = vim.fn.tempname() .. ".ps1"
  -- BOM UTF-8: o PowerShell 5 lê acentos corretamente
  local f = assert(io.open(file, "wb"))
  f:write("\239\187\191" .. script:gsub("\r?\n", "\r\n"))
  f:close()
  if admin then
    local inner = ("Start-Process powershell.exe -Verb RunAs -Wait -ArgumentList '-NoProfile','-ExecutionPolicy','Bypass','-File','%s'"):format(
      file
    )
    return { "powershell.exe", "-NoProfile", "-ExecutionPolicy", "Bypass", "-Command", inner }
  end
  return { "powershell.exe", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", file }
end

---------------------------------------------------------------
-- Aleatório e rede
---------------------------------------------------------------
--- n bytes aleatórios em hexadecimal (2n caracteres)
function M.random_hex(n)
  local ok, bytes = pcall(uv.random, n)
  if not ok or type(bytes) ~= "string" then
    bytes = tostring(uv.hrtime()) .. tostring(os.time()) .. tostring({})
  end
  return (bytes:gsub(".", function(c)
    return ("%02x"):format(c:byte())
  end)):sub(1, n * 2)
end

-- interfaces virtuais/VPN que não são "a rede local"
local VIRTUAL = {
  "^docker",
  "^br%-",
  "^veth",
  "^virbr",
  "^vboxnet",
  "^vmnet",
  "^tun",
  "^tap",
  "^wg",
  "^utun",
  "^awdl",
  "^llw",
  "^bridge",
  "vEthernet",
  "VirtualBox",
  "VMware",
  "WSL",
  "Loopback",
}

local function private(ip)
  if ip:match("^192%.168%.") or ip:match("^10%.") then
    return true
  end
  local b = tonumber(ip:match("^172%.(%d+)%.") or "")
  return b ~= nil and b >= 16 and b <= 31
end

--- interfaces IPv4 ativas: { {name, ip}, ... } (sem loopback e virtuais)
function M.interfaces()
  local out = {}
  for name, addrs in pairs(uv.interface_addresses() or {}) do
    local virtual = false
    for _, pat in ipairs(VIRTUAL) do
      if name:find(pat) then
        virtual = true
      end
    end
    for _, a in ipairs(addrs) do
      if not virtual and not a.internal and (a.family == "inet" or a.family == "ipv4") then
        out[#out + 1] = { name = name, ip = a.ip }
      end
    end
  end
  table.sort(out, function(a, b)
    local pa, pb = private(a.ip) and 0 or 1, private(b.ip) and 0 or 1
    if pa ~= pb then
      return pa < pb
    end
    return a.name < b.name
  end)
  return out
end

--- IP deste PC na rede local (e o nome da interface)
function M.lan_ip()
  local first = M.interfaces()[1]
  if first then
    return first.ip, first.name
  end
end

--- comando (lista) que mostra a rota padrão: por onde a internet sai
function M.default_route_cmd()
  if M.is_win then
    return {
      "powershell.exe",
      "-NoProfile",
      "-Command",
      'Get-NetRoute -DestinationPrefix 0.0.0.0/0 | Sort-Object RouteMetric | ForEach-Object { "$($_.NextHop) via $($_.InterfaceAlias)" }',
    }
  elseif M.is_mac then
    return { "sh", "-c", "route -n get default 2>/dev/null | awk '/gateway|interface/ {print $1, $2}'" }
  end
  return { "sh", "-c", "ip route show default 2>/dev/null" }
end

--- comando (lista) que mostra os servidores DNS em uso
function M.dns_cmd()
  if M.is_win then
    return {
      "powershell.exe",
      "-NoProfile",
      "-Command",
      "Get-DnsClientServerAddress -AddressFamily IPv4 | Where-Object ServerAddresses | ForEach-Object { \"$($_.InterfaceAlias): $($_.ServerAddresses -join ', ')\" }",
    }
  elseif M.is_mac then
    return { "sh", "-c", "scutil --dns | awk '/nameserver/ {print $3}' | sort -u" }
  end
  return { "sh", "-c", "resolvectl dns 2>/dev/null || grep '^nameserver' /etc/resolv.conf 2>/dev/null" }
end

---------------------------------------------------------------
-- Portas abertas: {proto, port, addrs, exp, proc, pid}
---------------------------------------------------------------
--- local = só esta máquina · rede = um IP específico · todas = todas as interfaces
function M.exposure(addr)
  if addr == "0.0.0.0" or addr == "*" or addr == "::" or addr == "" then
    return "todas"
  elseif addr:match("^127%.") or addr == "::1" then
    return "local"
  end
  return "rede"
end

local RANK = { ["local"] = 1, rede = 2, todas = 3 }

--- agrupa por proto+porta+pid e ordena (porta, proto, pid)
local function collect(rows)
  local by, list = {}, {}
  for _, r in ipairs(rows) do
    local key = r.proto .. r.port .. (r.pid or "")
    local e = by[key]
    if not e then
      e = { proto = r.proto, port = r.port, addrs = {}, exp = M.exposure(r.addr), proc = r.proc, pid = r.pid }
      by[key] = e
      list[#list + 1] = e
    end
    if not vim.tbl_contains(e.addrs, r.addr) then
      e.addrs[#e.addrs + 1] = r.addr
    end
    if RANK[M.exposure(r.addr)] > RANK[e.exp] then
      e.exp = M.exposure(r.addr)
    end
  end
  table.sort(list, function(a, b)
    if a.port ~= b.port then
      return a.port < b.port
    end
    if a.proto ~= b.proto then
      return a.proto < b.proto
    end
    return (a.pid or 0) < (b.pid or 0)
  end)
  return list
end

local function clean_addr(addr)
  -- "[fe80::1]%eth0" / "127.0.0.53%lo" / "[::1]" → sem interface e sem colchetes
  return (addr:gsub("%%[^%]]*", ""):gsub("^%[", ""):gsub("%]$", ""))
end

--- hexadecimal → número, dígito a dígito: tonumber(x, 16) usa o `long` do C, que no
--- Windows tem 32 bits e achata endereços de 64 bits em 4294967295
function M.hex(text)
  local n = 0
  for digit in text:gsub("^0[xX]", ""):gmatch("%x") do
    n = n * 16 + tonumber(digit, 16)
  end
  return n
end

--- Linux: `ss -tulpnH`
function M.parse_ss(text)
  local rows = {}
  for line in text:gmatch("[^\n]+") do
    local f = vim.split(vim.trim(line), "%s+")
    local proto, local_addr = f[1], f[5]
    if proto and local_addr and (proto == "tcp" or proto == "udp") then
      local addr, port = local_addr:match("^(.*):([%d%*]+)$")
      if addr then
        local rest = table.concat(f, " ", 7)
        local proc, pid = rest:match('%(%("([^"]+)",pid=(%d+)')
        rows[#rows + 1] =
          { proto = proto, port = tonumber(port) or 0, addr = clean_addr(addr), proc = proc, pid = tonumber(pid) }
      end
    end
  end
  return collect(rows)
end

--- macOS: `lsof -nP +c 0 -iTCP -sTCP:LISTEN`
function M.parse_lsof(text)
  local rows = {}
  for line in text:gmatch("[^\n]+") do
    local cmd, pid = line:match("^(%S+)%s+(%d+)%s")
    local name = line:match("TCP%s+(%S+)%s+%(LISTEN%)")
    if cmd and name then
      local addr, port = name:match("^(.*):(%d+)$")
      if addr then
        rows[#rows + 1] = {
          proto = "tcp",
          port = tonumber(port),
          addr = clean_addr(addr),
          proc = (cmd:gsub("\\x20", " ")),
          pid = tonumber(pid),
        }
      end
    end
  end
  return collect(rows)
end

--- Windows: `netstat -ano -p TCP` (+ IPv6) com nomes do `tasklist /FO CSV /NH`.
--- Não depende do idioma: "escutando" = endereço remoto 0.0.0.0:0 ou [::]:0.
function M.parse_netstat(text, tasklist)
  local names = {}
  for name, pid in (tasklist or ""):gmatch('"([^"]+)","(%d+)"') do
    names[tonumber(pid)] = name:gsub("%.exe$", "")
  end
  local rows = {}
  for line in text:gmatch("[^\n]+") do
    local proto, laddr, raddr, pid = line:match("^%s*(TCP)%s+(%S+)%s+(%S+)%s+%S+%s+(%d+)")
    if proto and (raddr == "0.0.0.0:0" or raddr == "[::]:0") then
      local addr, port = laddr:match("^(.*):(%d+)$")
      if addr then
        pid = tonumber(pid)
        rows[#rows + 1] =
          { proto = "tcp", port = tonumber(port), addr = clean_addr(addr), proc = names[pid], pid = pid }
      end
    end
  end
  return collect(rows)
end

--- portas escutando neste PC → cb(lista, erro?)
function M.listening_ports(cb)
  if M.is_win then
    vim.system(
      { "netstat", "-ano" },
      { text = true },
      vim.schedule_wrap(function(ns)
        vim.system(
          { "tasklist", "/FO", "CSV", "/NH" },
          { text = true },
          vim.schedule_wrap(function(tl)
            cb(M.parse_netstat(ns.stdout or "", tl.stdout or ""))
          end)
        )
      end)
    )
  elseif M.is_mac then
    vim.system(
      { "lsof", "-nP", "+c", "0", "-iTCP", "-sTCP:LISTEN" },
      { text = true },
      vim.schedule_wrap(function(res)
        cb(M.parse_lsof(res.stdout or ""))
      end)
    )
  else
    vim.system(
      { "sh", "-c", "ss -tulpnH 2>/dev/null || ss -tulnH" },
      { text = true },
      vim.schedule_wrap(function(res)
        cb(M.parse_ss(res.stdout or ""))
      end)
    )
  end
end

---------------------------------------------------------------
-- Idade dos processos (segundos desde que começaram)
---------------------------------------------------------------
--- "[[dd-]hh:]mm:ss" → segundos
function M.parse_etime(s)
  local d, rest = s:match("^(%d+)%-(.+)$")
  local parts = vim.split(rest or s, ":")
  local secs = 0
  for _, p in ipairs(parts) do
    secs = secs * 60 + (tonumber(p) or 0)
  end
  return secs + (tonumber(d) or 0) * 86400
end

function M.process_ages(pids, cb)
  if #pids == 0 then
    return cb({})
  end
  if M.is_win then
    local ps = ('Get-Process -Id %s -ErrorAction SilentlyContinue | ForEach-Object { "$($_.Id) $([int]((Get-Date) - $_.StartTime).TotalSeconds)" }'):format(
      table.concat(pids, ",")
    )
    vim.system(
      { "powershell.exe", "-NoProfile", "-Command", ps },
      { text = true },
      vim.schedule_wrap(function(res)
        local ages = {}
        for pid, secs in (res.stdout or ""):gmatch("(%d+)%s+(%d+)") do
          ages[tonumber(pid)] = tonumber(secs)
        end
        cb(ages)
      end)
    )
    return
  end
  vim.system(
    { "ps", "-o", "pid=,etime=", "-p", table.concat(pids, ",") },
    { text = true },
    vim.schedule_wrap(function(res)
      local ages = {}
      for pid, et in (res.stdout or ""):gmatch("(%d+)%s+([%d:%-]+)") do
        ages[tonumber(pid)] = M.parse_etime(et)
      end
      cb(ages)
    end)
  )
end

--- nome do programa de cada PID (só os que existem) → cb({ [pid] = "cloudflared" })
function M.process_names(pids, cb)
  if #pids == 0 then
    return cb({})
  end
  local argv = { "ps", "-o", "pid=,comm=", "-p", table.concat(pids, ",") }
  if M.is_win then
    argv = {
      "powershell.exe",
      "-NoProfile",
      "-Command",
      ('Get-Process -Id %s -ErrorAction SilentlyContinue | ForEach-Object { "$($_.Id) $($_.ProcessName)" }'):format(
        table.concat(pids, ",")
      ),
    }
  end
  vim.system(
    argv,
    { text = true },
    vim.schedule_wrap(function(res)
      local names = {}
      for pid, name in (res.stdout or ""):gmatch("(%d+)%s+([^\r\n]+)") do
        names[tonumber(pid)] = vim.fs.basename(vim.trim(name)) -- o macOS mostra o caminho inteiro
      end
      cb(names)
    end)
  )
end

---------------------------------------------------------------
-- Firewall deste PC
---------------------------------------------------------------
--- libera `port` só para a rede local → script, admin, nota (script nil = não precisa)
function M.firewall_allow_lan(port)
  if M.is_win then
    return table.concat({
      ("Get-NetFirewallRule -Name 'nvim-lan-%d' -ErrorAction SilentlyContinue | Remove-NetFirewallRule"):format(port),
      ("New-NetFirewallRule -Name 'nvim-lan-%d' -DisplayName 'Neovim: porta %d (só rede local)' -Direction Inbound -Protocol TCP -LocalPort %d -RemoteAddress LocalSubnet -Action Allow | Out-Null"):format(
        port,
        port,
        port
      ),
      ("Write-Host 'Porta %d liberada só para a rede local'"):format(port),
      "Read-Host 'Enter para fechar'",
    }, "\n"),
      true,
      "Cria uma regra no Firewall do Windows só para a rede local (LocalSubnet)."
  elseif M.is_mac then
    return nil,
      false,
      "No macOS o firewall é por aplicativo: na primeira conexão ele pergunta se permite. "
        .. "Se não perguntou: Ajustes do Sistema → Rede → Firewall → Opções → permita o programa."
  end
  -- as três faixas de rede local (as mesmas que private() reconhece)
  return ("sudo ufw allow from 192.168.0.0/16 to any port %d proto tcp && sudo ufw allow from 10.0.0.0/8 to any port %d proto tcp && sudo ufw allow from 172.16.0.0/12 to any port %d proto tcp && sudo ufw status | grep %d; read -rp 'Enter para fechar'"):format(
    port,
    port,
    port,
    port
  ),
    false,
    "Libera a porta só para a rede local (ufw). Sem ufw ativo, não precisa."
end

return M
