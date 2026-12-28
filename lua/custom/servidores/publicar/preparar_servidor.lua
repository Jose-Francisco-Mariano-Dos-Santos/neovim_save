------------------------------------------------------------------
-- PUBLICAR · 1) PREPARAR SERVIDOR (no host, uma vez): usuário com sudo +
-- chave, SSH sem senha/root, firewall (ufw), fail2ban e Docker.
------------------------------------------------------------------
local M = {}
local O = require("custom.base.sistema_operacional") -- Linux / macOS / Windows
local ui = require("custom.base.avisos_e_perguntas")
local ask_yes, input, select = ui.ask_yes, ui.input, ui.select
local Dados = require("custom.servidores.dados_salvos")
local Ssh = require("custom.servidores.ssh")
local Exec = require("custom.servidores.executar_com_previa")
local Comum = require("custom.servidores.publicar.dados_de_publicacao")
local sh = Comum.sh
local notify = require("custom.base.avisos_e_perguntas").notifier("Deploy")

---------------------------------------------------------------
-- 1) PREPARAR SERVIDOR (no host: usuário, SSH, firewall, fail2ban, Docker)
---------------------------------------------------------------
local facts_script = [[
. /etc/os-release 2>/dev/null
if ! command -v sudo >/dev/null && [ "$(id -u)" = 0 ]; then sudo() { [ "$1" = -n ] && shift; env "$@"; }; fi
echo "id=$ID"; echo "like=$ID_LIKE"; echo "ver=$VERSION_ID"
echo "arch=$(uname -m)"; echo "user=$(id -un)"; echo "uid=$(id -u)"
sudo -n true 2>/dev/null && echo "sudo=ok"
for b in ufw firewall-cmd docker fail2ban-client rsync apt-get dnf; do command -v $b >/dev/null 2>&1 && echo "has_$b=1"; done
[ -f /etc/iptables/rules.v4 ] && grep -q REJECT /etc/iptables/rules.v4 && echo "oracle_iptables=1"
grep -qs "^ENABLED=yes" /etc/ufw/ufw.conf && echo "ufw_active=1"
systemctl is-active --quiet firewalld 2>/dev/null && echo "firewalld_active=1"
systemctl is-active --quiet fail2ban 2>/dev/null && echo "f2b_active=1"
[ -f /etc/ssh/sshd_config.d/00-endurecer.conf ] && echo "ssh_hardened=1"
grep -q "^# endurecido pelo neovim" /etc/ssh/sshd_config 2>/dev/null && echo "ssh_hardened=1"
sudo -n sshd -T 2>/dev/null | grep -qx "port 443" && echo "ssh443=1"
sudo -n ss -tlnpH "sport = :443" 2>/dev/null | grep -v sshd | grep -q . && echo "p443_busy=1"
docker compose version >/dev/null 2>&1 && echo "compose=1"
[ -s /etc/docker/daemon.json ] && echo "daemon_json=1"
echo "containers=$(sudo -n docker ps -q 2>/dev/null | grep -c .)"
{ sudo -n ss -tulnpH 2>/dev/null || ss -tulnH 2>/dev/null; } | sed 's/^/ss=/'
curl -s -m 2 -o /dev/null -w "%{http_code}" -H "Authorization: Bearer Oracle" http://169.254.169.254/opc/v2/instance/ 2>/dev/null | grep -q 200 && echo "oci=1"
getent passwd | awk -F: '$3>=1000 && $3<65000 {print "human="$1}'
true
]]

-- root sem sudo instalado: um "sudo" que só roda o comando ("env" aceita VAR=x na frente)
local SUDO = 'command -v sudo >/dev/null || sudo() { env "$@"; }'

--- Coleta informações do servidor (SO, sudo, firewall, docker...) → cb(facts)
function M.facts(server, cb)
  Ssh.run(server, facts_script, function(ok, out, err)
    if not ok and out == "" then
      return notify("Sem acesso ao servidor:\n" .. err, vim.log.levels.ERROR)
    end
    local f = { humans = {} }
    local ss = {}
    for line in out:gmatch("[^\n]+") do
      local k, v = line:match("^([%w_]+)=(.*)$")
      if k == "human" then
        f.humans[#f.humans + 1] = v
      elseif k == "ss" then
        ss[#ss + 1] = v
      elseif k then
        f[k] = v
      end
    end
    local like = (f.id or "") .. " " .. (f.like or "")
    f.rhel = like:find("rhel") or like:find("fedora") or like:find("centos") or f.id == "ol"
    f.pm = f.has_dnf and f.rhel and "dnf" or (f.has_apt_get and "apt" or (f.has_dnf and "dnf" or "apt"))
    f.firewall = f.rhel and "firewalld" or (f.oracle_iptables and "iptables" or "ufw")
    f.root = f.uid == "0"
    f.containers = tonumber(f.containers) or 0
    f.listening = O.parse_ss(table.concat(ss, "\n"))
    cb(f)
  end)
end

function M.ssh_port(server)
  return tonumber(server.port) or 22
end

-- portas em que o sshd escuta de verdade. Com redirecionamento (NAT, Docker,
-- roteador) a porta "de fora" salva no servidor não é a de dentro: liberar só
-- ela no firewall trancaria a pessoa para fora.
-- (/run/sshd: sem ele o "sshd -T" falha no Ubuntu que sobe o SSH sob demanda)
local SSHD_PORTS = [[sudo install -d -m 0755 /run/sshd
SSHD_PORTS=$(sudo sshd -T 2>/dev/null | awk '/^port /{print $2}' | sort -u)]]

M.SSHD_PORTS = SSHD_PORTS

--- portas abertas para fora que o firewall fecharia ao ser ligado, fora as de
--- `ports` (números) → { {port, proto, proc} }. O que o Docker publica fica de
--- fora: ele passa por cima do ufw.
function M.closing_ports(listening, ports)
  -- respostas de DHCP e mDNS: o próprio ufw já libera
  local out, seen = {}, { ["udp68"] = true, ["udp546"] = true, ["udp5353"] = true }
  for _, p in ipairs(ports) do
    seen["tcp" .. p] = true
  end
  for _, e in ipairs(listening) do
    local key = e.proto .. e.port
    if e.exp ~= "local" and not seen[key] and e.proc ~= "sshd" and e.proc ~= "docker-proxy" and e.port > 0 then
      seen[key] = true
      out[#out + 1] = { port = e.port, proto = e.proto, proc = e.proc }
    end
  end
  table.sort(out, function(a, b)
    return a.port < b.port
  end)
  return out
end

--- Script de firewall conforme o sistema (ufw, firewalld ou iptables da Oracle)
--- `ports`: números (tcp) ou "51820/udp"
function M.firewall_script(f, ports)
  local function split(p)
    local n, proto = tostring(p):match("^(%d+)/?(%a*)$")
    return tonumber(n), proto ~= "" and proto or "tcp"
  end
  local lines =
    { "set -e", SUDO, "# portas do SSH lidas do próprio sshd (além da porta usada para entrar)", SSHD_PORTS }
  if f.firewall == "firewalld" then
    vim.list_extend(lines, {
      "# Oracle Linux / RHEL / Fedora / Amazon Linux: firewalld",
      "command -v firewall-cmd >/dev/null || sudo dnf install -y firewalld",
      "sudo systemctl enable --now firewalld",
    })
    for _, p in ipairs(ports) do
      lines[#lines + 1] = ("sudo firewall-cmd --permanent --add-port=%d/%s"):format(split(p))
    end
    lines[#lines + 1] = 'for p in $SSHD_PORTS; do sudo firewall-cmd --permanent --add-port="$p"/tcp; done'
    lines[#lines + 1] = "sudo firewall-cmd --reload && sudo firewall-cmd --list-ports"
  elseif f.firewall == "iptables" then
    vim.list_extend(lines, {
      "# Ubuntu da Oracle Cloud: já vem com iptables (netfilter-persistent) bloqueando tudo",
      "# menos o SSH. Trocar por ufw costuma conflitar; aqui só liberamos as portas.",
    })
    for _, p in ipairs(ports) do
      local n, proto = split(p)
      local rule = ("-p %s --dport %d -m conntrack --ctstate NEW -j ACCEPT"):format(proto, n)
      lines[#lines + 1] = ("sudo iptables -C INPUT %s 2>/dev/null || sudo iptables -I INPUT 1 %s"):format(rule, rule)
    end
    lines[#lines + 1] =
      'for p in $SSHD_PORTS; do sudo iptables -C INPUT -p tcp --dport "$p" -m conntrack --ctstate NEW -j ACCEPT 2>/dev/null || sudo iptables -I INPUT 1 -p tcp --dport "$p" -m conntrack --ctstate NEW -j ACCEPT; done'
    vim.list_extend(lines, { "sudo netfilter-persistent save", "sudo iptables -S INPUT" })
  else
    vim.list_extend(lines, {
      "# ufw: bloqueia entrada por padrão e libera só as portas escolhidas",
      "command -v ufw >/dev/null || { sudo apt-get update && sudo DEBIAN_FRONTEND=noninteractive apt-get install -y --no-remove ufw; }",
      "sudo ufw default deny incoming",
      "sudo ufw default allow outgoing",
    })
    for _, p in ipairs(ports) do
      lines[#lines + 1] = ("sudo ufw allow %d/%s"):format(split(p))
    end
    lines[#lines + 1] = 'for p in $SSHD_PORTS; do sudo ufw allow "$p"/tcp; done'
    vim.list_extend(lines, { "sudo ufw --force enable", "sudo ufw status verbose" })
  end
  return table.concat(lines, "\n")
end

function M.user_script(f, name)
  local script = table.concat({
    "set -e",
    "U=" .. sh(name),
    "# grupo de administradores: sudo (Debian/Ubuntu) ou wheel (Oracle Linux/RHEL)",
    "G=sudo; getent group sudo >/dev/null || G=wheel",
    'if id "$U" >/dev/null 2>&1; then echo "usuário $U já existe"; else sudo useradd -m -s /bin/bash "$U"; fi',
    'sudo usermod -aG "$G" "$U"',
    "# sudo sem senha (o login é só por chave, então não há senha para digitar)",
    'echo "$U ALL=(ALL) NOPASSWD:ALL" | sudo tee /etc/sudoers.d/90-"$U" >/dev/null',
    'sudo chmod 440 /etc/sudoers.d/90-"$U"',
    'sudo visudo -cf /etc/sudoers.d/90-"$U"',
    "# mesmas chaves SSH que você usa agora, somadas às que o usuário já tiver",
    'H=$(getent passwd "$U" | cut -d: -f6)',
    'sudo install -d -m 700 -o "$U" -g "$U" "$H/.ssh"',
    'F="$H/.ssh/authorized_keys"; sudo touch "$F"',
    "# sem quebra de linha no fim, a chave nova grudaria na anterior e nenhuma das duas valeria",
    'if [ -n "$(sudo tail -c1 "$F")" ]; then echo | sudo tee -a "$F" >/dev/null; fi',
    "if [ -f ~/.ssh/authorized_keys ]; then",
    '  while IFS= read -r k <&3 || [ -n "$k" ]; do',
    '    [ -n "$k" ] || continue',
    '    sudo grep -qxF -- "$k" "$F" || printf "%s\\n" "$k" | sudo tee -a "$F" >/dev/null',
    "  done 3< ~/.ssh/authorized_keys",
    'else echo "AVISO: ~/.ssh/authorized_keys não existe para o usuário atual: nenhuma chave copiada"; fi',
    'sudo chown "$U:$U" "$H/.ssh/authorized_keys"',
    'sudo chmod 600 "$H/.ssh/authorized_keys"',
    'echo "pronto: $U (grupo $G)"',
  }, "\n")
  -- como root não precisa (e às vezes nem existe) sudo: vira um "sudo" que só
  -- executa o comando (tirar a palavra do texto quebraria "getent group sudo")
  return f.root and ('sudo() { "$@"; }\n' .. script) or script
end

M.harden_script = [[
set -e
]] .. SUDO .. [[

CONF="PasswordAuthentication no
KbdInteractiveAuthentication no
ChallengeResponseAuthentication no
PermitRootLogin no
PubkeyAuthentication yes"
M=/etc/ssh/sshd_config
D=/etc/ssh/sshd_config.d/00-endurecer.conf
# "Missing privilege separation directory": /run/sshd só existe com o serviço
# rodando (Ubuntu 22.10+ sobe o SSH sob demanda pelo ssh.socket)
sudo install -d -m 0755 /run/sshd
sudo sshd -t || { echo "ERRO: a configuração atual do SSH já tem erro (acima). Nada foi mudado."; exit 1; }
# qualquer falha até o "sshd -t" final desfaz tudo: com um arquivo ruim gravado,
# o SSH não subiria no próximo reinício do servidor
desfazer() { :; }
trap 'rc=$?; if [ "$rc" != 0 ]; then desfazer; echo "ERRO: o sshd recusou a configuração; a anterior foi restaurada e o SSH não foi recarregado."; fi; exit $rc' EXIT
if grep -qE '^\s*Include\s+/etc/ssh/sshd_config.d/' "$M"; then
  if [ -f "$D" ]; then
    sudo cp -p "$D" "$D.anterior"
    desfazer() { sudo mv -f "$D.anterior" "$D"; }
  else
    desfazer() { sudo rm -f "$D"; }
  fi
  # "00-" vem antes dos arquivos da imagem (ex: 60-cloudimg-settings.conf): vale a 1ª ocorrência
  echo "$CONF" | sudo tee "$D" >/dev/null
elif sudo grep -q "^# endurecido pelo neovim" "$M"; then
  echo "já estava endurecido: $M não muda (a cópia do original continua intacta)"
else
  B="$M.bak-neovim"
  if [ -e "$B" ]; then B="$B-$(date +%Y%m%d-%H%M%S)"; fi # nunca por cima de uma cópia
  sudo cp -p "$M" "$B"
  desfazer() { sudo cp -p "$B" "$M"; }
  { echo "# endurecido pelo neovim (backup: $(basename "$B"))"; echo "$CONF"; sudo cat "$B"; } | sudo tee "$M" >/dev/null
fi
sudo sshd -t
trap - EXIT
sudo rm -f "$D.anterior"
sudo systemctl reload ssh 2>/dev/null || sudo systemctl reload sshd
echo "SSH: só chave, sem root e sem senha"
]]

function M.fail2ban_script(f, port)
  -- Fedora e Amazon Linux não usam o EPEL (o pacote nem existe lá)
  local epel = (f.id == "fedora" or f.id == "amzn") and ""
    or 'sudo dnf install -y "oracle-epel-release-el$(rpm -E %rhel)" 2>/dev/null || sudo dnf install -y epel-release\n'
  local install = f.pm == "dnf"
      and epel .. "sudo dnf install -y fail2ban || { echo 'ERRO: este sistema não tem o pacote fail2ban. Sem ele, o passo 2 (SSH só com chave) já barra tentativas de senha.'; exit 1; }"
    or "sudo apt-get update && sudo DEBIAN_FRONTEND=noninteractive apt-get install -y --no-remove fail2ban"
  return table.concat({
    "set -e",
    SUDO,
    install,
    "# bloqueia por 1h quem errar o login SSH 5 vezes em 10 minutos",
    "# (nas portas em que o sshd escuta de verdade; " .. port .. " se não der para ler)",
    SSHD_PORTS,
    ('P=$(echo $SSHD_PORTS | tr " " ","); P=${P:-%d}'):format(port),
    "J=/etc/fail2ban/jail.local",
    "REGRAS=$(printf '%s\\n' '[DEFAULT]' 'bantime = 1h' 'findtime = 10m' 'maxretry = 5' 'backend = systemd' '' '[sshd]' 'enabled = true')",
    "# jail.local que não é o deste script (as mesmas linhas, fora a porta) é seu: não muda",
    'if [ ! -s "$J" ] || [ "$(sudo grep -v "^port = " "$J")" = "$REGRAS" ]; then',
    '  printf "%s\\nport = %s\\n" "$REGRAS" "$P" | sudo tee "$J" >/dev/null',
    "elif sudo grep -qE '^[[:space:]]*\\[sshd\\]' \"$J\"; then",
    '  echo "$J já existe e cuida do SSH: mantido como está"',
    "else",
    '  echo "$J já existe: mantido; a regra do SSH vai em jail.d/neovim.local"',
    "  sudo mkdir -p /etc/fail2ban/jail.d",
    '  printf "%s\\n" "[sshd]" "enabled = true" "port = $P" "backend = systemd" "maxretry = 5" "findtime = 10m" "bantime = 1h" | sudo tee /etc/fail2ban/jail.d/neovim.local >/dev/null',
    "fi",
    "sudo systemctl enable --now fail2ban",
    "sudo systemctl restart fail2ban",
    "# logo após reiniciar o socket ainda não existe: espera ficar pronto (até 15 s)",
    "for _ in $(seq 30); do sudo fail2ban-client ping >/dev/null 2>&1 && break; sleep 0.5; done",
    "sudo fail2ban-client status sshd",
  }, "\n")
end

--- restart = pode reiniciar o Docker mesmo com containers rodando
function M.docker_script(f, restart)
  local install
  if f.id == "amzn" then
    install = table.concat({
      "# Amazon Linux: o Docker vem do repositório dela; o Compose, do GitHub do Docker",
      "sudo dnf install -y docker rsync",
      "sudo mkdir -p /usr/local/lib/docker/cli-plugins",
      'sudo curl -fsSL "https://github.com/docker/compose/releases/latest/download/docker-compose-linux-$(uname -m)" -o /usr/local/lib/docker/cli-plugins/docker-compose',
      "sudo chmod 755 /usr/local/lib/docker/cli-plugins/docker-compose",
    }, "\n")
  elseif f.id == "fedora" then
    install = table.concat({
      "sudo dnf install -y rsync curl",
      "sudo curl -fsSL https://download.docker.com/linux/fedora/docker-ce.repo -o /etc/yum.repos.d/docker-ce.repo",
      "sudo dnf install -y docker-ce docker-ce-cli containerd.io docker-compose-plugin",
    }, "\n")
  elseif f.pm == "dnf" then
    install = table.concat({
      "sudo dnf install -y dnf-plugins-core rsync",
      "sudo dnf config-manager --add-repo https://download.docker.com/linux/centos/docker-ce.repo",
      "sudo dnf install -y docker-ce docker-ce-cli containerd.io docker-compose-plugin",
    }, "\n")
  else
    install = table.concat({
      "sudo apt-get update && sudo DEBIAN_FRONTEND=noninteractive apt-get install -y --no-remove ca-certificates curl rsync",
      "# script oficial do Docker (Ubuntu/Debian, x86 e ARM)",
      "curl -fsSL https://get.docker.com | sudo sh",
    }, "\n")
  end
  return table.concat({
    "set -e",
    SUDO,
    "# já instalado: não reinstala (atualizar o Docker reinicia os containers)",
    "if sudo docker compose version >/dev/null 2>&1; then",
    '  echo "Docker já instalado"',
    "  command -v rsync >/dev/null || "
      .. (f.pm == "dnf" and "sudo dnf install -y rsync" or "sudo apt-get install -y --no-remove rsync"),
    "else",
    install,
    "fi",
    "# logs dos containers limitados (disco pequeno no free tier)",
    "sudo mkdir -p /etc/docker",
    "sudo systemctl enable --now docker",
    "if [ -s /etc/docker/daemon.json ]; then",
    '  echo "/etc/docker/daemon.json já existe: mantido como está"',
    "else",
    [[  echo '{ "log-driver": "json-file", "log-opts": { "max-size": "10m", "max-file": "3" } }' | sudo tee /etc/docker/daemon.json >/dev/null]],
    restart and "  sudo systemctl restart docker"
      or '  if [ -z "$(sudo docker ps -q)" ]; then sudo systemctl restart docker; else echo "limite dos logs gravado: vale quando o Docker reiniciar"; fi',
    "fi",
    '[ "$(id -u)" = 0 ] || sudo usermod -aG docker "$(id -un)"',
    "mkdir -p ~/stack ~/apps",
    "sudo docker compose version",
    'echo "Docker pronto (o grupo docker vale a partir do próximo login SSH)"',
  }, "\n")
end

--- SSH também na 443: redes de escola/empresa/Wi-Fi público costumam deixar
--- sair só 80/443. A porta atual continua; o firewall libera a 443.
function M.ssh443_script(f)
  local fw = {
    ufw = "grep -qs '^ENABLED=yes' /etc/ufw/ufw.conf && sudo ufw allow 443/tcp || true",
    firewalld = "sudo firewall-cmd --permanent --add-port=443/tcp && sudo firewall-cmd --reload",
    iptables = "sudo iptables -C INPUT -p tcp --dport 443 -m conntrack --ctstate NEW -j ACCEPT 2>/dev/null"
      .. " || sudo iptables -I INPUT 1 -p tcp --dport 443 -m conntrack --ctstate NEW -j ACCEPT;"
      .. " sudo netfilter-persistent save",
  }
  return table.concat({
    "set -e",
    SUDO,
    "D=/etc/ssh/sshd_config.d/01-porta-443.conf",
    "sudo install -d -m 0755 /run/sshd",
    'sudo sshd -t || { echo "ERRO: a configuração atual do SSH já tem erro (acima). Nada foi mudado."; exit 1; }',
    "# recusou: volta o que era (com um arquivo ruim gravado o SSH não subiria no próximo reinício)",
    'tinha=; if sudo test -e "$D"; then tinha=1; sudo cp -p "$D" "$D.anterior"; fi',
    "voltar() {",
    '  if [ -n "$tinha" ]; then sudo mv -f "$D.anterior" "$D"; else sudo rm -f "$D"; fi',
    '  echo "ERRO: o SSH não aceitou a porta 443; a configuração anterior foi restaurada."',
    "}",
    "trap voltar EXIT",
    "# as portas atuais continuam: sem nenhuma linha Port, o padrão (22) precisa ser escrito",
    "# junto, senão o sshd passaria a escutar SÓ na 443",
    "if sudo grep -qsE '^[[:space:]]*Port[[:space:]]' /etc/ssh/sshd_config /etc/ssh/sshd_config.d/*.conf; then",
    "  printf 'Port 443\n' | sudo tee /etc/ssh/sshd_config.d/01-porta-443.conf >/dev/null",
    "else",
    "  printf 'Port 22\nPort 443\n' | sudo tee /etc/ssh/sshd_config.d/01-porta-443.conf >/dev/null",
    "fi",
    "sudo sshd -t",
    "# Ubuntu recente: o ssh.socket escuta as portas (lidas do sshd_config no daemon-reload)",
    "if systemctl is-active --quiet ssh.socket; then",
    "  sudo systemctl daemon-reload && sudo systemctl restart ssh.socket",
    "else",
    "  sudo systemctl reload ssh 2>/dev/null || sudo systemctl reload sshd",
    "fi",
    "trap - EXIT",
    "# firewall: libera a 443",
    fw[f.firewall] or fw.ufw,
    "for _ in $(seq 20); do ss -tlnH | grep -q ':443 ' && break; sleep 0.5; done",
    "ss -tlnH | grep -q ':443 ' || { echo 'ERRO: o SSH não ficou escutando na 443'; exit 1; }",
    "echo \"SSH escutando em: $(sudo sshd -T | awk '/^port /{print $2}' | tr '\\n' ' ')\"",
  }, "\n")
end

--- a 443 já é (ou será, no próximo Aplicar) do proxy com HTTPS deste servidor?
function M.proxy_wants_443(server_name)
  local Stack = require("custom.servidores.publicar.containers_do_servidor")
  return Comum.stack_of(server_name).proxy and #Stack.proxied_sites(Comum.deploys_of(server_name)) > 0 or false
end

--- Troca o usuário salvo do servidor (servers.json)
local function set_server_user(server, user)
  if server.from_ssh_config then
    return notify(
      ("Este servidor vem do ~/.ssh/config: troque 'User %s' lá (Host %s)"):format(user, server.name),
      vim.log.levels.WARN
    )
  end
  local data = Dados.load()
  for _, s in ipairs(data.servers) do
    if s.name == server.name then
      s.user = user
    end
  end
  Dados.save(data)
  server.user = user
  notify(("%s agora entra como %s"):format(server.name, user))
end

--- Menu "Preparar servidor": cada passo mostra ✓ quando já está feito
function M.prepare(server)
  Comum.with_server(server, function(srv)
    notify("Verificando " .. srv.name .. "...")
    M.facts(srv, function(f)
      local again = function()
        M.prepare(srv)
      end
      local mark = function(done)
        return done and "✓ " or "  "
      end
      local fw_done = f.ufw_active or f.firewalld_active or (f.firewall == "iptables")
      local steps = {
        {
          mark(not f.root and f.sudo == "ok") .. "1. Usuário com sudo + chave SSH (entrar sem ser root)",
          function()
            input("Nome do novo usuário: ", vim.env.USER or "deploy", function(name)
              if not name:match("^[a-z_][a-z0-9_-]*$") then
                return notify("Nome inválido (use letras minúsculas, números, - e _)", vim.log.levels.ERROR)
              end
              Exec.confirm_run(srv, "Criar usuário " .. name, M.user_script(f, name), function(code)
                if code ~= 0 then
                  return Exec.finished("Criar usuário")(code)
                end
                -- testa o login como o novo usuário antes de sugerir a troca
                local test = vim.tbl_extend("force", srv, { user = name, alias = nil })
                Ssh.run(test, "sudo -n true && echo ok", function(ok)
                  if not ok then
                    return notify(
                      "Usuário criado, mas o login como " .. name .. " falhou — confira antes de endurecer o SSH",
                      vim.log.levels.WARN
                    )
                  end
                  ask_yes(
                    ("Login como %s funcionou. Usar %s neste servidor daqui para frente?"):format(name, name),
                    function()
                      set_server_user(srv, name)
                      again()
                    end
                  )
                end)
              end)
            end)
          end,
        },
        {
          mark(f.ssh_hardened) .. "2. Endurecer SSH (sem senha e sem login de root)",
          function()
            if f.root or f.sudo ~= "ok" then
              return Exec.explain("Antes de endurecer o SSH", {
                "# Faça o passo 1 primeiro",
                "",
                "Este passo desliga o login de **root** e por **senha**.",
                "Hoje você entra como `"
                  .. (f.user or "?")
                  .. "`"
                  .. (f.root and " (root)" or " sem sudo sem senha")
                  .. ",",
                "então ficaria **trancado para fora** do servidor.",
                "",
                "1. Rode o passo 1 (cria um usuário com sudo e copia a sua chave).",
                "2. Aceite usar esse usuário neste servidor.",
                "3. Volte aqui.",
              })
            end
            Exec.confirm_run(srv, "Endurecer SSH", M.harden_script, function(code)
              Exec.finished("Endurecer SSH")(code)
              -- confirma que ainda dá para entrar (conexão nova)
              Ssh.run(srv, "true", function(ok)
                notify(
                  ok and "Nova conexão SSH testada: ok"
                    or "ATENÇÃO: nova conexão SSH falhou — não feche o terminal aberto e reverta /etc/ssh/sshd_config.d/00-endurecer.conf",
                  ok and vim.log.levels.INFO or vim.log.levels.ERROR
                )
                again()
              end)
            end, { "Mantém esta conexão aberta; no fim testa uma conexão nova automaticamente." })
          end,
        },
        {
          mark(fw_done) .. "3. Firewall (" .. f.firewall .. "): só SSH" .. " e, se quiser, 80/443",
          function()
            vim.ui.select({ "SSH + 80/443 (sites)", "Só SSH" }, { prompt = "Portas abertas" }, function(choice)
              if not choice then
                return
              end
              local ports = { M.ssh_port(srv) }
              if choice:find("80") then
                vim.list_extend(ports, { 80, 443 })
              end
              local note = { "Portas: " .. table.concat(ports, ", ") }
              if f.oci then
                note[#note + 1] =
                  "Oracle Cloud: libere também na Security List (menu do servidor → Oracle Cloud: abrir portas)."
              end
              local function run()
                Exec.confirm_run(srv, "Firewall", M.firewall_script(f, ports), Exec.finished("Firewall", again), note)
              end
              -- já ligado (ou iptables da Oracle, que já bloqueia): nada fecha agora
              local closing = fw_done and {} or M.closing_ports(f.listening, ports)
              if #closing == 0 then
                return run()
              end
              local items = vim.tbl_map(function(e)
                return {
                  texto = ("%d/%s%s"):format(e.port, e.proto, e.proc and (" · " .. e.proc) or ""),
                  marcado = false,
                  porta = ("%d/%s"):format(e.port, e.proto),
                }
              end, closing)
              ui.marcar(
                items,
                "Portas em uso que o firewall vai fechar para fora",
                { sim = "continua aberta", nao = "FECHA" },
                function()
                  local fechadas = {}
                  for _, it in ipairs(items) do
                    if it.marcado then
                      ports[#ports + 1] = it.porta
                    else
                      fechadas[#fechadas + 1] = it.texto
                    end
                  end
                  note[1] = "Portas: " .. table.concat(ports, ", ")
                  if #fechadas > 0 then
                    note[#note + 1] = "Em uso hoje e que FECHAM para fora: " .. table.concat(fechadas, ", ")
                  end
                  run()
                end
              )
            end)
          end,
        },
        {
          mark(f.f2b_active) .. "4. fail2ban (bloqueia tentativas de senha no SSH)",
          function()
            Exec.confirm_run(srv, "fail2ban", M.fail2ban_script(f, M.ssh_port(srv)), Exec.finished("fail2ban", again))
          end,
        },
        {
          mark(f.compose) .. "5. Docker + Compose (tudo o mais roda em containers)",
          function()
            local function run(restart)
              Exec.confirm_run(
                srv,
                "Docker",
                M.docker_script(f, restart),
                Exec.finished("Docker", again),
                f.containers > 0
                    and not f.compose
                    and {
                      "O Docker está sem o Compose: instalar pode atualizar o Docker e reiniciar os containers.",
                    }
                  or nil
              )
            end
            if f.containers == 0 or (f.daemon_json and f.compose) then
              return run(false)
            end
            select(
              {
                { false, "Não reiniciar agora (o limite dos logs vale no próximo reinício)" },
                { true, "Reiniciar o Docker agora" },
              },
              ("Há %d container(s) rodando: reiniciar o Docker os para por alguns segundos"):format(f.containers),
              function(x)
                return x[2]
              end,
              function(x)
                run(x[1])
              end
            )
          end,
        },
      }
      steps[#steps + 1] = {
        mark(f.ssh443) .. "6. SSH também na porta 443 (entrar de redes de escola/empresa)",
        function()
          if f.ssh443 then
            return notify("O SSH já escuta na 443: da escola, use a porta 443 (Corrigir IP/porta/usuário)")
          elseif f.p443_busy or M.proxy_wants_443(srv.name) then
            return Exec.explain("Porta 443 ocupada", {
              "# A 443 já é usada por um site (HTTPS)",
              "",
              "O SSH e o site não podem usar a mesma porta.",
              "",
              "- Se a rede bloqueia o SSH, use a **internet do celular** neste PC.",
              "- Ou peça ao servidor outra porta que a rede libere (algumas liberam a 80).",
            })
          end
          local note = { "A porta atual do SSH continua funcionando; a 443 é uma entrada a mais." }
          if f.oci then
            note[#note + 1] = "Oracle Cloud: libere a 443 também na Security List (passo abaixo)."
          end
          Exec.confirm_run(srv, "SSH na porta 443", M.ssh443_script(f), function(code)
            Exec.finished("SSH na porta 443")(code)
            if code ~= 0 then
              return again()
            end
            Ssh.run(vim.tbl_extend("force", srv, { port = 443 }), "true", function(ok)
              notify(
                ok and "Entrou pela 443: em redes que bloqueiam o SSH, use a porta 443 (Corrigir IP/porta/usuário)"
                  or "O servidor escuta na 443, mas daqui não entrou por ela (firewall do provedor? Oracle: Security List)",
                ok and vim.log.levels.INFO or vim.log.levels.WARN
              )
              again()
            end)
          end, note)
        end,
      }
      if f.oci then
        steps[#steps + 1] = {
          "   Oracle Cloud: abrir portas na Security List",
          function()
            require("custom.servidores.publicar.oracle_cloud").oci_ports(srv)
          end,
        }
      end
      steps[#steps + 1] = {
        "   Stack de containers (bancos de dados, proxy/HTTPS)",
        function()
          require("custom.servidores.publicar.containers_do_servidor").stack_menu(srv)
        end,
      }
      local title = ("%s · %s %s %s · usuário %s%s"):format(
        srv.name,
        f.id or "?",
        f.ver or "",
        f.arch or "",
        f.user or "?",
        f.oci and " · Oracle Cloud" or ""
      )
      select(steps, title, function(s)
        return s[1]
      end, function(s)
        s[2]()
      end)
    end)
  end)
end

---------------------------------------------------------------

return M
