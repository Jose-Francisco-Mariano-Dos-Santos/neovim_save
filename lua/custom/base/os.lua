------------------------------------------------------------------
-- OS: tudo o que muda entre Linux, macOS e Windows fica aqui.
-- Os outros módulos (servers, painel, segurança, compartilhar, deploy,
-- runner, cmake, uteis, devcheck) só chamam estas funções.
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

---------------------------------------------------------------
-- SSH deste PC
---------------------------------------------------------------
local function read(path)
  local f = io.open(path, "r")
  if not f then
    return ""
  end
  local s = f:read("*a")
  f:close()
  return s
end

--- arquivo(s) de configuração do servidor SSH deste PC
function M.sshd_config_files()
  if M.is_win then
    local base = (vim.env.ProgramData or "C:/ProgramData") .. "/ssh"
    return { base .. "/sshd_config" }
  end
  local files = vim.fn.glob("/etc/ssh/sshd_config.d/*.conf", false, true)
  files[#files + 1] = "/etc/ssh/sshd_config"
  return files
end

--- SSH deste PC → cb({on, password}) (on = algo escutando na porta 22)
function M.ssh_server_status(cb)
  M.listening_ports(function(list)
    local on = false
    for _, e in ipairs(list) do
      if e.proto == "tcp" and e.port == 22 then
        on = true
      end
    end
    -- a 1ª ocorrência vale no sshd (os .d vêm antes do arquivo principal)
    local password
    for _, file in ipairs(M.sshd_config_files()) do
      for line in read(file):gmatch("[^\r\n]+") do
        local v = line:match("^%s*[Pp]assword[Aa]uthentication%s+(%a+)")
        if v and password == nil then
          password = v:lower() == "yes"
        end
      end
    end
    if password == nil then
      password = true -- padrão do OpenSSH
    end
    cb({ on = on, password = password })
  end)
end

---------------------------------------------------------------
-- Chaves SSH (conferidas aqui mesmo, sem depender do ssh-keygen)
---------------------------------------------------------------
local function is_key_type(w)
  return w:match("^ssh%-[%w@.-]+$") or w:match("^ecdsa%-[%w@.-]+$") or w:match("^sk%-[%w@.-]+$")
end

--- O blob da chave é uma sequência de campos (tamanho uint32 + bytes). Válido
--- só se o 1º campo for o próprio tipo e os campos cobrirem o blob inteiro:
--- chave cortada ou com caractere trocado não passa.
local function key_blob_ok(ktype, blob)
  local pos, first = 1, nil
  while pos <= #blob do
    if pos + 3 > #blob then
      return false
    end
    local a, b, c, d = blob:byte(pos, pos + 3)
    local len = ((a * 256 + b) * 256 + c) * 256 + d
    local field = blob:sub(pos + 4, pos + 3 + len)
    if #field ~= len then
      return false
    end
    first = first or field
    pos = pos + 4 + len
  end
  return first == ktype
end

--- Chave pública (conteúdo do .pub) → {line, type, key, comment, fingerprint} ou nil, motivo.
--- Aceita a chave quebrada em várias linhas (colagem do celular).
--- fingerprint é igual ao do `ssh-keygen -l` (SHA256:...).
function M.parse_pubkey(text)
  if (text or ""):find("PRIVATE KEY", 1, true) then
    return nil, "isto é a chave PRIVADA: mande o arquivo .pub"
  end
  local words = vim.split(vim.trim(text or ""), "%s+", { trimempty = true })
  local ktype = words[1]
  if not ktype or not is_key_type(ktype) then
    return nil, "não começa com o tipo da chave (ssh-ed25519, ssh-rsa, ecdsa-...)"
  end
  local b64 = ""
  for i = 2, #words do
    if not words[i]:match("^[A-Za-z0-9+/=]+$") then
      break
    end
    b64 = b64 .. words[i]
    local ok, blob = pcall(vim.base64.decode, b64)
    if ok and key_blob_ok(ktype, blob) then
      local comment = table.concat(words, " ", i + 1)
      local fp = vim.base64.encode(vim.text.hexdecode(vim.fn.sha256(blob))):gsub("=+$", "")
      return {
        line = ktype .. " " .. b64 .. (comment ~= "" and (" " .. comment) or ""),
        type = ktype,
        key = b64,
        comment = comment,
        fingerprint = "SHA256:" .. fp,
      }
    end
  end
  return nil, "chave incompleta ou com caractere trocado (foi digitada à mão?)"
end

--- Linhas do authorized_keys depois de autorizar `key` (de M.parse_pubkey):
--- tira as chaves ilegíveis (digitadas errado) e as antigas do MESMO aparelho
--- (mesmo comentário, chave diferente). Linhas que não são chave ficam.
--- → linhas novas, linhas removidas, já estava autorizada
function M.authorized_keys_update(lines, key)
  local keep, removed, present = {}, {}, false
  for _, l in ipairs(lines) do
    local words = vim.split(vim.trim(l), "%s+", { trimempty = true })
    local start
    if l:match("^%s*[^#]") then
      for i, w in ipairs(words) do
        if is_key_type(w) then
          start = i
          break
        end
      end
    end
    if not start then
      keep[#keep + 1] = l -- vazia, comentário ou algo que não é chave
    else
      local k = M.parse_pubkey(table.concat(words, " ", start))
      if not k then
        removed[#removed + 1] = l
      elseif k.key == key.key then
        present = true
        keep[#keep + 1] = l
      elseif key.comment ~= "" and k.comment == key.comment then
        removed[#removed + 1] = l
      else
        keep[#keep + 1] = l
      end
    end
  end
  if not present then
    keep[#keep + 1] = key.line
  end
  return keep, removed, present
end

--- script para LIGAR o SSH deste PC (só chave, sem root, só rede local).
--- Retorna script, admin (Windows: precisa de janela elevada).
function M.ssh_enable_script(pubkey, user, ip)
  user = user or vim.env.USER or vim.env.USERNAME or "usuario"
  ip = ip or M.lan_ip() or "IP-DESTE-PC"
  if M.is_win then
    local lines = {
      "$ErrorActionPreference = 'Stop'",
      "# 1) OpenSSH Server (recurso do Windows)",
      "if (-not (Get-Service sshd -ErrorAction SilentlyContinue)) { Add-WindowsCapability -Online -Name OpenSSH.Server~~~~0.0.1.0 | Out-Null }",
      "Start-Service sshd",
      "# 2) só chave: sem senha",
      '$cfg = "$env:ProgramData\\ssh\\sshd_config"',
      "$t = Get-Content $cfg -Raw",
      "$t = $t -replace '(?m)^#?\\s*PasswordAuthentication\\s+\\w+', 'PasswordAuthentication no'",
      "if ($t -notmatch '(?m)^PasswordAuthentication') { $t = \"PasswordAuthentication no`r`n\" + $t }",
      "Set-Content -Path $cfg -Value $t -Encoding ascii",
    }
    if pubkey and pubkey ~= "" then
      vim.list_extend(lines, {
        "# 3) chave do outro aparelho. Contas do grupo Administradores usam o arquivo",
        "#    administrators_authorized_keys (regra do OpenSSH do Windows); as outras, ~/.ssh.",
        "#    O grupo é o da SUA conta (a janela elevada pode ser de outra).",
        ("$key = '%s'"):format(pubkey:gsub("'", "''")),
        ("$user = '%s'"):format(user:gsub("'", "''")),
        ("$home_dir = '%s'"):format((vim.env.USERPROFILE or ("C:\\Users\\" .. user)):gsub("'", "''")),
        "$admins = Get-LocalGroupMember -SID 'S-1-5-32-544' -ErrorAction SilentlyContinue | Where-Object { $_.Name -like \"*\\$user\" }",
        "if ($admins) {",
        '  $ak = "$env:ProgramData\\ssh\\administrators_authorized_keys"',
        "  Add-Content -Path $ak -Value $key",
        "  icacls $ak /inheritance:r /grant '*S-1-5-32-544:F' /grant '*S-1-5-18:F' | Out-Null",
        "} else {",
        '  New-Item -ItemType Directory -Force "$home_dir\\.ssh" | Out-Null',
        '  Add-Content -Path "$home_dir\\.ssh\\authorized_keys" -Value $key',
        "}",
      })
    end
    vim.list_extend(lines, {
      "# 4) firewall: porta 22 só para a rede local",
      "Get-NetFirewallRule -Name 'OpenSSH-Server-In-TCP' -ErrorAction SilentlyContinue | Disable-NetFirewallRule",
      "Get-NetFirewallRule -Name 'nvim-sshd-lan' -ErrorAction SilentlyContinue | Remove-NetFirewallRule",
      "New-NetFirewallRule -Name 'nvim-sshd-lan' -DisplayName 'OpenSSH (só rede local)' -Direction Inbound -Protocol TCP -LocalPort 22 -RemoteAddress LocalSubnet -Action Allow | Out-Null",
      "# 5) liga (e liga junto com o Windows)",
      "Set-Service sshd -StartupType Automatic",
      "Restart-Service sshd",
      ("Write-Host ''; Write-Host 'Pronto. Do outro aparelho: ssh %s@%s'"):format(user, ip),
      "Read-Host 'Enter para fechar'",
    })
    return table.concat(lines, "\n"), true
  end

  local lines = { "set -e" }
  if M.is_mac then
    vim.list_extend(lines, {
      "# 1) macOS: o servidor SSH já vem no sistema (Login Remoto)",
    })
  else
    vim.list_extend(lines, {
      "# 1) servidor SSH (se ainda não estiver instalado)",
      "command -v sshd >/dev/null || [ -x /usr/sbin/sshd ] || {",
      "if command -v apt-get >/dev/null; then sudo apt-get update && sudo apt-get install -y openssh-server",
      "elif command -v dnf >/dev/null; then sudo dnf install -y openssh-server",
      "elif command -v pacman >/dev/null; then sudo pacman -S --noconfirm openssh",
      "elif command -v zypper >/dev/null; then sudo zypper install -y openssh-server; fi",
      "}",
    })
  end
  vim.list_extend(lines, {
    "",
    "# 2) só chave: sem senha e sem root (quem não tiver a chave não entra)",
    "#    LogLevel VERBOSE: o log mostra a impressão digital da chave recusada",
    "sudo mkdir -p /etc/ssh/sshd_config.d",
    [[printf 'PasswordAuthentication no\nKbdInteractiveAuthentication no\nPermitRootLogin no\nPubkeyAuthentication yes\nLogLevel VERBOSE\n' | sudo tee /etc/ssh/sshd_config.d/00-endurecer.conf >/dev/null]],
    "grep -qE '^[[:space:]]*Include[[:space:]]+/etc/ssh/sshd_config.d/' /etc/ssh/sshd_config || echo 'ATENÇÃO: seu sshd_config não lê sshd_config.d — confira PasswordAuthentication manualmente'",
    "",
    "# 3) chave do aparelho que vai acessar este PC",
    "mkdir -p ~/.ssh && chmod 700 ~/.ssh && touch ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys",
  })
  if pubkey and pubkey ~= "" then
    lines[#lines + 1] = ("grep -qxF %s ~/.ssh/authorized_keys || echo %s >> ~/.ssh/authorized_keys"):format(
      M.quote(pubkey),
      M.quote(pubkey)
    )
  else
    lines[#lines + 1] =
      "[ -s ~/.ssh/authorized_keys ] || echo 'ATENÇÃO: nenhuma chave autorizada ainda — ninguém vai conseguir entrar'"
  end
  if M.is_mac then
    vim.list_extend(lines, {
      "",
      "# 4) liga o Login Remoto (o firewall do macOS pergunta/permite o sshd sozinho)",
      "sudo launchctl enable system/com.openssh.sshd 2>/dev/null || true",
      "sudo launchctl bootstrap system /System/Library/LaunchDaemons/ssh.plist 2>/dev/null \\",
      "  || sudo launchctl load -w /System/Library/LaunchDaemons/ssh.plist 2>/dev/null \\",
      "  || sudo systemsetup -setremotelogin on",
    })
  else
    vim.list_extend(lines, {
      "",
      "# 4) firewall: se o ufw estiver ativo, libera o SSH só para a rede local",
      "if command -v ufw >/dev/null && sudo ufw status | grep -q 'Status: active'; then",
      "  sudo ufw allow from 192.168.0.0/16 to any port 22 proto tcp",
      "  sudo ufw allow from 10.0.0.0/8 to any port 22 proto tcp",
      "  sudo ufw allow from 172.16.0.0/12 to any port 22 proto tcp",
      "fi",
      "",
      "# 5) liga",
      "# o teste abaixo precisa de /run/sshd, que só existe com o serviço rodando",
      "# (Ubuntu recente sobe o SSH sob demanda, pelo ssh.socket)",
      "sudo install -d -m 0755 /run/sshd",
      "sudo sshd -t",
      "sudo systemctl enable --now ssh 2>/dev/null || sudo systemctl enable --now sshd",
    })
  end
  lines[#lines + 1] = ('echo; echo "Pronto. Do outro aparelho: ssh %s@%s"'):format(user, ip)
  return table.concat(lines, "\n"), false
end

--- script para DESLIGAR o SSH deste PC → script, admin
function M.ssh_disable_script()
  if M.is_win then
    return table.concat({
      "Stop-Service sshd -ErrorAction SilentlyContinue",
      "Set-Service sshd -StartupType Disabled -ErrorAction SilentlyContinue",
      "Get-NetFirewallRule -Name 'nvim-sshd-lan' -ErrorAction SilentlyContinue | Remove-NetFirewallRule",
      "Write-Host 'SSH deste PC desligado'",
      "Read-Host 'Enter para fechar'",
    }, "\n"),
      true
  elseif M.is_mac then
    return table.concat({
      "# desliga o Login Remoto (SSH) do macOS",
      "sudo launchctl bootout system/com.openssh.sshd 2>/dev/null || true",
      "sudo launchctl disable system/com.openssh.sshd 2>/dev/null || true",
      'echo "SSH deste PC desligado"',
    }, "\n"),
      false
  end
  return table.concat({
    "# desliga o SSH deste PC (Ubuntu recente usa ssh.socket além do serviço)",
    "sudo systemctl disable --now ssh.socket 2>/dev/null || true",
    "sudo systemctl disable --now ssh 2>/dev/null || true",
    "sudo systemctl disable --now sshd 2>/dev/null || true",
    'echo "SSH deste PC desligado"',
  }, "\n"),
    false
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
