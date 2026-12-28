------------------------------------------------------------------
-- PUBLICAR · 1) PREPARAR SERVIDOR (no host, uma vez): usuário com sudo +
-- chave, SSH sem senha/root, firewall (ufw), fail2ban e Docker.
------------------------------------------------------------------
local M = {}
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
sudo -n sudo -n sshd -T 2>/dev/null | grep -qx "port 443" && echo "ssh443=1"
sudo -n ss -tlnpH "sport = :443" 2>/dev/null | grep -v sshd | grep -q . && echo "p443_busy=1"
docker compose version >/dev/null 2>&1 && echo "compose=1"
curl -s -m 2 -o /dev/null -w "%{http_code}" -H "Authorization: Bearer Oracle" http://169.254.169.254/opc/v2/instance/ 2>/dev/null | grep -q 200 && echo "oci=1"
getent passwd | awk -F: '$3>=1000 && $3<65000 {print "human="$1}'
true
]]

--- Coleta informações do servidor (SO, sudo, firewall, docker...) → cb(facts)
function M.facts(server, cb)
  Ssh.run(server, facts_script, function(ok, out, err)
    if not ok and out == "" then
      return notify("Sem acesso ao servidor:\n" .. err, vim.log.levels.ERROR)
    end
    local f = { humans = {} }
    for line in out:gmatch("[^\n]+") do
      local k, v = line:match("^([%w_]+)=(.*)$")
      if k == "human" then
        f.humans[#f.humans + 1] = v
      elseif k then
        f[k] = v
      end
    end
    local like = (f.id or "") .. " " .. (f.like or "")
    f.rhel = like:find("rhel") or like:find("fedora") or like:find("centos") or f.id == "ol"
    f.pm = f.has_dnf and f.rhel and "dnf" or (f.has_apt_get and "apt" or (f.has_dnf and "dnf" or "apt"))
    f.firewall = (f.has_firewall_cmd and f.rhel) and "firewalld" or (f.oracle_iptables and "iptables" or "ufw")
    f.root = f.uid == "0"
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

--- Script de firewall conforme o sistema (ufw, firewalld ou iptables da Oracle)
local function firewall_script(f, ports)
  local lines = { "set -e", "# portas do SSH lidas do próprio sshd (além da porta usada para entrar)", SSHD_PORTS }
  if f.firewall == "firewalld" then
    vim.list_extend(lines, {
      "# Oracle Linux / RHEL: firewalld",
      "sudo systemctl enable --now firewalld",
    })
    for _, p in ipairs(ports) do
      lines[#lines + 1] = ("sudo firewall-cmd --permanent --add-port=%d/tcp"):format(p)
    end
    lines[#lines + 1] = 'for p in $SSHD_PORTS; do sudo firewall-cmd --permanent --add-port="$p"/tcp; done'
    lines[#lines + 1] = "sudo firewall-cmd --reload && sudo firewall-cmd --list-ports"
  elseif f.firewall == "iptables" then
    vim.list_extend(lines, {
      "# Ubuntu da Oracle Cloud: já vem com iptables (netfilter-persistent) bloqueando tudo",
      "# menos o SSH. Trocar por ufw costuma conflitar; aqui só liberamos as portas.",
    })
    for _, p in ipairs(ports) do
      lines[#lines + 1] = ("sudo iptables -C INPUT -p tcp --dport %d -m conntrack --ctstate NEW -j ACCEPT 2>/dev/null || sudo iptables -I INPUT 1 -p tcp --dport %d -m conntrack --ctstate NEW -j ACCEPT"):format(
        p,
        p
      )
    end
    lines[#lines + 1] =
      'for p in $SSHD_PORTS; do sudo iptables -C INPUT -p tcp --dport "$p" -m conntrack --ctstate NEW -j ACCEPT 2>/dev/null || sudo iptables -I INPUT 1 -p tcp --dport "$p" -m conntrack --ctstate NEW -j ACCEPT; done'
    vim.list_extend(lines, { "sudo netfilter-persistent save", "sudo iptables -S INPUT" })
  else
    vim.list_extend(lines, {
      "# ufw: bloqueia entrada por padrão e libera só as portas escolhidas",
      "command -v ufw >/dev/null || { sudo apt-get update && sudo DEBIAN_FRONTEND=noninteractive apt-get install -y ufw; }",
      "sudo ufw default deny incoming",
      "sudo ufw default allow outgoing",
    })
    for _, p in ipairs(ports) do
      lines[#lines + 1] = ("sudo ufw allow %d/tcp"):format(p)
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
    "# mesmas chaves SSH que você usa agora",
    'H=$(getent passwd "$U" | cut -d: -f6)',
    'sudo install -d -m 700 -o "$U" -g "$U" "$H/.ssh"',
    'cat ~/.ssh/authorized_keys | sudo tee "$H/.ssh/authorized_keys" >/dev/null',
    'sudo chown "$U:$U" "$H/.ssh/authorized_keys"',
    'sudo chmod 600 "$H/.ssh/authorized_keys"',
    'echo "pronto: $U (grupo $G)"',
  }, "\n")
  -- como root não precisa (e às vezes nem existe) sudo: vira um "sudo" que só
  -- executa o comando (tirar a palavra do texto quebraria "getent group sudo")
  return f.root and ('sudo() { "$@"; }\n' .. script) or script
end

local harden_script = [[
set -e
CONF="PasswordAuthentication no
KbdInteractiveAuthentication no
ChallengeResponseAuthentication no
PermitRootLogin no
PubkeyAuthentication yes"
if grep -qE '^\s*Include\s+/etc/ssh/sshd_config.d/' /etc/ssh/sshd_config; then
  # "00-" vem antes dos arquivos da imagem (ex: 60-cloudimg-settings.conf): vale a 1ª ocorrência
  echo "$CONF" | sudo tee /etc/ssh/sshd_config.d/00-endurecer.conf >/dev/null
else
  sudo cp /etc/ssh/sshd_config /etc/ssh/sshd_config.bak-neovim
  { echo "# endurecido pelo neovim (backup: sshd_config.bak-neovim)"; echo "$CONF"; cat /etc/ssh/sshd_config.bak-neovim; } | sudo tee /etc/ssh/sshd_config >/dev/null
fi
# "Missing privilege separation directory": /run/sshd só existe com o serviço
# rodando (Ubuntu 22.10+ sobe o SSH sob demanda pelo ssh.socket)
sudo install -d -m 0755 /run/sshd
sudo sshd -t
sudo systemctl reload ssh 2>/dev/null || sudo systemctl reload sshd
echo "SSH: só chave, sem root e sem senha"
]]

local function fail2ban_script(f, port)
  local install = f.pm == "dnf"
      and 'sudo dnf install -y "oracle-epel-release-el$(rpm -E %rhel)" 2>/dev/null || sudo dnf install -y epel-release\nsudo dnf install -y fail2ban'
    or "sudo apt-get update && sudo DEBIAN_FRONTEND=noninteractive apt-get install -y fail2ban"
  return table.concat({
    "set -e",
    install,
    "# bloqueia por 1h quem errar o login SSH 5 vezes em 10 minutos",
    "# (nas portas em que o sshd escuta de verdade; " .. port .. " se não der para ler)",
    SSHD_PORTS,
    ('P=$(echo $SSHD_PORTS | tr " " ","); P=${P:-%d}'):format(port),
    "sudo tee /etc/fail2ban/jail.local >/dev/null <<EOF",
    "[DEFAULT]",
    "bantime = 1h",
    "findtime = 10m",
    "maxretry = 5",
    "backend = systemd",
    "",
    "[sshd]",
    "enabled = true",
    "port = $P",
    "EOF",
    "sudo systemctl enable --now fail2ban",
    "sudo systemctl restart fail2ban",
    "# logo após reiniciar o socket ainda não existe: espera ficar pronto (até 15 s)",
    "for _ in $(seq 30); do sudo fail2ban-client ping >/dev/null 2>&1 && break; sleep 0.5; done",
    "sudo fail2ban-client status sshd",
  }, "\n")
end

local function docker_script(f)
  local install
  if f.pm == "dnf" then
    install = table.concat({
      "sudo dnf install -y dnf-plugins-core rsync",
      "sudo dnf config-manager --add-repo https://download.docker.com/linux/centos/docker-ce.repo",
      "sudo dnf install -y docker-ce docker-ce-cli containerd.io docker-compose-plugin",
    }, "\n")
  else
    install = table.concat({
      "sudo apt-get update && sudo DEBIAN_FRONTEND=noninteractive apt-get install -y ca-certificates curl rsync",
      "# script oficial do Docker (Ubuntu/Debian, x86 e ARM)",
      "curl -fsSL https://get.docker.com | sudo sh",
    }, "\n")
  end
  return table.concat({
    "set -e",
    install,
    "# logs dos containers limitados (disco pequeno no free tier)",
    "sudo mkdir -p /etc/docker",
    [[echo '{ "log-driver": "json-file", "log-opts": { "max-size": "10m", "max-file": "3" } }' | sudo tee /etc/docker/daemon.json >/dev/null]],
    "sudo systemctl enable --now docker",
    "sudo systemctl restart docker",
    '[ "$(id -u)" = 0 ] || sudo usermod -aG docker "$(id -un)"',
    "mkdir -p ~/stack ~/apps",
    "sudo docker compose version",
    'echo "Docker pronto (o grupo docker vale a partir do próximo login SSH)"',
  }, "\n")
end

--- SSH também na 443: redes de escola/empresa/Wi-Fi público costumam deixar
--- sair só 80/443. A porta atual continua; o firewall libera a 443.
local function ssh443_script(f)
  local fw = {
    ufw = "grep -qs '^ENABLED=yes' /etc/ufw/ufw.conf && sudo ufw allow 443/tcp || true",
    firewalld = "sudo firewall-cmd --permanent --add-port=443/tcp && sudo firewall-cmd --reload",
    iptables = "sudo iptables -C INPUT -p tcp --dport 443 -m conntrack --ctstate NEW -j ACCEPT 2>/dev/null"
      .. " || sudo iptables -I INPUT 1 -p tcp --dport 443 -m conntrack --ctstate NEW -j ACCEPT;"
      .. " sudo netfilter-persistent save",
  }
  return table.concat({
    "set -e",
    "# as portas atuais continuam: sem nenhuma linha Port, o padrão (22) precisa ser escrito",
    "# junto, senão o sshd passaria a escutar SÓ na 443",
    "if sudo grep -qsE '^[[:space:]]*Port[[:space:]]' /etc/ssh/sshd_config /etc/ssh/sshd_config.d/*.conf; then",
    "  printf 'Port 443\n' | sudo tee /etc/ssh/sshd_config.d/01-porta-443.conf >/dev/null",
    "else",
    "  printf 'Port 22\nPort 443\n' | sudo tee /etc/ssh/sshd_config.d/01-porta-443.conf >/dev/null",
    "fi",
    "sudo install -d -m 0755 /run/sshd",
    "sudo sshd -t",
    "# Ubuntu recente: o ssh.socket escuta as portas (lidas do sshd_config no daemon-reload)",
    "if systemctl is-active --quiet ssh.socket; then",
    "  sudo systemctl daemon-reload && sudo systemctl restart ssh.socket",
    "else",
    "  sudo systemctl reload ssh 2>/dev/null || sudo systemctl reload sshd",
    "fi",
    "# firewall: libera a 443",
    fw[f.firewall] or fw.ufw,
    "for _ in $(seq 20); do ss -tlnH | grep -q ':443 ' && break; sleep 0.5; done",
    "ss -tlnH | grep -q ':443 ' || { echo 'ERRO: o SSH não ficou escutando na 443'; exit 1; }",
    "echo \"SSH escutando em: $(sudo sshd -T | awk '/^port /{print $2}' | tr '\\n' ' ')\"",
  }, "\n")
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
            Exec.confirm_run(srv, "Endurecer SSH", harden_script, function(code)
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
              Exec.confirm_run(srv, "Firewall", firewall_script(f, ports), Exec.finished("Firewall", again), note)
            end)
          end,
        },
        {
          mark(f.f2b_active) .. "4. fail2ban (bloqueia tentativas de senha no SSH)",
          function()
            Exec.confirm_run(srv, "fail2ban", fail2ban_script(f, M.ssh_port(srv)), Exec.finished("fail2ban", again))
          end,
        },
        {
          mark(f.compose) .. "5. Docker + Compose (tudo o mais roda em containers)",
          function()
            Exec.confirm_run(srv, "Docker", docker_script(f), Exec.finished("Docker", again))
          end,
        },
      }
      steps[#steps + 1] = {
        mark(f.ssh443) .. "6. SSH também na porta 443 (entrar de redes de escola/empresa)",
        function()
          if f.ssh443 then
            return notify("O SSH já escuta na 443: da escola, use a porta 443 (Corrigir IP/porta/usuário)")
          elseif f.p443_busy then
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
          Exec.confirm_run(srv, "SSH na porta 443", ssh443_script(f), function(code)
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
