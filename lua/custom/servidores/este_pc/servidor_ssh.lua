------------------------------------------------------------------
-- ESTE PC · SISTEMA: o servidor SSH deste PC em cada sistema.
--
--   ssh_server_status   ligado (em que portas)? aceita senha?
--   parse_pubkey        confere a chave pública (tipo, tamanho, impressão digital)
--   authorized_keys_update  linhas novas do ~/.ssh/authorized_keys
--   ssh_enable_script / ssh_disable_script
--       Linux: openssh-server (systemd) · macOS: Login Remoto · Windows: OpenSSH Server
------------------------------------------------------------------
local M = {}
local uv = vim.uv
local O = require("custom.base.sistema_operacional")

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
  if O.is_win then
    local base = (vim.env.ProgramData or "C:/ProgramData") .. "/ssh"
    return { base .. "/sshd_config" }
  end
  local files = vim.fn.glob("/etc/ssh/sshd_config.d/*.conf", false, true)
  files[#files + 1] = "/etc/ssh/sshd_config"
  return files
end

--- "Port 2222" no texto de um sshd_config → 2222 (a 1ª ocorrência vale), ou nil
function M.parse_sshd_port(text)
  for line in (text or ""):gmatch("[^\r\n]+") do
    local v = line:match("^%s*[Pp][Oo][Rr][Tt]%s+(%d+)")
    if v then
      return tonumber(v)
    end
  end
end

--- porta configurada no sshd deste PC, ou nil (não configurada = padrão 22)
function M.sshd_config_port()
  for _, file in ipairs(M.sshd_config_files()) do
    local port = M.parse_sshd_port(read(file))
    if port then
      return port
    end
  end
end

--- todas as portas configuradas no sshd ("Port" pode repetir) → { [2222] = true }; nenhuma = 22
local function configured_ports()
  local ports = {}
  for _, file in ipairs(M.sshd_config_files()) do
    for line in read(file):gmatch("[^\r\n]+") do
      local v = line:match("^%s*[Pp][Oo][Rr][Tt]%s+(%d+)")
      if v then
        ports[tonumber(v)] = true
      end
    end
  end
  return next(ports) and ports or { [22] = true }
end

--- PasswordAuthentication dos arquivos → true | false | nil (só o administrador consegue ler)
local function configured_password()
  -- a 1ª ocorrência vale no sshd (os .d vêm antes do arquivo principal)
  for _, file in ipairs(M.sshd_config_files()) do
    local f = io.open(file, "r")
    if not f and uv.fs_stat(file) then
      return nil -- Fedora/RHEL: 0600 do root
    end
    local text = f and f:read("*a") or ""
    if f then
      f:close()
    end
    for line in text:gmatch("[^\r\n]+") do
      local v = line:match("^%s*[Pp]assword[Aa]uthentication%s+(%a+)")
      if v then
        return v:lower() == "yes"
      end
    end
  end
  return true -- padrão do OpenSSH
end

--- "Permission denied (publickey,password)." → o servidor aceita senha? nil = não respondeu isso
function M.parse_auth_methods(text)
  local methods = (text or ""):match("Permission denied %(([%w%-,]+)%)")
  if not methods then
    return nil
  end
  return methods:find("password", 1, true) ~= nil or methods:find("keyboard-interactive", 1, true) ~= nil
end

--- pergunta ao próprio sshd quais métodos ele aceita (sem tentar entrar, e sem ler nem
--- gravar nada em ~/.ssh) → cb(true | false | nil)
local function ask_sshd(port, cb)
  if not O.has("ssh") then
    return cb(nil)
  end
  local null = O.is_win and "NUL" or "/dev/null"
  local cmd = { "ssh", "-F", null, "-p", tostring(port) }
  for _, o in ipairs({
    "BatchMode=yes",
    "PreferredAuthentications=none",
    "PubkeyAuthentication=no",
    "StrictHostKeyChecking=no",
    "UserKnownHostsFile=" .. null,
    "GlobalKnownHostsFile=" .. null,
    "ConnectTimeout=3",
  }) do
    vim.list_extend(cmd, { "-o", o })
  end
  vim.list_extend(cmd, { "nvim-consulta@127.0.0.1", "true" })
  vim.system(
    cmd,
    { text = true, timeout = 5000 },
    vim.schedule_wrap(function(res)
      cb(M.parse_auth_methods(res.stderr))
    end)
  )
end

--- SSH deste PC → cb({on, port, ports, password, err}). password = nil: não deu para saber.
--- err: não deu para ver as portas (on = false não quer dizer desligado)
function M.ssh_server_status(cb)
  O.listening_ports(function(list, err)
    local configured, ports = configured_ports(), {}
    for _, e in ipairs(list) do
      if e.proto == "tcp" and (configured[e.port] or (e.proc or ""):find("^sshd")) then
        ports[#ports + 1] = e.port
      end
    end
    -- configuração ilegível (ou porta trocada pelo ssh.socket): a 22 continua valendo
    if #ports == 0 then
      for _, e in ipairs(list) do
        if e.proto == "tcp" and e.port == 22 then
          ports[1] = 22
        end
      end
    end
    local st = { on = #ports > 0, port = ports[1], ports = ports, password = configured_password(), err = err }
    if st.password ~= nil or not st.on then
      return cb(st)
    end
    ask_sshd(st.port, function(password)
      st.password = password
      cb(st)
    end)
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
--- manter = true: a de mesmo nome é de OUTRO aparelho e continua valendo.
--- → linhas novas, linhas removidas, já estava autorizada, removidas por ter o mesmo nome
function M.authorized_keys_update(lines, key, manter)
  local keep, removed, present, same = {}, {}, false, {}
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
      elseif not manter and key.comment ~= "" and k.comment == key.comment then
        removed[#removed + 1] = l
        same[#same + 1] = k
      else
        keep[#keep + 1] = l
      end
    end
  end
  if not present then
    keep[#keep + 1] = key.line
  end
  return keep, removed, present, same
end

--- script para LIGAR o SSH deste PC (só chave, sem root, só rede local).
--- opts.remover: linhas do authorized_keys que saem (chave antiga do mesmo aparelho, linha quebrada)
--- opts.ligado: o SSH já está no ar ("Endurecer"): sem nenhuma chave autorizada,
---   para antes de desligar a senha (ninguém mais entraria)
--- Retorna script, admin (Windows: precisa de janela elevada).
function M.ssh_enable_script(pubkey, user, ip, opts)
  opts = opts or {}
  user = user or vim.env.USER or vim.env.USERNAME or "usuario"
  ip = ip or O.lan_ip() or "IP-DESTE-PC"
  if O.is_win then
    local lines = {
      "$ErrorActionPreference = 'Stop'",
      "# 1) OpenSSH Server (recurso do Windows)",
      "if (-not (Get-Service sshd -ErrorAction SilentlyContinue)) { Add-WindowsCapability -Online -Name OpenSSH.Server~~~~0.0.1.0 | Out-Null }",
      "Start-Service sshd",
    }
    if pubkey and pubkey ~= "" then
      vim.list_extend(lines, {
        "# 2) chave do outro aparelho. Contas do grupo Administradores usam o arquivo",
        "#    administrators_authorized_keys (regra do OpenSSH do Windows); as outras, ~/.ssh.",
        "#    O grupo é o da SUA conta (a janela elevada pode ser de outra).",
        ("$key = '%s'"):format(pubkey:gsub("'", "''")),
        "# sem quebra de linha no fim do arquivo, a chave nova grudaria na anterior e nenhuma valeria",
        "function Add-Chave($f) {",
        "  $t = if (Test-Path $f) { [IO.File]::ReadAllText($f) } else { '' }",
        '  if ($t -and -not $t.EndsWith("`n")) { [IO.File]::AppendAllText($f, "`r`n") }',
        '  [IO.File]::AppendAllText($f, "$key`r`n")',
        "}",
        ("$user = '%s'"):format(user:gsub("'", "''")),
        ("$home_dir = '%s'"):format((vim.env.USERPROFILE or ("C:\\Users\\" .. user)):gsub("'", "''")),
        "$admins = Get-LocalGroupMember -SID 'S-1-5-32-544' -ErrorAction SilentlyContinue | Where-Object { $_.Name -like \"*\\$user\" }",
        "if ($admins) {",
        '  $ak = "$env:ProgramData\\ssh\\administrators_authorized_keys"',
        "  Add-Chave $ak",
        "  icacls $ak /inheritance:r /grant '*S-1-5-32-544:F' /grant '*S-1-5-18:F' | Out-Null",
        "} else {",
        '  New-Item -ItemType Directory -Force "$home_dir\\.ssh" | Out-Null',
        '  Add-Chave "$home_dir\\.ssh\\authorized_keys"',
        "}",
      })
    end
    if opts.ligado then
      vim.list_extend(lines, {
        "# sem senha e sem chave ninguém entraria: confere antes de mudar",
        ("$aks = @(\"$env:ProgramData\\ssh\\administrators_authorized_keys\", '%s\\.ssh\\authorized_keys')"):format(
          (vim.env.USERPROFILE or ("C:\\Users\\" .. user)):gsub("'", "''")
        ),
        "if (-not (Select-String -Path $aks -Pattern '^[^#]*(ssh-|ecdsa-)\\S+\\s+AAAA' -ErrorAction SilentlyContinue)) {",
        "  Write-Host 'Nenhuma chave autorizada: parei sem mudar o SSH.'; Read-Host 'Enter para fechar'; exit 1",
        "}",
      })
    end
    vim.list_extend(lines, {
      "# 3) só chave: sem senha (se o sshd recusar, volta a configuração de antes)",
      '$cfg = "$env:ProgramData\\ssh\\sshd_config"',
      'Copy-Item $cfg "$cfg.bak-nvim" -Force',
      "$t = Get-Content $cfg -Raw",
      "$t = $t -replace '(?m)^#?\\s*PasswordAuthentication\\s+\\w+', 'PasswordAuthentication no'",
      "if ($t -notmatch '(?m)^PasswordAuthentication') { $t = \"PasswordAuthentication no`r`n\" + $t }",
      "Set-Content -Path $cfg -Value $t -Encoding ascii",
      '$sshd = "$env:WINDIR\\System32\\OpenSSH\\sshd.exe"',
      "if (Test-Path $sshd) {",
      "  & $sshd -t",
      "  if ($LASTEXITCODE -ne 0) {",
      '    Copy-Item "$cfg.bak-nvim" $cfg -Force',
      "    Write-Host 'O sshd recusou a configuração: voltei a de antes.'; Read-Host 'Enter para fechar'; exit 1",
      "  }",
      "}",
    })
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
  if O.is_mac then
    vim.list_extend(lines, {
      "# 1) macOS: o servidor SSH já vem no sistema (Login Remoto)",
    })
  else
    vim.list_extend(lines, {
      "# 1) servidor SSH (se ainda não estiver instalado)",
      "command -v sshd >/dev/null || [ -x /usr/sbin/sshd ] || {",
      "if command -v apt-get >/dev/null; then sudo apt-get update && sudo DEBIAN_FRONTEND=noninteractive apt-get install -y --no-remove openssh-server",
      "elif command -v dnf >/dev/null; then sudo dnf install -y openssh-server",
      "elif command -v pacman >/dev/null; then sudo pacman -S --noconfirm openssh",
      "elif command -v zypper >/dev/null; then sudo zypper install -y openssh-server; fi",
      "}",
    })
  end
  vim.list_extend(lines, {
    "",
    "# 2) chave do aparelho que vai acessar este PC (cópia do arquivo antes: .bak-nvim)",
    "ak=~/.ssh/authorized_keys",
    'mkdir -p ~/.ssh && chmod 700 ~/.ssh && touch "$ak" && chmod 600 "$ak"',
    '[ ! -L "$ak" ] || ak=$(readlink -f "$ak")',
  })
  local remover = opts.remover or {}
  if (pubkey and pubkey ~= "") or #remover > 0 then
    lines[#lines + 1] = '[ ! -s "$ak" ] || cp -p "$ak" "$ak.bak-nvim"'
  end
  if pubkey and pubkey ~= "" then
    -- procura só o miolo da chave: a mesma chave com restrição (from="…") não é repetida
    lines[#lines + 1] = '[ -z "$(tail -c 1 "$ak")" ] || echo >> "$ak"'
    lines[#lines + 1] = ([=[grep -v '^[[:space:]]*#' "$ak" | grep -qF %s || echo %s >> "$ak"]=]):format(
      O.quote(pubkey:match("^%S+%s+(%S+)") or pubkey),
      O.quote(pubkey)
    )
  end
  for i, l in ipairs(remover) do
    if i == 1 then
      lines[#lines + 1] = "# tira a chave antiga deste aparelho e linhas quebradas"
    end
    -- o arquivo só é trocado com o novo inteiro no disco (grep: 1 = não sobrou linha; 2 = erro, para aqui)
    lines[#lines + 1] = ('grep -vxF -e %s "$ak" > "$ak.novo" || [ $? = 1 ]; chmod 600 "$ak.novo"; mv "$ak.novo" "$ak"'):format(
      O.quote(l)
    )
  end
  if opts.ligado then
    vim.list_extend(lines, {
      "# sem senha e sem chave ninguém entraria: confere antes de mudar o SSH",
      'ssh-keygen -lf "$ak" >/dev/null 2>&1 || { echo "Nenhuma chave autorizada: parei sem mudar o SSH."; exit 1; }',
    })
  else
    lines[#lines + 1] =
      "[ -s \"$ak\" ] || echo 'ATENÇÃO: nenhuma chave autorizada ainda — ninguém vai conseguir entrar'"
  end
  vim.list_extend(lines, {
    "",
    "# 3) só chave: sem senha e sem root (quem não tiver a chave não entra)",
    "#    LogLevel VERBOSE: o log mostra a impressão digital da chave recusada",
    "#    se algo falhar daqui em diante, volta a configuração de antes",
    "conf=/etc/ssh/sshd_config.d/00-endurecer.conf",
    "sudo mkdir -p /etc/ssh/sshd_config.d",
    'tinha=; if [ -e "$conf" ]; then tinha=1; sudo cp -p "$conf" "$conf.bak-nvim"; fi',
    "voltar() {",
    '  if [ -n "$tinha" ]; then sudo cp -p "$conf.bak-nvim" "$conf"; else sudo rm -f "$conf"; fi',
    "  echo 'Não deu certo: voltei a configuração do SSH de antes.'",
    "}",
    "trap voltar EXIT",
    [[printf 'PasswordAuthentication no\nKbdInteractiveAuthentication no\nPermitRootLogin no\nPubkeyAuthentication yes\nLogLevel VERBOSE\n' | sudo tee "$conf" >/dev/null]],
    "grep -qE '^[[:space:]]*Include[[:space:]]+/etc/ssh/sshd_config.d/' /etc/ssh/sshd_config || echo 'ATENÇÃO: seu sshd_config não lê sshd_config.d — confira PasswordAuthentication manualmente'",
  })
  if O.is_mac then
    vim.list_extend(lines, {
      "",
      "# 4) confere a configuração e liga o Login Remoto (o firewall do macOS permite o sshd sozinho;",
      "#    o sshd nasce a cada conexão, então a regra nova já vale para a próxima)",
      "if ls /etc/ssh/ssh_host_*_key >/dev/null 2>&1; then sudo sshd -t; fi",
      "sudo launchctl enable system/com.openssh.sshd 2>/dev/null || true",
      "sudo launchctl bootstrap system /System/Library/LaunchDaemons/ssh.plist 2>/dev/null \\",
      "  || sudo launchctl load -w /System/Library/LaunchDaemons/ssh.plist 2>/dev/null \\",
      "  || sudo systemsetup -setremotelogin on",
    })
  else
    vim.list_extend(lines, {
      "",
      "# 4) firewall: se o ufw estiver ligado, libera o SSH só para a rede local",
      '#    (ufw.conf em vez de "ufw status": não depende do idioma nem do sudo)',
      "if command -v ufw >/dev/null && grep -qs '^ENABLED=yes' /etc/ufw/ufw.conf; then",
      "  echo 'ufw ligado: liberando a porta 22 só para a rede local'",
      "  sudo ufw allow from 192.168.0.0/16 to any port 22 proto tcp",
      "  sudo ufw allow from 10.0.0.0/8 to any port 22 proto tcp",
      "  sudo ufw allow from 172.16.0.0/12 to any port 22 proto tcp",
      "else",
      "  echo 'ufw desligado: nada a liberar no firewall'",
      "fi",
      "",
      "# 5) liga",
      "# o teste abaixo precisa de /run/sshd, que só existe com o serviço rodando",
      "# (Ubuntu recente sobe o SSH sob demanda, pelo ssh.socket)",
      "sudo install -d -m 0755 /run/sshd",
      "sudo sshd -t",
      "antes=$(systemctl is-active ssh sshd 2>/dev/null | grep -cx active || true)",
      "sudo systemctl enable --now ssh 2>/dev/null || sudo systemctl enable --now sshd",
      "# já estava no ar: só passa a valer depois de reler (não derruba quem está conectado)",
      'if [ "$antes" != 0 ]; then sudo systemctl reload ssh 2>/dev/null || sudo systemctl reload sshd; fi',
    })
  end
  lines[#lines + 1] = "trap - EXIT"
  lines[#lines + 1] = ('echo; echo "Pronto. Do outro aparelho: ssh %s@%s"'):format(user, ip)
  return table.concat(lines, "\n"), false
end

--- script para DESLIGAR o SSH deste PC → script, admin
function M.ssh_disable_script()
  if O.is_win then
    return table.concat({
      "Stop-Service sshd -ErrorAction SilentlyContinue",
      "Set-Service sshd -StartupType Disabled -ErrorAction SilentlyContinue",
      "Get-NetFirewallRule -Name 'nvim-sshd-lan' -ErrorAction SilentlyContinue | Remove-NetFirewallRule",
      "Write-Host 'SSH deste PC desligado'",
      "Read-Host 'Enter para fechar'",
    }, "\n"),
      true
  elseif O.is_mac then
    return table.concat({
      "# desliga o Login Remoto (SSH) do macOS",
      "sudo true || { echo 'Sem administrador: nada mudou, o SSH continua como estava.'; exit 1; }",
      "sudo launchctl bootout system/com.openssh.sshd 2>/dev/null || true",
      "sudo launchctl disable system/com.openssh.sshd 2>/dev/null || true",
      "if launchctl print system/com.openssh.sshd >/dev/null 2>&1; then echo 'NÃO desligou: o Login Remoto continua no ar'; exit 1; fi",
      'echo "SSH deste PC desligado"',
    }, "\n"),
      false
  end
  return table.concat({
    "# desliga o SSH deste PC (Ubuntu recente usa ssh.socket além do serviço)",
    'if [ -n "$SSH_CONNECTION" ]; then',
    "  printf 'Você está neste PC por SSH e não vai conseguir entrar de novo. Digite SIM para desligar: '",
    "  read -r r || r=; [ \"$r\" = SIM ] || { echo 'Nada mudou.'; exit 3; }",
    "fi",
    "sudo true || { echo 'Sem administrador: nada mudou, o SSH continua como estava.'; exit 1; }",
    "sudo systemctl disable --now ssh.socket 2>/dev/null || true",
    "sudo systemctl disable --now ssh 2>/dev/null || true",
    "sudo systemctl disable --now sshd 2>/dev/null || true",
    "for u in ssh.socket ssh sshd; do",
    '  if systemctl is-active --quiet $u; then echo "NÃO desligou: $u continua no ar"; exit 1; fi',
    "done",
    'echo "SSH deste PC desligado"',
  }, "\n"),
    false
end

return M
