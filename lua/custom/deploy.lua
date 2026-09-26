------------------------------------------------------------------
-- DEPLOY: preparar servidor, stack de containers, publicar e fazer deploy,
-- criar VPS na Oracle Cloud. Usa lua/custom/servers.lua (SSH, lista de
-- servidores, servers.json fora do git).
--
-- Ideia geral:
--   * No servidor fica só o essencial: usuário com sudo + chave, SSH sem
--     senha/root, firewall, fail2ban e Docker.
--   * Todo o resto roda em containers (Docker Compose em ~/stack):
--     Postgres, Redis, proxy com HTTPS (Caddy ou Nginx+certbot), Cloudflare
--     Tunnel e as suas aplicações (código em ~/apps/<nome>).
--   * Bancos e apps só escutam em 127.0.0.1 (o Docker ignora o ufw quando
--     publica portas; assim nada vaza para a internet sem querer). Só o proxy
--     (80/443) fica exposto; o proxy usa a rede do host e alcança 127.0.0.1.
--   * Todo script aparece numa PRÉVIA editável antes de rodar (<CR> executa).
--
-- servers.json ganha:
--   "deploys": [{ "name": "api", "server": "vps", "dir": "/home/eu/api", "mode": "docker",
--                 "port": 3000, "publish": { "mode": "sslip", "domain": "api.1-2-3-4.sslip.io" } }]
--   "stacks":  [{ "server": "vps", "proxy": "caddy", "email": "", "postgres": true, "redis": false,
--                 "cloudflared": false }]
-- Senhas (Postgres/Redis) e o token do Cloudflare ficam só no servidor, em ~/stack/.env.
------------------------------------------------------------------
local S = require("custom.servers")
local M = {}
local api = vim.api

local function notify(msg, level)
  vim.notify(msg, level or vim.log.levels.INFO, { title = "Deploy" })
end

local O = require("custom.os") -- Linux / macOS / Windows

--- aspas POSIX para o que roda no SERVIDOR (sempre bash, qualquer que seja o seu PC)
local function sh(s)
  return "'" .. tostring(s):gsub("'", [['\'']]) .. "'"
end

local function where(server)
  return server and (" · " .. server.name) or ""
end

--- pergunta sim/não (vim.ui.select, com o snacks fica igual aos outros menus)
local function ask_yes(prompt, cb, default_no)
  local opts = default_no and { "Não", "Sim" } or { "Sim", "Não" }
  vim.ui.select(opts, { prompt = prompt }, function(choice)
    if choice == "Sim" then
      cb()
    end
  end)
end

local function input(prompt, default, cb)
  vim.ui.input({ prompt = prompt, default = default }, function(v)
    if v ~= nil then
      cb(vim.trim(v))
    end
  end)
end

local function select(items, prompt, format, cb)
  vim.ui.select(items, { prompt = prompt, format_item = format }, function(item)
    if item then
      cb(item)
    end
  end)
end

---------------------------------------------------------------
-- Janelas: prévia editável e explicação
---------------------------------------------------------------
local function float(title, lines, ft, footer)
  local buf = api.nvim_create_buf(false, true)
  api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].filetype = ft
  vim.bo[buf].bufhidden = "wipe"
  local width = math.min(math.max(70, math.floor(vim.o.columns * 0.75)), vim.o.columns - 4)
  local height = math.min(math.max(10, #lines + 1), vim.o.lines - 6)
  local win = api.nvim_open_win(buf, true, {
    relative = "editor",
    width = width,
    height = height,
    row = math.floor((vim.o.lines - height) / 2) - 1,
    col = math.floor((vim.o.columns - width) / 2),
    border = "rounded",
    title = " " .. title .. " ",
    title_pos = "center",
    footer = footer,
    footer_pos = "center",
    style = "minimal",
  })
  vim.wo[win].wrap = true
  vim.wo[win].cursorline = true
  local function close()
    if api.nvim_win_is_valid(win) then
      api.nvim_win_close(win, true)
    end
  end
  vim.keymap.set("n", "q", close, { buffer = buf, nowait = true })
  vim.keymap.set("n", "<Esc>", close, { buffer = buf, nowait = true })
  return buf, close
end

--- Mostra `script` antes de rodar. O texto pode ser editado; <CR> executa o
--- que estiver no buffer, q cancela.
---@param opts {title:string, script:string, run:fun(script:string), note?:string[]}
function M.preview(opts)
  local lines = {}
  for _, l in ipairs(opts.note or {}) do
    lines[#lines + 1] = "# " .. l -- "#" é comentário no bash e no PowerShell
  end
  if #lines > 0 then
    lines[#lines + 1] = ""
  end
  vim.list_extend(lines, vim.split(opts.script, "\n"))
  local buf, close = float(opts.title, lines, opts.ft or "sh", " <CR> executar · q cancelar · dá para editar antes ")
  vim.keymap.set("n", "<CR>", function()
    local text = table.concat(api.nvim_buf_get_lines(buf, 0, -1, false), "\n")
    close()
    opts.run(text)
  end, { buffer = buf, nowait = true })
end

--- Texto explicativo (markdown), para o que precisa ser feito no painel/site
function M.explain(title, lines)
  float(title, lines, "markdown", " q fecha ")
end

---------------------------------------------------------------
-- Execução: terminal com aviso ao terminar
---------------------------------------------------------------
--- comando remoto que roda `script` (qualquer tamanho/aspas) num arquivo temporário
function M.remote_cmd(script)
  return ('f=$(mktemp) && echo %s | base64 -d > "$f" && bash "$f"; rc=$?; rm -f "$f"; exit $rc'):format(
    vim.base64.encode(script)
  )
end

--- Abre um terminal com `cmd` (lista) e chama on_exit(código) ao terminar
function M.terminal(cmd, title, on_exit)
  local buf
  if _G.Snacks and Snacks.terminal then
    local t = Snacks.terminal.open(
      cmd,
      { auto_close = false, win = { position = "float", width = 0.9, height = 0.85, title = " " .. title .. " " } }
    )
    buf = t and t.buf
  else
    vim.cmd.tabnew()
    vim.fn.jobstart(cmd, { term = true })
    buf = api.nvim_get_current_buf()
    vim.cmd.startinsert()
  end
  if buf and on_exit then
    api.nvim_create_autocmd("TermClose", {
      buffer = buf,
      once = true,
      callback = function()
        local code = vim.v.event.status
        vim.schedule(function()
          on_exit(code)
        end)
      end,
    })
  end
end

--- Roda um script no servidor (bash, via ssh) ou local (server=nil) num terminal.
--- Local: bash/sh no Linux/macOS, PowerShell no Windows (admin = janela elevada).
function M.run_script(server, script, title, on_exit, admin)
  local cmd = server and vim.list_extend(S.ssh_base(server, { tty = true }), { M.remote_cmd(script) })
    or O.script_cmd(script, admin)
  M.terminal(cmd, title .. where(server), on_exit)
end

--- Prévia → terminal → on_exit(código). opts.admin: local no Windows como administrador
function M.confirm_run(server, title, script, on_exit, note, opts)
  opts = opts or {}
  M.preview({
    title = title .. where(server),
    script = script,
    note = note,
    ft = (not server and O.is_win) and "ps1" or "sh",
    run = function(s)
      M.run_script(server, s, title, on_exit, opts.admin)
    end,
  })
end

local function finished(title, after)
  return function(code)
    if code == 0 then
      notify(title .. ": concluído")
    else
      notify(title .. (": terminou com erro (código %d) — veja o terminal"):format(code), vim.log.levels.WARN)
    end
    if after then
      after(code == 0)
    end
  end
end

---------------------------------------------------------------
-- Dados (servers.json)
---------------------------------------------------------------
local function stack_of(name)
  for _, st in ipairs(S.load().stacks) do
    if st.server == name then
      return st
    end
  end
  return { server = name, proxy = nil, email = "", postgres = false, redis = false, cloudflared = false }
end

local function save_stack(st)
  local data = S.load()
  data.stacks = vim.tbl_filter(function(x)
    return x.server ~= st.server
  end, data.stacks)
  data.stacks[#data.stacks + 1] = st
  S.save(data)
end

local function deploys_of(server_name)
  return vim.tbl_filter(function(d)
    return d.server == server_name
  end, S.load().deploys)
end

local function save_deploy(d)
  local data = S.load()
  data.deploys = vim.tbl_filter(function(x)
    return not (x.name == d.name and x.server == d.server)
  end, data.deploys)
  data.deploys[#data.deploys + 1] = d
  S.save(data)
end

local function remove_deploy(d)
  local data = S.load()
  data.deploys = vim.tbl_filter(function(x)
    return not (x.name == d.name and x.server == d.server)
  end, data.deploys)
  S.save(data)
end

--- servidor escolhido (ou já passado)
local function with_server(server, cb)
  if server then
    return cb(server)
  end
  S.pick_server(cb)
end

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
sudo -n ufw status 2>/dev/null | grep -q "Status: active" && echo "ufw_active=1"
systemctl is-active --quiet firewalld 2>/dev/null && echo "firewalld_active=1"
systemctl is-active --quiet fail2ban 2>/dev/null && echo "f2b_active=1"
[ -f /etc/ssh/sshd_config.d/00-endurecer.conf ] && echo "ssh_hardened=1"
grep -q "^# endurecido pelo neovim" /etc/ssh/sshd_config 2>/dev/null && echo "ssh_hardened=1"
docker compose version >/dev/null 2>&1 && echo "compose=1"
sudo -n docker compose version >/dev/null 2>&1 && echo "compose=1"
curl -s -m 2 -o /dev/null -w "%{http_code}" -H "Authorization: Bearer Oracle" http://169.254.169.254/opc/v2/instance/ 2>/dev/null | grep -q 200 && echo "oci=1"
getent passwd | awk -F: '$3>=1000 && $3<65000 {print "human="$1}'
true
]]

--- Coleta informações do servidor (SO, sudo, firewall, docker...) → cb(facts)
function M.facts(server, cb)
  S.run(server, facts_script, function(ok, out, err)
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

local function ssh_port(server)
  return tonumber(server.port) or 22
end

--- Script de firewall conforme o sistema (ufw, firewalld ou iptables da Oracle)
local function firewall_script(f, ports)
  local lines = { "set -e" }
  if f.firewall == "firewalld" then
    vim.list_extend(lines, {
      "# Oracle Linux / RHEL: firewalld",
      "sudo systemctl enable --now firewalld",
    })
    for _, p in ipairs(ports) do
      lines[#lines + 1] = ("sudo firewall-cmd --permanent --add-port=%d/tcp"):format(p)
    end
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
    vim.list_extend(lines, { "sudo netfilter-persistent save", "sudo iptables -S INPUT" })
  else
    vim.list_extend(lines, {
      "# ufw: bloqueia entrada por padrão e libera só as portas escolhidas",
      "command -v ufw >/dev/null || { sudo apt-get update && sudo apt-get install -y ufw; }",
      "sudo ufw default deny incoming",
      "sudo ufw default allow outgoing",
    })
    for _, p in ipairs(ports) do
      lines[#lines + 1] = ("sudo ufw allow %d/tcp"):format(p)
    end
    vim.list_extend(lines, { "sudo ufw --force enable", "sudo ufw status verbose" })
  end
  return table.concat(lines, "\n")
end

local function user_script(f, name)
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
    or "sudo apt-get update && sudo apt-get install -y fail2ban"
  return table.concat({
    "set -e",
    install,
    "# bloqueia por 1h quem errar o login SSH 5 vezes em 10 minutos",
    "sudo tee /etc/fail2ban/jail.local >/dev/null <<'EOF'",
    "[DEFAULT]",
    "bantime = 1h",
    "findtime = 10m",
    "maxretry = 5",
    "backend = systemd",
    "",
    "[sshd]",
    "enabled = true",
    "port = " .. port,
    "EOF",
    "sudo systemctl enable --now fail2ban",
    "sudo systemctl restart fail2ban",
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
      "sudo apt-get update && sudo apt-get install -y ca-certificates curl rsync",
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

--- Troca o usuário salvo do servidor (servers.json)
local function set_server_user(server, user)
  if server.from_ssh_config then
    return notify(
      ("Este servidor vem do ~/.ssh/config: troque 'User %s' lá (Host %s)"):format(user, server.name),
      vim.log.levels.WARN
    )
  end
  local data = S.load()
  for _, s in ipairs(data.servers) do
    if s.name == server.name then
      s.user = user
    end
  end
  S.save(data)
  server.user = user
  notify(("%s agora entra como %s"):format(server.name, user))
end

--- Menu "Preparar servidor": cada passo mostra ✓ quando já está feito
function M.prepare(server)
  with_server(server, function(srv)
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
              M.confirm_run(srv, "Criar usuário " .. name, user_script(f, name), function(code)
                if code ~= 0 then
                  return finished("Criar usuário")(code)
                end
                -- testa o login como o novo usuário antes de sugerir a troca
                local test = vim.tbl_extend("force", srv, { user = name, alias = nil })
                S.run(test, "sudo -n true && echo ok", function(ok)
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
              return M.explain("Antes de endurecer o SSH", {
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
            M.confirm_run(srv, "Endurecer SSH", harden_script, function(code)
              finished("Endurecer SSH")(code)
              -- confirma que ainda dá para entrar (conexão nova)
              S.run(srv, "true", function(ok)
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
              local ports = { ssh_port(srv) }
              if choice:find("80") then
                vim.list_extend(ports, { 80, 443 })
              end
              local note = { "Portas: " .. table.concat(ports, ", ") }
              if f.oci then
                note[#note + 1] =
                  "Oracle Cloud: libere também na Security List (menu do servidor → Oracle Cloud: abrir portas)."
              end
              M.confirm_run(srv, "Firewall", firewall_script(f, ports), finished("Firewall", again), note)
            end)
          end,
        },
        {
          mark(f.f2b_active) .. "4. fail2ban (bloqueia tentativas de senha no SSH)",
          function()
            M.confirm_run(srv, "fail2ban", fail2ban_script(f, ssh_port(srv)), finished("fail2ban", again))
          end,
        },
        {
          mark(f.compose) .. "5. Docker + Compose (tudo o mais roda em containers)",
          function()
            M.confirm_run(srv, "Docker", docker_script(f), finished("Docker", again))
          end,
        },
      }
      if f.oci then
        steps[#steps + 1] = {
          "   Oracle Cloud: abrir portas na Security List",
          function()
            M.oci_ports(srv)
          end,
        }
      end
      steps[#steps + 1] = {
        "   Stack de containers (Postgres, Redis, proxy/HTTPS)",
        function()
          M.stack_menu(srv)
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
-- 2) STACK DE CONTAINERS (~/stack/compose.yaml)
---------------------------------------------------------------
--- endereço público de um deploy (para mostrar/abrir)
function M.url(d, server)
  local p = d.publish or {}
  if p.mode == "dominio" or p.mode == "sslip" then
    return "https://" .. p.domain
  elseif p.mode == "ip" then
    return ("http://%s:%d"):format(server and server.host or "IP", p.public_port or d.port)
  elseif p.mode == "cloudflare" then
    return p.domain and ("https://" .. p.domain) or "(o hostname que você definir no painel da Cloudflare)"
  end
  return ("privado: túnel SSH para 127.0.0.1:%d (<leader>kt)"):format(d.port)
end

--- sites publicados pelo proxy: { domain, port }
local function proxied_sites(apps)
  local sites = {}
  for _, d in ipairs(apps) do
    local p = d.publish or {}
    if (p.mode == "dominio" or p.mode == "sslip") and p.domain then
      sites[#sites + 1] = { domain = p.domain, port = d.port }
    end
  end
  return sites
end

--- Gera os arquivos do stack de um servidor → { [caminho relativo a ~/stack] = conteúdo }
function M.stack_files(st, apps)
  local files, services, volumes = {}, {}, {}
  local function svc(text)
    services[#services + 1] = text
  end

  if st.postgres then
    svc([[
  postgres:
    image: postgres:16-alpine
    restart: unless-stopped
    environment:
      POSTGRES_USER: app
      POSTGRES_PASSWORD: ${POSTGRES_PASSWORD}
      POSTGRES_DB: app
    volumes:
      - pg:/var/lib/postgresql/data
    ports:
      - "127.0.0.1:5432:5432"   # só local/túnel SSH, nunca exposto]])
    volumes[#volumes + 1] = "  pg:"
  end
  if st.redis then
    svc([[
  redis:
    image: redis:7-alpine
    restart: unless-stopped
    command: redis-server --appendonly yes --requirepass ${REDIS_PASSWORD}
    volumes:
      - redis:/data
    ports:
      - "127.0.0.1:6379:6379"]])
    volumes[#volumes + 1] = "  redis:"
  end

  local sites = proxied_sites(apps)
  if st.proxy == "caddy" then
    svc([[
  caddy:
    image: caddy:2-alpine
    restart: unless-stopped
    network_mode: host        # escuta 80/443 do servidor e alcança 127.0.0.1:<porta>
    volumes:
      - ./Caddyfile:/etc/caddy/Caddyfile:ro
      - caddy_data:/data
      - caddy_config:/config]])
    vim.list_extend(volumes, { "  caddy_data:", "  caddy_config:" })
    local cf = { "# Gerado pelo Neovim (deploy.lua): cada site = domínio → porta local da app" }
    if st.email and st.email ~= "" then
      vim.list_extend(cf, { "{", "\temail " .. st.email, "}", "" })
    end
    for _, s in ipairs(sites) do
      vim.list_extend(
        cf,
        { s.domain .. " {", "\tencode gzip zstd", ("\treverse_proxy 127.0.0.1:%d"):format(s.port), "}", "" }
      )
    end
    if #sites == 0 then
      cf[#cf + 1] = "# (nenhum site publicado ainda)"
    end
    files["Caddyfile"] = table.concat(cf, "\n")
  elseif st.proxy == "nginx" then
    svc(
      [[
  nginx:
    image: nginx:alpine
    restart: unless-stopped
    network_mode: host
    volumes:
      - ./nginx:/etc/nginx/conf.d:ro
      - ./certbot/www:/var/www/certbot:ro
      - ./certbot/conf:/etc/letsencrypt:ro
    # recarrega a cada 6h para pegar certificados renovados
    command: /bin/sh -c 'while :; do sleep 6h & wait $${!}; nginx -s reload; done & nginx -g "daemon off;"'
  certbot:
    image: certbot/certbot
    restart: unless-stopped
    volumes:
      - ./certbot/www:/var/www/certbot
      - ./certbot/conf:/etc/letsencrypt
    entrypoint: /bin/sh -c 'trap exit TERM; while :; do certbot renew --webroot -w /var/www/certbot; sleep 12h & wait $${!}; done']]
    )
    local proxy_headers = table.concat({
      "        proxy_set_header Host $host;",
      "        proxy_set_header X-Real-IP $remote_addr;",
      "        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;",
      "        proxy_set_header X-Forwarded-Proto $scheme;",
      "        proxy_set_header Upgrade $http_upgrade;",
      '        proxy_set_header Connection "upgrade";',
    }, "\n")
    for _, s in ipairs(sites) do
      local acme = "    location /.well-known/acme-challenge/ { root /var/www/certbot; }"
      local pass = ("        proxy_pass http://127.0.0.1:%d;\n%s"):format(s.port, proxy_headers)
      files["nginx-src/" .. s.domain .. ".http.conf"] = table.concat({
        "# HTTP (antes do certificado): responde o desafio do Let's Encrypt e serve a app",
        "server {",
        "    listen 80;",
        "    server_name " .. s.domain .. ";",
        acme,
        "    location / {",
        pass,
        "    }",
        "}",
      }, "\n")
      files["nginx-src/" .. s.domain .. ".https.conf"] = table.concat({
        "server {",
        "    listen 80;",
        "    server_name " .. s.domain .. ";",
        acme,
        "    location / { return 301 https://$host$request_uri; }",
        "}",
        "",
        "server {",
        "    listen 443 ssl;",
        "    http2 on;",
        "    server_name " .. s.domain .. ";",
        ("    ssl_certificate /etc/letsencrypt/live/%s/fullchain.pem;"):format(s.domain),
        ("    ssl_certificate_key /etc/letsencrypt/live/%s/privkey.pem;"):format(s.domain),
        "    client_max_body_size 20m;",
        "    location / {",
        pass,
        "    }",
        "}",
      }, "\n")
    end
  end

  if st.cloudflared then
    svc([[
  cloudflared:
    image: cloudflare/cloudflared:latest
    restart: unless-stopped
    network_mode: host        # no painel: Service = http://localhost:<porta da app>
    command: tunnel --no-autoupdate run
    environment:
      TUNNEL_TOKEN: ${CF_TUNNEL_TOKEN}]])
  end

  for _, d in ipairs(apps) do
    if d.mode ~= "systemd" then
      local p = d.publish or {}
      local bind = p.mode == "ip" and ("0.0.0.0:%d"):format(p.public_port or d.port) or ("127.0.0.1:%d"):format(d.port)
      local env = { ('PORT: "%d"'):format(d.port) }
      if st.postgres then
        vim.list_extend(env, {
          "DATABASE_URL: postgresql://app:${POSTGRES_PASSWORD}@postgres:5432/app",
          "SPRING_DATASOURCE_URL: jdbc:postgresql://postgres:5432/app",
          "SPRING_DATASOURCE_USERNAME: app",
          "SPRING_DATASOURCE_PASSWORD: ${POSTGRES_PASSWORD}",
        })
      end
      if st.redis then
        env[#env + 1] = "REDIS_URL: redis://:${REDIS_PASSWORD}@redis:6379"
      end
      local deps = {}
      if st.postgres then
        deps[#deps + 1] = "postgres"
      end
      if st.redis then
        deps[#deps + 1] = "redis"
      end
      local block = {
        ("  %s:"):format(d.name),
        ("    build: ../apps/%s"):format(d.name),
        ("    image: %s:latest"):format(d.name),
        "    restart: unless-stopped",
        "    env_file: ../apps/" .. d.name .. "/.env   # variáveis de produção (fica só no servidor)",
        "    environment:",
        table.concat(
          vim.tbl_map(function(e)
            return "      " .. e
          end, env),
          "\n"
        ),
        "    ports:",
        ('      - "%s:%d"'):format(bind, d.port),
      }
      if #deps > 0 then
        block[#block + 1] = "    depends_on: [" .. table.concat(deps, ", ") .. "]"
      end
      svc(table.concat(block, "\n"))
    end
  end

  local compose = { "# Gerado pelo Neovim (lua/custom/deploy.lua). Senhas em .env (só no servidor)." }
  if #services == 0 then
    compose[#compose + 1] = "services: {}"
  else
    compose[#compose + 1] = "services:"
    compose[#compose + 1] = table.concat(services, "\n\n")
  end
  if #volumes > 0 then
    vim.list_extend(compose, { "", "volumes:" })
    vim.list_extend(compose, volumes)
  end
  files["compose.yaml"] = table.concat(compose, "\n")
  return files
end

--- Script que grava os arquivos em ~/stack e sobe tudo.
--- opts.build = app a (re)construir; opts.cf_token = token novo do Cloudflare
function M.stack_script(st, apps, opts)
  opts = opts or {}
  local files = M.stack_files(st, apps)
  local names = vim.tbl_keys(files)
  table.sort(names)
  local out = {
    "set -e",
    "command -v sudo >/dev/null || sudo() { \"$@\"; } # root sem sudo instalado",
    "mkdir -p ~/stack ~/apps && cd ~/stack",
    'DC="docker compose"; docker info >/dev/null 2>&1 || DC="sudo docker compose"',
    "",
    "# senhas geradas no servidor na 1ª vez (nunca saem de lá)",
    "touch .env && chmod 600 .env",
    "rnd() { head -c 24 /dev/urandom | od -An -tx1 | tr -d ' \\n'; }",
    "grep -q '^POSTGRES_PASSWORD=' .env || echo \"POSTGRES_PASSWORD=$(rnd)\" >> .env",
    "grep -q '^REDIS_PASSWORD=' .env || echo \"REDIS_PASSWORD=$(rnd)\" >> .env",
  }
  if opts.cf_token then
    vim.list_extend(out, {
      "sed -i '/^CF_TUNNEL_TOKEN=/d' .env",
      "echo " .. sh("CF_TUNNEL_TOKEN=" .. opts.cf_token) .. " >> .env",
    })
  end
  out[#out + 1] = ""
  if st.proxy == "nginx" then
    out[#out + 1] = "rm -rf nginx-src && mkdir -p nginx-src nginx certbot/www certbot/conf"
  end
  for _, name in ipairs(names) do
    local dir = name:match("^(.*)/")
    if dir then
      out[#out + 1] = "mkdir -p " .. dir
    end
    vim.list_extend(out, { ("cat > %s <<'NVIM_EOF'"):format(name), files[name], "NVIM_EOF", "" })
  end
  for _, d in ipairs(apps) do
    if d.mode ~= "systemd" then
      out[#out + 1] = ("mkdir -p ~/apps/%s && touch ~/apps/%s/.env"):format(d.name, d.name)
    end
  end

  -- portas do proxy no firewall do servidor
  local sites = proxied_sites(apps)
  local public = {}
  if st.proxy and #sites > 0 then
    vim.list_extend(public, { 80, 443 })
  end
  for _, d in ipairs(apps) do
    if (d.publish or {}).mode == "ip" then
      public[#public + 1] = d.publish.public_port or d.port
    end
  end
  if #public > 0 then
    vim.list_extend(out, {
      "",
      "# libera as portas públicas no firewall do servidor (ufw, firewalld ou iptables da Oracle)",
      "abrir() {",
      "  if command -v ufw >/dev/null && sudo ufw status | grep -q 'Status: active'; then sudo ufw allow \"$1/tcp\"",
      '  elif systemctl is-active --quiet firewalld; then sudo firewall-cmd -q --permanent --add-port="$1/tcp" && sudo firewall-cmd -q --reload',
      "  elif [ -f /etc/iptables/rules.v4 ]; then",
      '    sudo iptables -C INPUT -p tcp --dport "$1" -m conntrack --ctstate NEW -j ACCEPT 2>/dev/null || { sudo iptables -I INPUT 1 -p tcp --dport "$1" -m conntrack --ctstate NEW -j ACCEPT; sudo netfilter-persistent save; }',
      "  fi",
      "}",
    })
    for _, p in ipairs(public) do
      out[#out + 1] = "abrir " .. p
    end
  end

  out[#out + 1] = ""
  if st.proxy == "nginx" then
    local doms = vim.tbl_map(function(s)
      return s.domain
    end, sites)
    vim.list_extend(out, {
      "# Nginx: usa a config HTTPS só quando o certificado já existe",
      "rm -f nginx/*.conf",
      "for d in " .. table.concat(doms, " ") .. "; do",
      '  if [ -f "certbot/conf/live/$d/fullchain.pem" ]; then cp "nginx-src/$d.https.conf" "nginx/$d.conf"; else cp "nginx-src/$d.http.conf" "nginx/$d.conf"; fi',
      "done",
    })
  end
  -- "up -d --build <app>" subiria SÓ a app (e o proxy nunca seria criado no 1º
  -- deploy): constrói a app e sobe o stack inteiro. App cadastrada que ainda
  -- não recebeu o código (pasta sem Dockerfile) fica de fora, senão o build dela
  -- derrubaria o deploy das outras.
  if opts.build then
    out[#out + 1] = "$DC build " .. opts.build
  end
  vim.list_extend(out, {
    "SVCS=",
    "for s in $($DC config --services); do",
    '  if [ -d ~/apps/"$s" ] && [ ! -f ~/apps/"$s"/Dockerfile ]; then echo "aviso: $s ainda sem código em ~/apps/$s (faça o deploy dela)"; continue; fi',
    '  SVCS="$SVCS $s"',
    "done",
    "$DC up -d --remove-orphans $SVCS",
  })
  if st.proxy == "nginx" and #sites > 0 then
    vim.list_extend(out, {
      "for d in " .. table.concat(
        vim.tbl_map(function(s)
          return s.domain
        end, sites),
        " "
      ) .. "; do",
      '  if [ ! -f "certbot/conf/live/$d/fullchain.pem" ]; then',
      '    echo "certificado para $d..."',
      '    $DC run --rm --entrypoint certbot certbot certonly --webroot -w /var/www/certbot -d "$d" '
        .. ((st.email or "") ~= "" and ("--email " .. sh(st.email)) or "--register-unsafely-without-email")
        .. " --agree-tos --no-eff-email -n \\",
      '      && cp "nginx-src/$d.https.conf" "nginx/$d.conf"',
      "  fi",
      "done",
      "$DC exec -T nginx nginx -t && $DC exec -T nginx nginx -s reload",
    })
  elseif st.proxy == "caddy" then
    out[#out + 1] = "$DC exec -T caddy caddy reload --config /etc/caddy/Caddyfile 2>/dev/null || $DC restart caddy"
  end
  vim.list_extend(out, { "", "$DC ps" })
  if opts.check then
    vim.list_extend(out, M.check_lines(opts.check, st))
  end
  return table.concat(out, "\n")
end

--- porta em que a app responde DENTRO do servidor (127.0.0.1)
function M.local_port(d)
  local p = d.publish or {}
  if d.mode ~= "systemd" and p.mode == "ip" then
    return p.public_port or d.port -- o container é publicado nesta porta
  end
  return d.port
end

--- Fim do deploy: espera a app responder de verdade (até 60 s). Se não
--- responder, mostra os logs e sai com erro (o Neovim avisa "terminou com erro"
--- em vez de "No ar"). O proxy é conferido também, mas só como aviso (o
--- certificado HTTPS pode depender do DNS ainda propagar).
function M.check_lines(d, st)
  local port = M.local_port(d)
  local logs = d.mode == "systemd"
      and ('$([ "$(id -u)" = 0 ] || echo sudo) journalctl -u %s -n 40 --no-pager'):format(d.name)
    or ("$DC logs --tail 40 %s"):format(d.name)
  local out = {
    "",
    "# confere se a app respondeu de verdade (até 60 s)",
    -- só a porta aberta não basta: o docker-proxy aceita a conexão mesmo com a
    -- app ainda fora do ar. Vale uma resposta (qualquer código HTTP; 1/8 = a app
    -- responde, mas não fala HTTP). Sem curl no servidor: teste de porta do bash.
    "no_ar() {",
    "  if command -v curl >/dev/null; then",
    '    curl -s -o /dev/null -m 3 "http://127.0.0.1:$1/"; case $? in 0|1|8) return 0 ;; *) return 1 ;; esac',
    "  fi",
    '  (exec 3<>"/dev/tcp/127.0.0.1/$1") 2>/dev/null',
    "}",
    "i=0",
    "until no_ar " .. port .. "; do",
    "  i=$((i+1))",
    "  if [ $i -ge 30 ]; then",
    ('    echo; echo "ERRO: %s não respondeu em 127.0.0.1:%d depois de 60 s. Últimos logs:"'):format(d.name, port),
    "    " .. logs,
    ('    echo; echo "Confira: a app escuta na porta %d (variável PORT) e em 0.0.0.0, não só em localhost?"'):format(
      d.port
    ),
    "    exit 1",
    "  fi",
    "  sleep 2",
    "done",
    ('echo "OK: %s respondeu em 127.0.0.1:%d"'):format(d.name, port),
  }
  local p = d.publish or {}
  if st.proxy and (p.mode == "dominio" or p.mode == "sslip") and p.domain then
    vim.list_extend(out, {
      "if command -v curl >/dev/null; then",
      ('  if curl -s -o /dev/null -m 5 --resolve %s "http://%s/"; then echo "OK: proxy (%s) atende %s"'):format(
        sh(p.domain .. ":80:127.0.0.1"),
        p.domain,
        st.proxy,
        p.domain
      ),
      ('  else echo "AVISO: o proxy (%s) não respondeu para %s — veja: docker compose logs %s"; fi'):format(
        st.proxy,
        p.domain,
        st.proxy
      ),
      "fi",
    })
  end
  return out
end

--- aplica o stack do servidor (prévia → terminal)
function M.apply_stack(server, opts, after)
  local st = stack_of(server.name)
  M.confirm_run(server, "Aplicar stack", M.stack_script(st, deploys_of(server.name), opts), finished("Stack", after), {
    "Grava ~/stack (compose.yaml e configs do proxy) e sobe os containers.",
    "Senhas ficam em ~/stack/.env no servidor.",
  })
end

local function choose_proxy(st, cb)
  if st.proxy then
    return cb()
  end
  select(
    {
      { "caddy", "Caddy — HTTPS automático, config mínima (recomendado)" },
      { "nginx", "Nginx + certbot — o mais conhecido" },
    },
    "Proxy com HTTPS para este servidor",
    function(x)
      return x[2]
    end,
    function(x)
      st.proxy = x[1]
      input("E-mail para os avisos do Let's Encrypt (Enter = nenhum): ", st.email or "", function(email)
        st.email = email
        save_stack(st)
        cb()
      end)
    end
  )
end

local cf_explain = {
  "# Cloudflare Tunnel",
  "",
  "Publica sem abrir nenhuma porta no servidor (o túnel sai do servidor para a Cloudflare).",
  "Precisa de conta grátis na Cloudflare e de um domínio gerenciado por ela.",
  "",
  "1. https://one.dash.cloudflare.com → **Networks → Tunnels → Create a tunnel**",
  "2. Tipo **Cloudflared**, dê um nome e avance.",
  "3. Na tela de instalação, copie o **token** (o texto longo depois de `--token`).",
  "4. Cole o token quando o Neovim pedir (ele vai só para ~/stack/.env no servidor).",
  "5. Em **Public Hostname**: escolha o subdomínio e em *Service* use",
  "   `HTTP` → `localhost:<porta da app>` (o cloudflared usa a rede do servidor).",
}

--- Menu do stack de um servidor
function M.stack_menu(server)
  with_server(server, function(srv)
    local st = stack_of(srv.name)
    local on = function(b)
      return b and "[x] " or "[ ] "
    end
    local items = {
      {
        on(st.postgres) .. "Postgres 16 (127.0.0.1:5432, senha gerada no servidor)",
        function()
          st.postgres = not st.postgres
          save_stack(st)
          M.stack_menu(srv)
        end,
      },
      {
        on(st.redis) .. "Redis 7 (127.0.0.1:6379, com senha)",
        function()
          st.redis = not st.redis
          save_stack(st)
          M.stack_menu(srv)
        end,
      },
      {
        "Proxy/HTTPS: " .. (st.proxy or "nenhum") .. " (trocar)",
        function()
          st.proxy = nil
          select(
            { { "caddy", "Caddy (HTTPS automático)" }, { "nginx", "Nginx + certbot" }, { false, "Nenhum" } },
            "Proxy",
            function(x)
              return x[2]
            end,
            function(x)
              st.proxy = x[1] or nil
              save_stack(st)
              M.stack_menu(srv)
            end
          )
        end,
      },
      {
        "E-mail do Let's Encrypt: " .. ((st.email or "") ~= "" and st.email or "(nenhum)"),
        function()
          input("E-mail: ", st.email or "", function(v)
            st.email = v
            save_stack(st)
            M.stack_menu(srv)
          end)
        end,
      },
      {
        on(st.cloudflared) .. "Cloudflare Tunnel (publicar sem abrir portas)",
        function()
          if st.cloudflared then
            st.cloudflared = false
            save_stack(st)
            return M.stack_menu(srv)
          end
          M.explain("Cloudflare Tunnel", cf_explain)
          input("Token do túnel (Enter = cancelar): ", "", function(token)
            if token == "" then
              return
            end
            st.cloudflared = true
            save_stack(st)
            M.apply_stack(srv, { cf_token = token })
          end)
        end,
      },
      {
        "▶ Aplicar (gravar configs e subir os containers)",
        function()
          M.apply_stack(srv)
        end,
      },
      {
        "Status dos containers",
        function()
          M.run_script(
            srv,
            "cd ~/stack && { docker compose ps 2>/dev/null || sudo docker compose ps; }; echo; df -h / | tail -1",
            "docker compose ps"
          )
        end,
      },
      {
        "Logs ao vivo (todos)",
        function()
          M.run_script(
            srv,
            "cd ~/stack && { docker compose logs -f --tail 100 2>/dev/null || sudo docker compose logs -f --tail 100; }",
            "logs"
          )
        end,
      },
      {
        "Ver senhas (~/stack/.env)",
        function()
          M.run_script(srv, "cat ~/stack/.env; echo; read -rp 'Enter para fechar'", ".env")
        end,
      },
    }
    local apps = deploys_of(srv.name)
    for _, d in ipairs(apps) do
      items[#items + 1] = {
        ("  app %s → %s"):format(d.name, M.url(d, srv)),
        function()
          M.deploy_menu(d)
        end,
      }
    end
    select(items, "Stack · " .. srv.name, function(x)
      return x[1]
    end, function(x)
      x[2]()
    end)
  end)
end

---------------------------------------------------------------
-- 3) PUBLICAR / DEPLOY do projeto atual
---------------------------------------------------------------
local function project_root()
  local file = api.nvim_buf_get_name(0)
  local start = file ~= "" and file or vim.fn.getcwd()
  local found = vim.fs.root(
    start,
    { "package.json", "pom.xml", "build.gradle", "build.gradle.kts", "go.mod", "Cargo.toml", "Dockerfile", ".git" }
  )
  if found then
    return found
  end
  -- site só com index.html (sem .git nem Dockerfile): a pasta do arquivo aberto,
  -- não a pasta onde o Neovim foi aberto (que pode ser a home inteira)
  if file ~= "" and vim.uv.fs_stat(file) then
    return vim.fs.root(file, "index.html") or vim.fs.dirname(file)
  end
  return vim.fn.getcwd()
end
M._project_root = project_root -- para testes

local function project_kind(dir)
  local has = function(f)
    return vim.uv.fs_stat(dir .. "/" .. f) ~= nil
  end
  if has("package.json") then
    return "node", 3000
  elseif has("pom.xml") then
    return "maven", 8080
  elseif has("build.gradle") or has("build.gradle.kts") then
    return "gradle", 8080
  elseif has("go.mod") then
    return "go", 8080
  elseif has("index.html") then
    return "static", 8080 -- site estático (HTML/CSS/JS puro)
  end
  return nil, 8080
end
M._project_kind = project_kind -- para testes

local dockerfiles = {
  node = [[
# Node: instala, faz o build (se existir) e roda "npm start"
FROM node:22-alpine
WORKDIR /app
COPY package*.json ./
# npm ci exige package-lock.json; sem ele, npm install
RUN if [ -f package-lock.json ]; then npm ci; else npm install; fi
COPY . .
RUN npm run build --if-present
ENV NODE_ENV=production
EXPOSE %d
CMD ["npm", "start"]
]],
  maven = [[
# Java (Maven): build com JDK, roda com JRE
FROM maven:3.9-eclipse-temurin-21 AS build
WORKDIR /app
COPY pom.xml .
RUN mvn -q -B dependency:go-offline
COPY src ./src
RUN mvn -q -B package -DskipTests

FROM eclipse-temurin:21-jre
WORKDIR /app
COPY --from=build /app/target/*.jar app.jar
EXPOSE %d
ENTRYPOINT ["java", "-jar", "app.jar"]
]],
  gradle = [[
# Java (Gradle): build com JDK, roda com JRE
FROM gradle:8-jdk21 AS build
WORKDIR /app
COPY . .
RUN gradle -q bootJar -x test || gradle -q build -x test
RUN cp "$(find build/libs -name '*.jar' ! -name '*-plain.jar' | head -1)" app.jar

FROM eclipse-temurin:21-jre
WORKDIR /app
COPY --from=build /app/app.jar app.jar
EXPOSE %d
ENTRYPOINT ["java", "-jar", "app.jar"]
]],
  go = [[
# Go: binário estático numa imagem mínima
FROM golang:1.22-alpine AS build
WORKDIR /src
COPY go.* ./
RUN go mod download
COPY . .
RUN CGO_ENABLED=0 go build -o /app .

FROM alpine:3.20
COPY --from=build /app /app
EXPOSE %d
ENTRYPOINT ["/app"]
]],
  static = [[
# Site estático (HTML/CSS/JS): o Caddy serve a pasta na porta da app
FROM caddy:2-alpine
COPY . /srv
EXPOSE %d
CMD ["caddy", "file-server", "--root", "/srv", "--listen", ":%d"]
]],
}

local dockerignore = "node_modules\n.git\ntarget\nbuild\ndist\n.env\n*.log\n"

--- Garante um Dockerfile no projeto (oferece criar pelo tipo detectado)
local function ensure_dockerfile(d, cb)
  if vim.uv.fs_stat(d.dir .. "/Dockerfile") then
    return cb()
  end
  local kind = project_kind(d.dir)
  if not kind then
    notify(
      ("Sem Dockerfile em %s e o tipo de projeto não foi reconhecido (Node, Maven, Gradle, Go ou site com index.html). Crie um Dockerfile nessa pasta (há modelos em templates/docker)"):format(
        vim.fn.fnamemodify(d.dir, ":~")
      ),
      vim.log.levels.WARN
    )
    return
  end
  ask_yes(("O projeto não tem Dockerfile. Criar um para %s?"):format(kind), function()
    local f = assert(io.open(d.dir .. "/Dockerfile", "w"))
    -- a porta pode aparecer mais de uma vez (EXPOSE e --listen)
    f:write((dockerfiles[kind]:gsub("%%d", tostring(d.port))))
    f:close()
    if not vim.uv.fs_stat(d.dir .. "/.dockerignore") then
      local g = assert(io.open(d.dir .. "/.dockerignore", "w"))
      g:write(dockerignore)
      g:close()
    end
    notify("Dockerfile criado — revise antes do 1º deploy se precisar")
    cb()
  end)
end

--- Confere se o domínio já aponta para o servidor (DNS)
local function check_dns(domain, server, cb)
  vim.uv.getaddrinfo(domain, nil, { family = "inet" }, function(err, res)
    vim.schedule(function()
      local ips = {}
      for _, r in ipairs(res or {}) do
        ips[#ips + 1] = r.addr
      end
      if not err and vim.tbl_contains(ips, server.host) then
        return cb()
      end
      M.explain("DNS de " .. domain, {
        "# O domínio ainda não aponta para o servidor",
        "",
        ("Hoje `%s` resolve para: %s"):format(domain, #ips > 0 and table.concat(ips, ", ") or "nada"),
        "",
        "No painel onde o domínio está (Registro.br, Cloudflare, GoDaddy...), crie:",
        "",
        "| Tipo | Nome | Valor |",
        "|---|---|---|",
        ("| A | %s | %s |"):format(domain, server.host or "IP do servidor"),
        "",
        "Na Cloudflare, deixe a nuvem **cinza** (DNS only) na primeira vez, para o certificado sair.",
        "A propagação costuma levar de 1 a 30 minutos. O deploy pode seguir: o certificado",
        "é gerado assim que o DNS responder (Caddy tenta de novo sozinho; no Nginx, rode Aplicar de novo).",
      })
      cb()
    end)
  end)
end

--- "8080" → 8080 (nil se não for uma porta TCP válida a partir de `min`)
function M.valid_port(text, min)
  local n = tonumber(vim.trim(tostring(text or "")):match("^%d+$"))
  return n and n >= (min or 1) and n <= 65535 and n or nil
end

local function sslip(name, server)
  local ip = server.host or ""
  if not ip:match("^%d+%.%d+%.%d+%.%d+$") then
    return nil
  end
  return ("%s.%s.sslip.io"):format(name, ip:gsub("%.", "-"))
end

--- Pergunta como publicar → cb(publish)
local function choose_publish(d, server, cb)
  local st = stack_of(server.name)
  select(
    {
      { "dominio", "Domínio próprio + HTTPS (ex: api.meusite.com.br)" },
      { "sslip", "Sem domínio, com HTTPS grátis (nome.IP.sslip.io)" },
      { "cloudflare", "Cloudflare Tunnel (sem abrir portas no servidor)" },
      { "ip", "IP:porta do servidor (http://IP:porta, sem HTTPS — teste rápido)" },
      { "privado", "Privado (só por túnel SSH, <leader>kt)" },
    },
    "Como publicar " .. d.name .. "?",
    function(x)
      return x[2]
    end,
    function(x)
      local mode = x[1]
      if mode == "dominio" then
        input("Domínio: ", (d.publish or {}).domain or "", function(domain)
          if domain == "" then
            return
          end
          choose_proxy(st, function()
            check_dns(domain, server, function()
              cb({ mode = mode, domain = domain })
            end)
          end)
        end)
      elseif mode == "sslip" then
        local domain = sslip(d.name, server)
        if not domain then
          return notify(
            "sslip.io precisa do IP do servidor no campo host (hoje: " .. tostring(server.host) .. ")",
            vim.log.levels.ERROR
          )
        end
        choose_proxy(st, function()
          cb({ mode = mode, domain = domain })
        end)
      elseif mode == "cloudflare" then
        local done = function()
          input("Hostname que você vai criar no painel (opcional, só para mostrar): ", "", function(h)
            cb({ mode = mode, domain = h ~= "" and h or nil })
          end)
        end
        if st.cloudflared then
          return done()
        end
        M.explain("Cloudflare Tunnel", cf_explain)
        input("Token do túnel (Enter = cancelar): ", "", function(token)
          if token == "" then
            return
          end
          st.cloudflared = true
          save_stack(st)
          M._cf_token = token -- vai no próximo deploy/aplicar
          done()
        end)
      elseif mode == "ip" and d.mode == "systemd" then
        -- sem container não há mapeamento de porta: a pública é a da própria app
        notify(
          ("Publicado em %d, a porta da app (ela precisa escutar em 0.0.0.0, não só em 127.0.0.1)"):format(d.port)
        )
        cb({ mode = mode, public_port = d.port })
      elseif mode == "ip" then
        input("Porta pública: ", tostring((d.publish or {}).public_port or d.port), function(p)
          local port, why = M.valid_port(p, 1), nil
          if not port then
            why = "Porta inválida: " .. p .. " (use um número de 1 a 65535)"
          elseif port == ssh_port(server) then
            why = ("A porta %d é a do SSH deste servidor: escolha outra"):format(port)
          elseif (port == 80 or port == 443) and st.proxy and #proxied_sites(deploys_of(server.name)) > 0 then
            why = ("A porta %d já é do proxy (%s) deste servidor: escolha outra"):format(port, st.proxy)
          else
            for _, x in ipairs(deploys_of(server.name)) do
              local xp = x.publish or {}
              if x.name ~= d.name and xp.mode == "ip" and (xp.public_port or x.port) == port then
                why = ("A porta %d já é usada por %s neste servidor: escolha outra"):format(port, x.name)
              end
            end
          end
          if why then
            return notify(why, vim.log.levels.ERROR)
          end
          cb({ mode = mode, public_port = port })
        end)
      else
        cb({ mode = mode })
      end
    end
  )
end

local EXCLUDES = { ".git", "node_modules", "target", "build", "dist", ".env", ".venv", "__pycache__", ".cache" }

--- Envia o projeto para ~/apps/<nome> no servidor → cb(ok, erro).
--- Com rsync (Linux/macOS): só o que mudou. Sem rsync (Windows): tar | ssh,
--- apagando antes o que não existe mais (menos o .env de produção).
function M.upload(d, server, cb)
  local dest = "apps/" .. d.name
  local function fail(msg)
    cb(false, msg)
  end
  S.run(server, "mkdir -p " .. dest, function(ok, _, err)
    if not ok then
      return fail(err)
    end
    if O.has("rsync") and not O.is_win then
      -- BatchMode: sem pedir senha/confirmação escondido em segundo plano
      -- (sem chave, falha na hora com a mensagem do ssh)
      local base = S.ssh_base(server, { batch = true })
      local target = table.remove(base)
      table.remove(base, 1)
      local e = "ssh" .. (#base > 0 and (" " .. table.concat(vim.tbl_map(sh, base), " ")) or "")
      local args = { "rsync", "-az", "--delete" }
      for _, x in ipairs(EXCLUDES) do
        vim.list_extend(args, { "--exclude", x })
      end
      vim.list_extend(args, { "-e", e, d.dir .. "/", ("%s:%s/"):format(target, dest) })
      return vim.system(
        args,
        { text = true },
        vim.schedule_wrap(function(res)
          cb(res.code == 0, res.stderr)
        end)
      )
    end
    -- tar | ssh: o tar.exe já vem no Windows 10+; aqui o "cano" é feito em Lua
    local remote = ("cd %s && find . -mindepth 1 -maxdepth 1 ! -name .env -exec rm -rf {} + && tar -xzf -"):format(dest)
    local ssh = vim.system(
      vim.list_extend(S.ssh_base(server, { batch = true }), { remote }),
      { stdin = true },
      vim.schedule_wrap(function(res)
        cb(res.code == 0, res.stderr)
      end)
    )
    local args = { "tar", "-czf", "-" }
    for _, x in ipairs(EXCLUDES) do
      args[#args + 1] = "--exclude=" .. x
    end
    vim.list_extend(args, { "-C", d.dir, "." })
    local ok_tar = pcall(vim.system, args, {
      stdout = function(_, data)
        if data then
          ssh:write(data)
        else
          ssh:write(nil) -- fim do arquivo
        end
      end,
    }, function(res)
      if res.code ~= 0 then
        pcall(ssh.kill, ssh, 15)
      end
    end)
    if not ok_tar then
      pcall(ssh.kill, ssh, 15)
      fail("tar não encontrado neste PC")
    end
  end)
end

local function systemd_script(d)
  local exec = (d.exec or ""):gsub("'", [['"'"']])
  -- o heredoc abaixo não tem aspas (precisa expandir $N/$D/$U): escapa $, ` e \
  -- do comando para ele chegar intacto (ex: --port $PORT); % é especial no systemd
  exec = exec:gsub("[\\$`]", "\\%0"):gsub("%%", "%%%%")
  return table.concat({
    "set -e",
    "command -v sudo >/dev/null || sudo() { \"$@\"; } # root sem sudo instalado",
    ("N=%s; D=$HOME/apps/%s; U=$(id -un)"):format(d.name, d.name),
    'touch "$D/.env"',
    "sudo tee /etc/systemd/system/$N.service >/dev/null <<EOF",
    "[Unit]",
    "Description=$N (deploy pelo Neovim)",
    "After=network-online.target",
    "",
    "[Service]",
    "User=$U",
    "WorkingDirectory=$D",
    "EnvironmentFile=-$D/.env",
    ("Environment=PORT=%d"):format(d.port),
    ("ExecStart=/bin/sh -c '%s'"):format(exec),
    "Restart=always",
    "RestartSec=3",
    "",
    "[Install]",
    "WantedBy=multi-user.target",
    "EOF",
    "sudo systemctl daemon-reload",
    "sudo systemctl enable $N >/dev/null",
    "sudo systemctl restart $N",
    "sleep 2; systemctl --no-pager status $N | head -n 12",
  }, "\n")
end

--- Dica quando o servidor responde por dentro, mas o endereço público não
--- (curl: 60 = certificado inválido, 6 = DNS, 7/28 = porta fechada ou filtrada)
function M.public_hint(d, server, curl_rc)
  local p = d.publish or {}
  if p.mode == "ip" then
    if S.is_private(server.host) then
      return ("%s é IP de rede local: só abre nesta rede (para a internet use um VPS, Cloudflare Tunnel ou redirecionamento de porta no roteador)"):format(
        tostring(server.host)
      )
    end
    return ("a porta %d está fechada por fora: firewall do provedor (Oracle: Security List → menu do servidor → Oracle Cloud: abrir portas)"):format(
      p.public_port or d.port
    )
  elseif curl_rc == 6 then
    return "o domínio ainda não resolve (DNS): crie o registro A → " .. tostring(server.host) .. " e espere propagar"
  elseif curl_rc == 60 or curl_rc == 35 then
    return "o certificado HTTPS ainda não saiu: o domínio precisa apontar para o servidor e as portas 80/443 abertas no provedor (o Caddy tenta de novo sozinho; no Nginx, Aplicar stack)"
  elseif p.mode == "cloudflare" then
    return "confira o Public Hostname do túnel no painel da Cloudflare (Service = http://localhost:" .. d.port .. ")"
  end
  return "portas 80/443 fechadas no provedor (Oracle: Security List) ou DNS apontando para outro IP"
end

--- Depois do deploy: confere DESTE PC se o endereço público responde (tenta
--- por ~1 min, o tempo do certificado HTTPS sair) → cb(ok)
function M.check_public(d, server, cb)
  cb = cb or function() end
  local p = d.publish or {}
  local url = M.url(d, server)
  if p.mode == "privado" or not url:match("^https?://") then
    notify(("%s rodando no servidor (conferido lá). Acesso: %s"):format(d.name, url))
    return cb(true)
  end
  if not O.has("curl") then
    notify(("%s rodando no servidor. Endereço: %s (sem curl neste PC para conferir de fora)"):format(d.name, url))
    return cb(true)
  end
  local tries = 0
  local function try()
    tries = tries + 1
    vim.system(
      { "curl", "-s", "-o", O.is_win and "NUL" or "/dev/null", "-w", "%{http_code}", "-m", "8", url },
      { text = true },
      vim.schedule_wrap(function(res)
        local code = tonumber(res.stdout or "") or 0
        -- qualquer resposta < 500 = a app respondeu (404 numa API sem "/" também);
        -- 502/503 = o proxy respondeu, mas a app atrás dele não
        if res.code == 0 and code > 0 and code < 500 then
          notify(("No ar: %s (HTTP %d, conferido deste PC)"):format(url, code))
          return cb(true)
        end
        if tries < 8 then
          return vim.defer_fn(try, 7000)
        end
        notify(
          ("%s roda no servidor, mas %s não respondeu deste PC:\n→ %s"):format(
            d.name,
            url,
            M.public_hint(d, server, res.code)
          ),
          vim.log.levels.WARN
        )
        cb(false)
      end)
    )
  end
  notify(("Conferindo %s deste PC..."):format(url))
  try()
end

--- Faz o deploy: envia o código (rsync) e reconstrói/reinicia
function M.deploy(d)
  local server = S.server_by_name(d.server)
  if not server then
    return notify("Servidor " .. d.server .. " não está mais na lista", vim.log.levels.ERROR)
  end
  if not O.has("rsync") and not O.has("tar") then
    return notify(
      "Para enviar o código é preciso rsync ou tar neste PC (DevCheck → Servidores e rede)",
      vim.log.levels.ERROR
    )
  end
  local function go()
    local st = stack_of(server.name)
    local apps = deploys_of(server.name)
    local remote
    if d.mode == "systemd" then
      -- o stack continua cuidando do proxy/HTTPS das apps systemd
      remote = systemd_script(d)
        .. "\n\n# proxy / stack\n"
        .. M.stack_script(st, apps, { cf_token = M._cf_token, check = d })
    else
      remote = M.stack_script(st, apps, { build = d.name, cf_token = M._cf_token, check = d })
    end
    M._cf_token = nil
    M.preview({
      title = "Deploy " .. d.name .. where(server),
      script = remote,
      note = {
        "Deploy de " .. d.name .. " → " .. M.url(d, server),
        ("1) no seu PC: %s de %s para ~/apps/%s"):format(
          (O.has("rsync") and not O.is_win) and "rsync" or "tar | ssh",
          vim.fn.fnamemodify(d.dir, ":~"),
          d.name
        ),
        "   (sem .git, node_modules, target, build, dist, .env — o .env de produção fica no servidor)",
        "2) no servidor, o script abaixo (editável): "
          .. (d.mode == "systemd" and "serviço systemd + proxy" or "docker compose up -d --build " .. d.name),
      },
      run = function(text)
        notify(("Enviando %s para %s..."):format(d.name, server.name))
        M.upload(d, server, function(ok, err)
          if not ok then
            local hint = S.ssh_error_hint(server, err)
            return notify(
              "Falha ao enviar o código:\n"
                .. vim.trim(tostring(err))
                .. (hint ~= "falha no SSH" and ("\n→ " .. hint) or ""),
              vim.log.levels.ERROR
            )
          end
          M.run_script(
            server,
            text,
            "deploy " .. d.name,
            finished("Deploy " .. d.name, function(done)
              if done then
                M.check_public(d, server)
              end
            end)
          )
        end)
      end,
    })
  end
  -- testa o SSH antes: fora do ar, explica o motivo em vez de um erro seco do rsync
  S.ensure_reachable(server, function(s)
    server = s
    if d.mode == "systemd" then
      go()
    else
      ensure_dockerfile(d, go)
    end
  end, { login = true })
end

--- nome de app válido a partir da pasta ("Área de Trabalho" → "area-de-trabalho")
function M.app_name(dir)
  local name = vim.fn.tolower(vim.fs.basename(dir)) -- lower() do Lua não entende "Á"
  local from, to = "áàâãäéèêëíìîïóòôõöúùûüçñ", "aaaaaeeeeiiiiooooouuuucn"
  for i = 1, vim.fn.strchars(from) do
    name = name:gsub(vim.fn.strcharpart(from, i - 1, 1), to:sub(i, i))
  end
  name = name:gsub("[^a-z0-9]+", "-"):gsub("^-+", ""):gsub("-+$", "")
  return name ~= "" and name or "app"
end

--- Cria a configuração de deploy do projeto (assistente)
local function new_deploy(dir)
  if vim.fs.normalize(dir) == vim.fs.normalize(vim.fn.expand("~")) then
    return notify(
      "O projeto seria a sua pasta pessoal inteira: abra um arquivo do site/projeto (ex: o index.html) e tente de novo",
      vim.log.levels.ERROR
    )
  end
  local kind, port = project_kind(dir)
  input(("Nome da app (pasta %s): "):format(vim.fn.fnamemodify(dir, ":~")), M.app_name(dir), function(name)
    if not name:match("^[a-z0-9][a-z0-9-]*$") then
      return notify("Nome inválido: use letras minúsculas, números e -", vim.log.levels.ERROR)
    end
    S.pick_server(function(server)
      select(
        {
          { "docker", "Container (recomendado): nada instalado no servidor além do Docker" },
          { "systemd", "Serviço systemd: roda direto no servidor (precisa do runtime lá)" },
        },
        "Como rodar " .. name .. "?",
        function(x)
          return x[2]
        end,
        function(m)
          input("Porta em que a app escuta: ", tostring(port), function(p)
            if not M.valid_port(p) then
              return notify("Porta inválida: " .. p, vim.log.levels.ERROR)
            end
            local d = { name = name, server = server.name, dir = dir, mode = m[1], port = M.valid_port(p), kind = kind }
            local function finish()
              choose_publish(d, server, function(publish)
                d.publish = publish
                save_deploy(d)
                notify(("Deploy de %s salvo → %s"):format(name, M.url(d, server)))
                ask_yes("Fazer o primeiro deploy agora?", function()
                  M.deploy(d)
                end)
              end)
            end
            if m[1] == "systemd" then
              local exec = ({
                node = "npm start",
                maven = "java -jar target/*.jar",
                gradle = "java -jar build/libs/*.jar",
                go = "./" .. name,
              })[kind] or ""
              input("Comando para iniciar (no servidor, dentro de ~/apps/" .. name .. "): ", exec, function(e)
                d.exec = e
                finish()
              end)
            else
              finish()
            end
          end)
        end
      )
    end)
  end)
end

--- script que desliga uma app no servidor (container ou serviço systemd),
--- fecha a porta pública que só ela usava e, se pedido, apaga ~/apps/<nome>
function M.remove_script(d, wipe)
  local out = { "N=" .. sh(d.name) }
  if d.mode == "systemd" then
    vim.list_extend(out, {
      'sudo systemctl disable --now "$N" 2>/dev/null || true',
      'sudo rm -f "/etc/systemd/system/$N.service"',
      "sudo systemctl daemon-reload",
    })
  else
    vim.list_extend(out, {
      "if [ -f ~/stack/compose.yaml ]; then",
      "  cd ~/stack",
      '  DC="docker compose"; docker info >/dev/null 2>&1 || DC="sudo docker compose"',
      '  $DC rm -sf "$N" || true',
      "  cd ~",
      "fi",
    })
  end
  local p = d.publish or {}
  local port = p.mode == "ip" and (p.public_port or d.port) or nil
  if port then
    -- só fecha se nenhuma outra app do servidor publica na mesma porta
    for _, x in ipairs(deploys_of(d.server)) do
      local xp = x.publish or {}
      if x.name ~= d.name and xp.mode == "ip" and (xp.public_port or x.port) == port then
        port = nil
      end
    end
  end
  if port then
    vim.list_extend(out, {
      "# fecha a porta pública que só esta app usava",
      "P=" .. port,
      "if command -v ufw >/dev/null && sudo ufw status | grep -q 'Status: active'; then sudo ufw delete allow \"$P/tcp\" || true",
      'elif systemctl is-active --quiet firewalld; then sudo firewall-cmd -q --permanent --remove-port="$P/tcp" && sudo firewall-cmd -q --reload',
      "elif [ -f /etc/iptables/rules.v4 ]; then",
      '  sudo iptables -D INPUT -p tcp --dport "$P" -m conntrack --ctstate NEW -j ACCEPT 2>/dev/null && sudo netfilter-persistent save',
      "fi",
    })
  end
  if wipe then
    out[#out + 1] = 'rm -rf "$HOME/apps/$N" && echo "apagado ~/apps/$N"'
  end
  out[#out + 1] = 'echo "app $N desligada"'
  return table.concat(out, "\n")
end

--- Remover uma app: só da lista, ou desligando no servidor também
function M.remove(d, done)
  local server = S.server_by_name(d.server)
  local p = d.publish or {}
  local proxied = p.mode == "dominio" or p.mode == "sslip" or p.mode == "cloudflare"
  local function forget()
    remove_deploy(d)
    notify(d.name .. " removida da lista")
    if done then
      done()
    end
  end
  local function shutdown(wipe)
    local note = {
      d.mode == "systemd" and "Para e apaga o serviço systemd da app."
        or "Para e apaga o container da app (o resto do stack continua).",
      wipe and "APAGA ~/apps/" .. d.name .. " no servidor, inclusive o .env de produção."
        or "Os arquivos em ~/apps/" .. d.name .. " ficam no servidor.",
    }
    M.confirm_run(
      server,
      "Desligar " .. d.name,
      M.remove_script(d, wipe),
      finished("Desligar " .. d.name, function(ok)
        if not ok then
          return
        end
        forget()
        if proxied then
          ask_yes("Atualizar o proxy do servidor (tirar o endereço de " .. d.name .. ")?", function()
            M.apply_stack(server)
          end)
        end
      end),
      note
    )
  end
  local items = {
    {
      "Só remover da lista (a app continua rodando no servidor)",
      function()
        ask_yes("Remover " .. d.name .. " da lista?", forget, true)
      end,
    },
  }
  if server then
    table.insert(items, 1, {
      "Desligar no servidor e remover da lista (mantém os arquivos)",
      function()
        shutdown(false)
      end,
    })
    items[#items + 1] = {
      "Desligar e apagar tudo no servidor (~/apps/" .. d.name .. ", inclusive o .env)",
      function()
        ask_yes("Apagar ~/apps/" .. d.name .. " em " .. server.name .. "? Não tem volta.", function()
          shutdown(true)
        end, true)
      end,
    }
  end
  select(items, ("Remover %s (%s)"):format(d.name, server and server.name or "servidor não cadastrado"), function(x)
    return x[1]
  end, function(x)
    x[2]()
  end)
end

--- Menu de um deploy salvo
function M.deploy_menu(d)
  local server = S.server_by_name(d.server)
  if not server then
    -- sem servidor, logs/.env rodariam NESTE PC: só dá para tirar da lista
    return select(
      {
        {
          "Remover da lista",
          function()
            M.remove(d)
          end,
        },
        {
          "Cadastrar um servidor chamado " .. d.server,
          function()
            S.add_server()
          end,
        },
      },
      ("%s → %s (servidor não está mais na lista)"):format(d.name, d.server),
      function(x)
        return x[1]
      end,
      function(x)
        x[2]()
      end
    )
  end
  local url = M.url(d, server)
  -- sudo: o usuário criado no "Preparar" não está no grupo que lê o journal
  local logs = d.mode == "systemd" and ('$([ "$(id -u)" = 0 ] || echo sudo) journalctl -u %s -f -n 200'):format(d.name)
    or ("cd ~/stack && { docker compose logs -f --tail 200 %s 2>/dev/null || sudo docker compose logs -f --tail 200 %s; }"):format(
      d.name,
      d.name
    )
  select(
    {
      {
        "▶ Deploy agora (enviar código e reiniciar)",
        function()
          M.deploy(d)
        end,
      },
      {
        "Logs ao vivo",
        function()
          M.run_script(server, logs, "logs " .. d.name)
        end,
      },
      {
        "Abrir no navegador: " .. url,
        function()
          if url:match("^https?://") then
            vim.ui.open(url)
          else
            notify(url)
          end
        end,
      },
      {
        "Mudar forma de publicar",
        function()
          choose_publish(d, server, function(publish)
            d.publish = publish
            save_deploy(d)
            ask_yes("Aplicar agora (atualiza o proxy no servidor)?", function()
              M.apply_stack(server, { cf_token = M._cf_token })
              M._cf_token = nil
            end)
          end)
        end,
      },
      {
        "Editar .env de produção (no servidor)",
        function()
          M.run_script(server, ("${EDITOR:-nano} ~/apps/%s/.env"):format(d.name), ".env " .. d.name)
        end,
      },
      {
        "Remover (só da lista, ou desligando no servidor)",
        function()
          M.remove(d)
        end,
      },
    },
    ("%s → %s (%s)"):format(d.name, d.server, d.mode),
    function(x)
      return x[1]
    end,
    function(x)
      x[2]()
    end
  )
end

--- <leader>kw: deploy do projeto atual (cria a configuração na 1ª vez)
function M.project()
  local dir = project_root()
  local found = vim.tbl_filter(function(d)
    return d.dir == dir
  end, S.load().deploys)
  if #found == 0 then
    return new_deploy(dir)
  end
  if #found == 1 then
    return M.deploy_menu(found[1])
  end
  select(found, "Deploys deste projeto", function(d)
    return d.name .. " → " .. d.server
  end, M.deploy_menu)
end

---------------------------------------------------------------
-- 4) ORACLE CLOUD (oci CLI quando configurado; senão, passo a passo no painel)
---------------------------------------------------------------
local function oci_config_file()
  return vim.env.OCI_CLI_CONFIG_FILE or vim.fn.expand("~/.oci/config")
end

local function oci_tenancy()
  local f = io.open(oci_config_file(), "r")
  if not f then
    return nil
  end
  local profile, tenancy = nil, nil
  for line in f:lines() do
    local p = line:match("^%[(.-)%]")
    if p then
      profile = p
    elseif profile == "DEFAULT" then
      tenancy = tenancy or line:match("^%s*tenancy%s*=%s*(%S+)")
    end
  end
  f:close()
  return tenancy
end

local explain_cli = {
  "# Oracle Cloud pelo terminal (opcional)",
  "",
  "Com o **oci CLI** configurado, o Neovim cria a VPS e abre portas sozinho",
  "(sempre mostrando o comando antes). Sem ele, siga o passo a passo do painel.",
  "",
  "## Instalar",
  "- `:DevCheck` → *Servidores e rede* → **oci** (instala pelo gerenciador do seu sistema), ou:",
  '  - Linux: `bash -c "$(curl -L https://raw.githubusercontent.com/oracle/oci-cli/master/scripts/install/install.sh)" -- --accept-all-defaults`',
  "  - macOS: `brew install oci-cli`",
  "  - Windows: `winget install -e --id Oracle.OCI-CLI`",
  "",
  "## Configurar (uma vez)",
  "1. Rode `oci setup config` num terminal.",
  "2. Ele pede o **OCID do usuário** e o **OCID da tenancy**:",
  "   painel → ícone de perfil (canto superior direito) → *My profile* (usuário)",
  "   e *Tenancy: <nome>* (tenancy). Copie os OCIDs.",
  "3. Região: a da sua conta (ex: `sa-saopaulo-1`, `sa-vinhedo-1`).",
  "4. Deixe ele gerar a chave de API. No fim ele mostra o caminho do `.pem` público.",
  "5. Painel → *My profile* → **API keys → Add API key → Paste public key**",
  "   e cole o conteúdo de `~/.oci/oci_api_key_public.pem`.",
  "6. Teste: `oci iam region list`.",
}

local explain_panel_vm = {
  "# Criar a VPS pelo painel da Oracle (Always Free)",
  "",
  "1. https://cloud.oracle.com → menu ☰ → **Compute → Instances → Create instance**.",
  "2. **Image**: *Canonical Ubuntu 24.04* (usuário padrão: `ubuntu`).",
  "3. **Shape**: *Ampere* → **VM.Standard.A1.Flex** (ARM; grátis até 4 OCPUs e 24 GB",
  "   no total) — ou *AMD* → **VM.Standard.E2.1.Micro** (1 GB).",
  "4. **Networking**: *Create new virtual cloud network* + *public subnet*,",
  "   e marque **Assign a public IPv4 address**.",
  "5. **Add SSH keys** → *Paste public keys* → cole a sua chave pública:",
  "   `%s`",
  "6. **Create**. Quando ficar *Running*, copie o **Public IP address**.",
  "7. No Neovim: `<leader>kr` → **+ Adicionar servidor** (host = IP, usuário `ubuntu`,",
  "   chave = a privada correspondente) → menu do servidor → **Preparar servidor**.",
  "",
  "> *Out of capacity* no A1: tente outro Availability Domain, menos OCPUs, ou mais tarde.",
}

local explain_panel_ports = {
  "# Abrir portas na Oracle Cloud (Security List)",
  "",
  "A Oracle tem um firewall **fora** da VPS. Mesmo com o firewall do servidor",
  "liberado, as portas precisam ser abertas também aqui:",
  "",
  "1. Painel → ☰ → **Networking → Virtual cloud networks** → sua VCN.",
  "2. **Subnets** → a subnet pública da VPS → **Security Lists** → *Default Security List*.",
  "3. **Add Ingress Rules** — uma regra para cada porta (%s):",
  "   - Source CIDR: `0.0.0.0/0`",
  "   - IP Protocol: `TCP`",
  "   - Destination Port Range: a porta (ex: `80`)",
  "4. **Add Ingress Rules** para salvar e repita para as outras portas.",
}

--- Verifica o oci CLI → cb(ok, tenancy|motivo)
function M.oci_status(cb)
  if vim.fn.executable("oci") == 0 then
    return cb(false, "cli")
  end
  local tenancy = oci_tenancy()
  if not tenancy then
    return cb(false, "config")
  end
  vim.system(
    { "oci", "iam", "availability-domain", "list", "--compartment-id", tenancy, "--output", "json" },
    { text = true },
    vim.schedule_wrap(function(res)
      if res.code ~= 0 then
        return cb(false, "auth", res.stderr)
      end
      local ok, data = pcall(vim.json.decode, res.stdout)
      local ads = {}
      for _, ad in ipairs(ok and data.data or {}) do
        ads[#ads + 1] = ad.name
      end
      cb(true, tenancy, ads)
    end)
  )
end

local function oci_json(args, cb)
  local cmd = vim.list_extend({ "oci" }, args)
  vim.list_extend(cmd, { "--output", "json" })
  vim.system(
    cmd,
    { text = true },
    vim.schedule_wrap(function(res)
      if res.code ~= 0 then
        return cb(nil, res.stderr ~= "" and res.stderr or res.stdout)
      end
      local ok, data = pcall(vim.json.decode, res.stdout ~= "" and res.stdout or "{}")
      cb(ok and data or nil, not ok and "resposta inválida do oci" or nil)
    end)
  )
end

local function pubkeys()
  local keys = {}
  for _, f in ipairs(vim.fn.glob("~/.ssh/*.pub", false, true)) do
    keys[#keys + 1] = f
  end
  return keys
end

--- Assistente: criar VPS na Oracle (CLI) ou explicar o painel
function M.oci_create()
  M.oci_status(function(ok, tenancy, ads)
    local keys = pubkeys()
    if not ok then
      local lines = vim.deepcopy(explain_panel_vm)
      lines[#lines + 1] = ""
      lines[#lines + 1] = "---"
      lines[#lines + 1] = ""
      vim.list_extend(lines, explain_cli)
      if tenancy == "auth" then
        table.insert(
          lines,
          1,
          "> oci CLI encontrado, mas a autenticação falhou: " .. vim.split(tostring(ads or ""), "\n")[1]
        )
        table.insert(lines, 2, "")
      end
      for i, l in ipairs(lines) do
        lines[i] = l:gsub("%%s", keys[1] or "~/.ssh/id_ed25519.pub (crie com: ssh-keygen -t ed25519)")
      end
      return M.explain("Criar VPS na Oracle", lines)
    end
    if #keys == 0 then
      return ask_yes("Nenhuma chave SSH encontrada. Criar uma agora (ssh-keygen -t ed25519)?", function()
        M.terminal({ "ssh-keygen", "-t", "ed25519" }, "ssh-keygen", function(code)
          if code == 0 then
            M.oci_create()
          end
        end)
      end)
    end
    input("Nome da VPS: ", "vps-oracle", function(name)
      select(
        {
          { "VM.Standard.A1.Flex", "Ampere ARM — grátis até 4 núcleos / 24 GB (recomendado)", arm = true },
          { "VM.Standard.E2.1.Micro", "AMD x86 — 1 núcleo / 1 GB" },
        },
        "Shape (Always Free)",
        function(x)
          return x[2]
        end,
        function(shape)
          local function after_shape(ocpus, mem)
            select(
              {
                { "Canonical Ubuntu", "24.04", "Ubuntu 24.04 (usuário ubuntu)", "ubuntu" },
                { "Canonical Ubuntu", "22.04", "Ubuntu 22.04 (usuário ubuntu)", "ubuntu" },
                { "Oracle Linux", "9", "Oracle Linux 9 (usuário opc)", "opc" },
              },
              "Sistema",
              function(x)
                return x[3]
              end,
              function(os)
                notify("Buscando imagem e rede na Oracle...")
                oci_json({ "network", "subnet", "list", "--compartment-id", tenancy, "--all" }, function(subs, err)
                  if not subs then
                    return notify("oci: " .. tostring(err), vim.log.levels.ERROR)
                  end
                  local public = vim.tbl_filter(function(s)
                    return s["prohibit-public-ip-on-vnic"] == false and s["lifecycle-state"] == "AVAILABLE"
                  end, subs.data or {})
                  if #public == 0 then
                    return M.explain("Falta uma rede pública", {
                      "# Nenhuma subnet pública encontrada",
                      "",
                      "Crie a rede uma vez pelo painel (é grátis):",
                      "",
                      "1. ☰ → **Networking → Virtual cloud networks → Start VCN Wizard**.",
                      "2. **Create VCN with Internet Connectivity** → dê um nome → *Next* → *Create*.",
                      "3. Volte aqui e rode o assistente de novo.",
                    })
                  end
                  oci_json({
                    "compute",
                    "image",
                    "list",
                    "--compartment-id",
                    tenancy,
                    "--operating-system",
                    os[1],
                    "--operating-system-version",
                    os[2],
                    "--shape",
                    shape[1],
                    "--sort-by",
                    "TIMECREATED",
                    "--sort-order",
                    "DESC",
                    "--limit",
                    "1",
                  }, function(imgs, err2)
                    local image = imgs and imgs.data and imgs.data[1]
                    if not image then
                      return notify(
                        "Imagem não encontrada para " .. os[3] .. " / " .. shape[1] .. ": " .. tostring(err2),
                        vim.log.levels.ERROR
                      )
                    end
                    local function launch(subnet, ad, key)
                      local cmd = {
                        "oci compute instance launch",
                        "  --compartment-id " .. tenancy,
                        "  --availability-domain " .. O.quote(ad),
                        "  --display-name " .. O.quote(name),
                        "  --shape " .. shape[1],
                      }
                      if shape.arm then
                        cmd[#cmd + 1] = "  --shape-config "
                          .. O.quote(vim.json.encode({ ocpus = ocpus, memoryInGBs = mem }))
                      end
                      vim.list_extend(cmd, {
                        "  --image-id " .. image.id,
                        "  --subnet-id " .. subnet.id,
                        "  --assign-public-ip true",
                        "  --ssh-authorized-keys-file " .. O.quote(key),
                        "  --wait-for-state RUNNING --output json",
                      })
                      M.preview({
                        title = "Criar VPS " .. name,
                        script = O.join_lines(cmd),
                        note = {
                          ("%s · %s · %s"):format(shape[1], os[3], image["display-name"] or ""),
                          "Subnet: " .. (subnet["display-name"] or subnet.id) .. " · AD: " .. ad,
                          "Espera a VPS ficar RUNNING (1 a 3 minutos) e salva o servidor na lista.",
                        },
                        run = function(text)
                          notify("Criando " .. name .. " na Oracle (1 a 3 minutos)...")
                          vim.system(
                            O.shell(O.one_line(text)),
                            { text = true },
                            vim.schedule_wrap(function(res)
                              if res.code ~= 0 then
                                local msg = res.stderr or ""
                                if msg:find("Out of host capacity") or msg:find("OutOfCapacity") then
                                  msg = "Sem capacidade neste Availability Domain (comum no A1 grátis): tente outro AD, menos OCPUs, ou mais tarde.\n"
                                    .. msg
                                end
                                return notify(msg, vim.log.levels.ERROR)
                              end
                              local okj, out = pcall(vim.json.decode, res.stdout)
                              local id = okj and out.data and out.data.id
                              oci_json({ "compute", "instance", "list-vnics", "--instance-id", id }, function(vnics)
                                local ip = vnics and vnics.data and vnics.data[1] and vnics.data[1]["public-ip"]
                                if not ip then
                                  return notify(
                                    "VPS criada, mas sem IP público ainda: veja no painel",
                                    vim.log.levels.WARN
                                  )
                                end
                                local data = S.load()
                                data.servers[#data.servers + 1] = {
                                  name = name,
                                  host = ip,
                                  user = os[4],
                                  port = 22,
                                  key = key:gsub("%.pub$", ""),
                                  oci = { instance = id, subnet = subnet.id },
                                }
                                S.save(data)
                                notify(
                                  ("VPS %s pronta: %s (usuário %s). O SSH pode levar ~1 min para aceitar conexões."):format(
                                    name,
                                    ip,
                                    os[4]
                                  )
                                )
                                ask_yes("Abrir as portas 80/443 na Security List agora?", function()
                                  M.oci_ports(S.server_by_name(name), { 80, 443 })
                                end)
                              end)
                            end)
                          )
                        end,
                      })
                    end
                    local function pick_key(subnet, ad)
                      if #keys == 1 then
                        return launch(subnet, ad, keys[1])
                      end
                      select(keys, "Chave SSH pública", function(k)
                        return vim.fn.fnamemodify(k, ":~")
                      end, function(k)
                        launch(subnet, ad, k)
                      end)
                    end
                    local function pick_ad(subnet)
                      if #ads <= 1 then
                        return pick_key(subnet, ads[1])
                      end
                      select(ads, "Availability Domain (se der 'sem capacidade', tente outro)", nil, function(ad)
                        pick_key(subnet, ad)
                      end)
                    end
                    if #public == 1 then
                      return pick_ad(public[1])
                    end
                    select(public, "Subnet pública", function(s)
                      return (s["display-name"] or "?") .. " " .. (s["cidr-block"] or "")
                    end, pick_ad)
                  end)
                end)
              end
            )
          end
          if shape.arm then
            input("OCPUs (1 a 4): ", "4", function(o)
              input("Memória em GB (até 24): ", tostring(math.min(24, (tonumber(o) or 4) * 6)), function(m)
                after_shape(tonumber(o) or 4, tonumber(m) or 24)
              end)
            end)
          else
            after_shape()
          end
        end
      )
    end)
  end)
end

--- converte chaves kebab-case (saída do oci) em camelCase (entrada do oci)
local function camel(v)
  if type(v) ~= "table" then
    return v
  end
  local out = {}
  for k, x in pairs(v) do
    local key = type(k) == "string" and k:gsub("%-(%l)", string.upper) or k
    out[key] = camel(x)
  end
  return out
end

--- Abre portas TCP na Security List da subnet da VPS (CLI) ou explica o painel
function M.oci_ports(server, ports)
  with_server(server, function(srv)
    local function with_ports(cb)
      if ports then
        return cb(ports)
      end
      input("Portas TCP para abrir (ex: 80,443): ", "80,443", function(v)
        local list = {}
        for p in v:gmatch("%d+") do
          list[#list + 1] = tonumber(p)
        end
        cb(list)
      end)
    end
    with_ports(function(list)
      M.oci_status(function(ok, tenancy)
        if not ok then
          local lines = vim.tbl_map(function(l)
            return (l:gsub("%%s", table.concat(list, ", ")))
          end, explain_panel_ports)
          vim.list_extend(lines, { "", "---", "" })
          vim.list_extend(lines, explain_cli)
          return M.explain("Portas na Oracle", lines)
        end
        local function with_subnet(cb)
          if srv.oci and srv.oci.subnet then
            return cb(srv.oci.subnet)
          end
          oci_json({ "network", "subnet", "list", "--compartment-id", tenancy, "--all" }, function(subs, err)
            if not subs then
              return notify("oci: " .. tostring(err), vim.log.levels.ERROR)
            end
            select(subs.data or {}, "Subnet da VPS " .. srv.name, function(s)
              return (s["display-name"] or "?") .. " " .. (s["cidr-block"] or "")
            end, function(s)
              cb(s.id)
            end)
          end)
        end
        with_subnet(function(subnet_id)
          oci_json({ "network", "subnet", "get", "--subnet-id", subnet_id }, function(sub, err)
            local sl = sub and sub.data and sub.data["security-list-ids"] and sub.data["security-list-ids"][1]
            if not sl then
              return notify("Security List não encontrada: " .. tostring(err), vim.log.levels.ERROR)
            end
            oci_json({ "network", "security-list", "get", "--security-list-id", sl }, function(res, err2)
              if not res then
                return notify("oci: " .. tostring(err2), vim.log.levels.ERROR)
              end
              local rules = camel(res.data["ingress-security-rules"] or {})
              local added = {}
              for _, p in ipairs(list) do
                local exists = false
                for _, r in ipairs(rules) do
                  local range = r.tcpOptions and r.tcpOptions.destinationPortRange
                  if r.protocol == "6" and r.source == "0.0.0.0/0" and range and range.min <= p and range.max >= p then
                    exists = true
                  end
                end
                if not exists then
                  rules[#rules + 1] = {
                    source = "0.0.0.0/0",
                    protocol = "6",
                    isStateless = false,
                    description = "aberta pelo Neovim",
                    tcpOptions = { destinationPortRange = { min = p, max = p } },
                  }
                  added[#added + 1] = p
                end
              end
              if #added == 0 then
                return notify("Portas " .. table.concat(list, ", ") .. " já estão abertas na Security List")
              end
              local file = vim.fn.tempname() .. ".json"
              vim.fn.writefile({ vim.json.encode(rules) }, file)
              M.preview({
                title = "Security List · " .. srv.name,
                script = O.join_lines({
                  "oci network security-list update --security-list-id " .. sl,
                  "  --ingress-security-rules " .. O.quote("file://" .. file) .. " --force",
                }),
                note = {
                  "Adiciona TCP " .. table.concat(added, ", ") .. " de 0.0.0.0/0 (mantém as regras atuais).",
                  "Regras novas em: " .. file,
                },
                run = function(text)
                  vim.system(
                    O.shell(O.one_line(text)),
                    { text = true },
                    vim.schedule_wrap(function(r)
                      os.remove(file)
                      notify(
                        r.code == 0 and ("Security List: portas %s abertas"):format(table.concat(added, ", "))
                          or ("oci: " .. (r.stderr or "")),
                        r.code == 0 and vim.log.levels.INFO or vim.log.levels.ERROR
                      )
                    end)
                  )
                end,
              })
            end)
          end)
        end)
      end)
    end)
  end)
end

-- para testes
M._user_script, M._systemd_script = user_script, systemd_script

return M
