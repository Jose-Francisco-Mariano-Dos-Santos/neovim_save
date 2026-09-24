------------------------------------------------------------------
-- SEGURANÇA (<leader>kz): tudo o que este PC está expondo, com risco.
--
--   ✖ alto   aberto para a INTERNET (compartilhamento, SSH com senha)
--   ▲ médio  aberto para a REDE LOCAL (porta em 0.0.0.0, SSH só com chave)
--   ● baixo  só neste PC (127.0.0.1: túneis, Live Server)
--   ✔        nada exposto
--
-- Duas origens:
--   1) ABERTO PELO NEOVIM (compartilhar pasta/app, SSH deste PC): cada item
--      tem PRAZO. Ao vencer, o Neovim pergunta se fecha; sem resposta em
--      2 minutos, fecha sozinho (o seguro é fechar). Tudo que é do Neovim
--      fecha ao sair do Neovim (menos o SSH, que é um serviço do sistema e
--      é lembrado na próxima abertura).
--   2) ABERTO POR FORA (apps rodando, containers, SSH do sistema): a
--      varredura mostra há quanto tempo estão abertos e avisa (uma vez por
--      item) quando passam do limite. Encerrar é sempre manual (tecla K).
------------------------------------------------------------------
local M = {}
local api, uv = vim.api, vim.uv

M.config = {
  ask_timeout = 120, -- segundos para responder antes de fechar sozinho
  watch_every = 15 * 60, -- varredura em segundo plano (segundos)
  long_running = 2 * 3600, -- avisa sobre algo aberto na rede há mais que isso
}

local HIGH, MED, LOW, OK = "✖", "▲", "●", "✔"
M.icons = { alto = HIGH, medio = MED, baixo = LOW }
local HL = { alto = "DiagnosticError", medio = "DiagnosticWarn", baixo = "DiagnosticInfo" }

local function notify(msg, level)
  vim.notify(msg, level or vim.log.levels.INFO, { title = "Segurança" })
end

local state_file = vim.fn.stdpath("state") .. "/seguranca.json"

local function read_state()
  local f = io.open(state_file, "r")
  if not f then
    return {}
  end
  local ok, data = pcall(vim.json.decode, f:read("*a"))
  f:close()
  return ok and type(data) == "table" and data or {}
end

local function write_state(data)
  vim.fn.mkdir(vim.fs.dirname(state_file), "p")
  local f = io.open(state_file, "w")
  if f then
    f:write(vim.json.encode(data))
    f:close()
  end
end

--- "3h 12min", "42 min", "2 dias"
function M.human(secs)
  secs = math.max(0, math.floor(secs))
  if secs < 60 then
    return secs .. " s"
  elseif secs < 3600 then
    return math.floor(secs / 60) .. " min"
  elseif secs < 86400 then
    local h, m = math.floor(secs / 3600), math.floor(secs % 3600 / 60)
    return m > 0 and ("%dh %dmin"):format(h, m) or (h .. "h")
  end
  return math.floor(secs / 86400) .. " dia(s)"
end

---------------------------------------------------------------
-- Registro do que o Neovim abriu
---------------------------------------------------------------
---@class Exposure
---@field id string
---@field label string       o que é ("pasta fotos", "app porta 3000")
---@field audience string    "internet" | "rede local" | "só este PC"
---@field risk string        "alto" | "medio" | "baixo"
---@field url? string
---@field started integer    os.time()
---@field ttl? integer       segundos (nil = sem prazo)
---@field close fun()        fecha de verdade
---@field hits? integer      acessos (compartilhamentos)
---@field asking? boolean

M.items = {} ---@type table<string, Exposure>

function M.register(e)
  e.started = e.started or os.time()
  M.items[e.id] = e
  M.watch()
  return e
end

function M.unregister(id)
  M.items[id] = nil
end

function M.remaining(e)
  return e.ttl and (e.started + e.ttl - os.time()) or nil
end

--- fecha um item do Neovim (chama o close dele)
function M.close(id, why)
  local e = M.items[id]
  if not e then
    return
  end
  M.items[id] = nil
  pcall(e.close)
  notify(("Fechado: %s%s"):format(e.label, why and (" (" .. why .. ")") or ""))
end

function M.close_all()
  for id in pairs(vim.deepcopy(M.items)) do
    M.close(id)
  end
end

--- prazo vencido: pergunta; sem resposta no tempo, fecha
local function ask_expired(e)
  if e.asking then
    return
  end
  e.asking = true
  local answered = false
  local t = uv.new_timer()
  t:start(M.config.ask_timeout * 1000, 0, vim.schedule_wrap(function()
    t:close()
    if not answered and M.items[e.id] then
      M.close(e.id, "sem resposta em " .. M.human(M.config.ask_timeout))
    end
  end))
  vim.ui.select({ "Fechar agora", "Manter mais 30 min", "Manter mais 2 h", "Manter sem prazo" }, {
    prompt = ("%s %s está aberto (%s) há %s. Fechar?"):format(M.icons[e.risk], e.label, e.audience, M.human(os.time() - e.started)),
  }, function(choice)
    answered = true
    e.asking = false
    if not M.items[e.id] then
      return -- já fechado pelo tempo
    end
    if choice == "Manter mais 30 min" then
      e.ttl = os.time() - e.started + 30 * 60
    elseif choice == "Manter mais 2 h" then
      e.ttl = os.time() - e.started + 2 * 3600
    elseif choice == "Manter sem prazo" then
      e.ttl = nil
    else
      M.close(e.id, "você escolheu fechar")
    end
  end)
end

---------------------------------------------------------------
-- Varredura deste PC (o que está aberto por fora do Neovim)
---------------------------------------------------------------
local SYSTEM_PROCS = {
  ["systemd-resolve"] = true, cupsd = true, ["cups-browsed"] = true, containerd = true, ["avahi-daemon"] = true,
  dnsmasq = true, systemd = true, sshd = true, ["kdeconnectd"] = true, ["docker-proxy"] = true, dockerd = true,
}

--- cb({ports, containers, ssh}) — tudo assíncrono
function M.scan(cb)
  local S = require("custom.servers")
  local out, pending = { ports = {}, containers = {}, ssh = nil }, 3
  local function done()
    pending = pending - 1
    if pending == 0 then
      cb(out)
    end
  end
  -- portas abertas na rede por programas do usuário (+ há quanto tempo)
  S.run(nil, "ss -tulpnH 2>/dev/null", function(_, text)
    local list = {}
    for _, e in ipairs(S.parse_ss(text)) do
      -- "nvim" = compartilhamentos/Live Server do próprio Neovim (já aparecem acima)
      if e.proto == "tcp" and e.exp ~= "local" and e.port >= 1024 and e.proc and e.proc ~= "nvim" and not SYSTEM_PROCS[e.proc] then
        list[#list + 1] = e
      end
    end
    if #list == 0 then
      return done()
    end
    local pids = {}
    for _, e in ipairs(list) do
      pids[#pids + 1] = e.pid
    end
    S.run(nil, "ps -o pid=,etimes= -p " .. table.concat(pids, ","), function(_, ps)
      local age = {}
      for pid, secs in ps:gmatch("(%d+)%s+(%d+)") do
        age[tonumber(pid)] = tonumber(secs)
      end
      for _, e in ipairs(list) do
        e.age = age[e.pid]
        out.ports[#out.ports + 1] = e
      end
      done()
    end)
  end)
  -- containers deste PC com porta publicada na rede
  S.run(nil, "docker ps --format '{{.Names}}\t{{.RunningFor}}\t{{.Ports}}' 2>/dev/null", function(ok, text)
    if ok then
      for line in text:gmatch("[^\n]+") do
        local name, age, ports = line:match("^([^\t]+)\t([^\t]*)\t?(.*)$")
        if name then
          local public = ports:find("0%.0%.0%.0:") or ports:find(":::")
          out.containers[#out.containers + 1] = { name = name, age = age, ports = ports, public = public ~= nil }
        end
      end
    end
    done()
  end)
  -- SSH deste PC: ligado? aceita senha?
  S.run(nil, [[
(systemctl is-active --quiet ssh || systemctl is-active --quiet sshd || systemctl is-active --quiet ssh.socket) && echo on || echo off
v=$(cat /etc/ssh/sshd_config.d/*.conf /etc/ssh/sshd_config 2>/dev/null | grep -iE '^\s*PasswordAuthentication\s' | head -1 | awk '{print tolower($2)}')
echo "senha=${v:-yes}"
]], function(_, text)
    out.ssh = { on = text:find("^on") ~= nil, password = text:find("senha=yes") ~= nil }
    done()
  end)
end

--- nível de risco de cada coisa encontrada
function M.risk_of_ssh(ssh)
  return ssh.password and "alto" or "medio"
end

---------------------------------------------------------------
-- Vigia em segundo plano: prazos (30s) e coisas abertas há muito tempo
---------------------------------------------------------------
local ttl_timer, scan_timer
local warned = {} -- avisa uma vez por item por sessão

local function check_ttls()
  for _, e in pairs(M.items) do
    local left = M.remaining(e)
    if left and left <= 0 then
      ask_expired(e)
    end
  end
end

local function check_long_running()
  M.scan(function(r)
    local msgs = {}
    for _, e in ipairs(r.ports) do
      local key = "port:" .. e.port .. ":" .. (e.pid or "")
      if e.age and e.age > M.config.long_running and not warned[key] then
        warned[key] = true
        msgs[#msgs + 1] = ("%s %s (porta %d) aberto na rede há %s"):format(MED, e.proc, e.port, M.human(e.age))
      end
    end
    for _, c in ipairs(r.containers) do
      local key = "ctr:" .. c.name
      if c.public and not warned[key] and (c.age:find("hour") or c.age:find("day") or c.age:find("week") or c.age:find("month")) then
        warned[key] = true
        msgs[#msgs + 1] = ("%s container %s publicado na rede (%s)"):format(MED, c.name, c.age)
      end
    end
    -- SSH ligado pelo Neovim com prazo vencido (de uma sessão anterior)
    local st = read_state()
    if r.ssh and r.ssh.on and st.ssh_until and st.ssh_until < os.time() and not warned.ssh then
      warned.ssh = true
      vim.ui.select({ "Desligar agora", "Manter ligado" }, {
        prompt = ("SSH deste PC foi ligado com prazo até %s (já passou). Desligar?"):format(os.date("%d/%m %H:%M", st.ssh_until)),
      }, function(choice)
        if choice == "Desligar agora" then
          M.ssh_disable()
        else
          st.ssh_until = nil
          write_state(st)
        end
      end)
    end
    if #msgs > 0 then
      notify(table.concat(msgs, "\n") .. "\n\nConsumindo recursos ou exposto sem necessidade? <leader>kz para ver e encerrar.", vim.log.levels.WARN)
    end
  end)
end

--- liga o vigia (idempotente)
function M.watch()
  if not ttl_timer then
    ttl_timer = uv.new_timer()
    ttl_timer:start(30000, 30000, vim.schedule_wrap(check_ttls))
  end
  if not scan_timer then
    scan_timer = uv.new_timer()
    scan_timer:start(60000, M.config.watch_every * 1000, vim.schedule_wrap(check_long_running))
  end
end

api.nvim_create_autocmd("VimLeavePre", {
  group = api.nvim_create_augroup("custom_seguranca", { clear = true }),
  callback = function()
    for id, e in pairs(M.items) do
      if e.kind ~= "ssh-local" then
        pcall(e.close)
        M.items[id] = nil
      end
    end
  end,
})

---------------------------------------------------------------
-- SSH deste PC (permitir que outro aparelho da rede acesse este PC)
---------------------------------------------------------------
local function lan_ip_sync()
  local out = vim.fn.system("ip -4 -br addr")
  for line in out:gmatch("[^\n]+") do
    local ifname, st, rest = line:match("^(%S+)%s+(%S+)%s+(.*)$")
    if ifname and st ~= "DOWN" and not ifname:match("^lo") and not ifname:match("^docker") and not ifname:match("^br%-") and not ifname:match("^veth") then
      local ip = rest:match("(%d+%.%d+%.%d+%.%d+)/")
      if ip then
        return ip
      end
    end
  end
  return "IP-DESTE-PC"
end

local function ssh_enable_script(pubkey)
  local pm_install = [[
if command -v apt-get >/dev/null; then sudo apt-get update && sudo apt-get install -y openssh-server
elif command -v dnf >/dev/null; then sudo dnf install -y openssh-server
elif command -v pacman >/dev/null; then sudo pacman -S --noconfirm openssh
elif command -v zypper >/dev/null; then sudo zypper install -y openssh-server; fi]]
  local lines = {
    "set -e",
    "# 1) servidor SSH (se ainda não estiver instalado)",
    "command -v sshd >/dev/null || [ -x /usr/sbin/sshd ] || {",
    pm_install,
    "}",
    "",
    "# 2) só chave: sem senha e sem root (quem não tiver a chave não entra)",
    "sudo install -d -m 755 /etc/ssh/sshd_config.d",
    [[printf 'PasswordAuthentication no\nKbdInteractiveAuthentication no\nPermitRootLogin no\nPubkeyAuthentication yes\n' | sudo tee /etc/ssh/sshd_config.d/00-endurecer.conf >/dev/null]],
    "grep -qE '^\\s*Include\\s+/etc/ssh/sshd_config.d/' /etc/ssh/sshd_config || echo 'ATENÇÃO: seu sshd_config não lê sshd_config.d — confira PasswordAuthentication manualmente'",
    "",
    "# 3) chave do aparelho que vai acessar este PC",
    "mkdir -p ~/.ssh && chmod 700 ~/.ssh && touch ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys",
  }
  if pubkey and pubkey ~= "" then
    lines[#lines + 1] = ("grep -qxF %s ~/.ssh/authorized_keys || echo %s >> ~/.ssh/authorized_keys"):format(vim.fn.shellescape(pubkey), vim.fn.shellescape(pubkey))
  else
    lines[#lines + 1] = "[ -s ~/.ssh/authorized_keys ] || echo 'ATENÇÃO: nenhuma chave autorizada ainda — ninguém vai conseguir entrar'"
  end
  vim.list_extend(lines, {
    "",
    "# 4) firewall: se o ufw estiver ativo, libera o SSH só para a rede local",
    "if command -v ufw >/dev/null && sudo ufw status | grep -q 'Status: active'; then",
    "  sudo ufw allow from 192.168.0.0/16 to any port 22 proto tcp",
    "  sudo ufw allow from 10.0.0.0/8 to any port 22 proto tcp",
    "fi",
    "",
    "# 5) liga",
    "sudo sshd -t",
    "sudo systemctl enable --now ssh 2>/dev/null || sudo systemctl enable --now sshd",
    ('echo; echo "Pronto. Do outro aparelho: ssh %s@%s"'):format(vim.env.USER or "usuario", lan_ip_sync()),
  })
  return table.concat(lines, "\n")
end

M.ssh_disable_script = [[
# desliga o SSH deste PC (Ubuntu recente usa ssh.socket além do serviço)
sudo systemctl disable --now ssh.socket 2>/dev/null || true
sudo systemctl disable --now ssh 2>/dev/null || true
sudo systemctl disable --now sshd 2>/dev/null || true
systemctl is-active ssh sshd 2>/dev/null; echo "SSH deste PC desligado"
]]

function M.ssh_disable(after)
  local D = require("custom.deploy")
  if vim.env.SSH_CONNECTION then
    notify("Você está conectado por SSH agora: desligar derruba esta sessão", vim.log.levels.WARN)
  end
  D.confirm_run(nil, "Desligar SSH deste PC", M.ssh_disable_script, function(code)
    if code == 0 then
      local st = read_state()
      st.ssh_until = nil
      write_state(st)
      M.items["ssh-local"] = nil
    end
    if after then
      after()
    end
  end)
end

--- <leader>kh: ligar/desligar o acesso SSH a este PC
function M.local_ssh()
  local D = require("custom.deploy")
  M.scan(function(r)
    if r.ssh and r.ssh.on then
      local extra = r.ssh.password and " — ACEITA SENHA (risco alto)" or " — só com chave"
      return vim.ui.select({ "Desligar SSH deste PC", "Endurecer (só chave, sem root)", "Autorizar a chave de outro aparelho", "Manter como está" }, {
        prompt = "SSH deste PC está LIGADO" .. extra,
      }, function(choice)
        if choice == "Desligar SSH deste PC" then
          M.ssh_disable()
        elseif choice == "Endurecer (só chave, sem root)" or choice == "Autorizar a chave de outro aparelho" then
          vim.ui.input({ prompt = "Chave pública do outro aparelho (conteúdo do .pub; Enter = nenhuma): " }, function(key)
            if key then
              D.confirm_run(nil, "SSH deste PC", ssh_enable_script(vim.trim(key)))
            end
          end)
        end
      end)
    end
    D.explain("SSH deste PC", {
      "# Permitir que outro aparelho acesse este PC por SSH",
      "",
      "Útil para usar este PC a partir do notebook/celular **na mesma rede**:",
      "terminal remoto, copiar arquivos (scp/rsync), rodar programas.",
      "",
      "O que será feito (com prévia antes):",
      "- instala o servidor SSH, se faltar;",
      "- **só chave** (sem senha, sem root) — quem não tiver a chave não entra;",
      "- com o ufw ativo, libera a porta 22 **só para a rede local**;",
      "- fica ligado pelo **prazo** que você escolher; ao vencer, o Neovim pergunta se desliga.",
      "",
      "No outro aparelho, gere a chave (`ssh-keygen -t ed25519`) e cole o conteúdo",
      "de `~/.ssh/id_ed25519.pub` quando for pedido.",
      "",
      "> Pela internet (fora da sua rede) **não** é recomendado abrir o SSH do PC de casa:",
      "> use uma VPS (`<leader>kw`) ou compartilhe só uma pasta/app (`<leader>ke`).",
    })
    vim.ui.input({ prompt = "Chave pública do outro aparelho (Enter = só as já autorizadas): " }, function(key)
      if key == nil then
        return
      end
      vim.ui.select({ { 3600, "1 hora" }, { 4 * 3600, "4 horas" }, { 24 * 3600, "1 dia" }, { false, "Até eu desligar" } }, {
        prompt = "Por quanto tempo deixar o SSH ligado?",
        format_item = function(x)
          return x[2]
        end,
      }, function(dur)
        if not dur then
          return
        end
        D.confirm_run(nil, "Ligar SSH deste PC", ssh_enable_script(vim.trim(key)), function(code)
          if code ~= 0 then
            return
          end
          local st = read_state()
          st.ssh_until = dur[1] and (os.time() + dur[1]) or nil
          write_state(st)
          M.register({
            id = "ssh-local",
            kind = "ssh-local",
            label = "SSH deste PC",
            audience = "rede local",
            risk = "medio",
            url = ("ssh %s@%s"):format(vim.env.USER or "usuario", lan_ip_sync()),
            ttl = dur[1] or nil,
            close = function()
              M.ssh_disable()
            end,
          })
        end)
      end)
    end)
  end)
end

---------------------------------------------------------------
-- Tela
---------------------------------------------------------------
local HELP = {
  "# Segurança — como ler e o que fazer",
  "",
  "| Símbolo | Risco | Quer dizer |",
  "|---|---|---|",
  "| ✖ | alto | aberto para a **internet** (ou SSH aceitando senha) |",
  "| ▲ | médio | aberto para a **rede local** (Wi-Fi) |",
  "| ● | baixo | só **neste PC** (127.0.0.1): túneis, Live Server |",
  "| ✔ | — | nada exposto |",
  "",
  "## Aberto pelo Neovim",
  "Compartilhamentos (`<leader>ke`) e o SSH deste PC (`<leader>kh`) têm **prazo**.",
  "Ao vencer, o Neovim pergunta: fechar, +30 min, +2 h ou sem prazo.",
  "**Sem resposta em 2 minutos, fecha sozinho.** Ao sair do Neovim, os",
  "compartilhamentos fecham; o SSH (serviço do sistema) é lembrado na próxima abertura.",
  "",
  "## Aberto por fora do Neovim",
  "Apps rodando em 0.0.0.0, containers publicados, SSH do sistema. O Neovim",
  "**não fecha sozinho** (podem ser seus), mas a cada 15 min verifica e **avisa**",
  "o que está aberto na rede há mais de 2 h. Aqui, `K` encerra/para (com confirmação).",
  "",
  "## Boas práticas",
  "- Compartilhe **uma pasta**, nunca a home: o Neovim recusa `~`, `/`, `~/.ssh`, `~/.config`.",
  "- Arquivos ocultos (`.env`, `.git`, `.ssh`) **nunca** são servidos, nem links que saiam da pasta.",
  "- O link tem um **código aleatório**: sem ele, a resposta é 404.",
  "- Apps em desenvolvimento: prefira `localhost`; use `--host`/0.0.0.0 só quando for mostrar.",
  "- Para algo ficar **sempre** no ar, use uma VPS (`<leader>kw`), não o seu PC.",
  "- SSH do PC: só com chave e só na rede local. Nunca redirecione a porta 22 no roteador.",
}

function M.open()
  local S = require("custom.servers")
  local D = require("custom.deploy")
  M.watch()
  local view, gen = nil, 0
  local function width()
    return math.min(120, vim.o.columns - 4)
  end
  local function fit(s, w)
    s = tostring(s or "")
    if vim.fn.strdisplaywidth(s) > w then
      s = vim.fn.strcharpart(s, 0, w - 1) .. "…"
    end
    return s .. (" "):rep(w - vim.fn.strdisplaywidth(s))
  end
  view = S.view({
    title = "Segurança · o que este PC está expondo",
    every = 10,
    fit = true,
    footer = { "x fechar", "K encerrar", "? ajuda" },
    render = function(set)
      gen = gen + 1
      local mine = gen
      local lines, items, hl = {}, {}, {}
      local function add(text, item, group)
        lines[#lines + 1] = text
        items[#lines] = item
        if group then
          hl[#hl + 1] = { #lines - 1, group }
        end
      end
      local function title(t)
        if #lines > 0 then
          add("")
        end
        add("  " .. t, nil, "Title")
      end
      local function row(icon, a, b, c, d, item, group)
        local w = width()
        add(("  %s %s %s %s %s"):format(icon, fit(a, 26), fit(b, 11), fit(c, math.max(16, w - 77)), fit(d, 30)), item, group)
      end

      -- itens do Neovim (já sabemos, sem esperar a varredura)
      local mine_items = vim.tbl_values(M.items)
      table.sort(mine_items, function(a, b)
        return a.started < b.started
      end)
      -- túneis SSH e Live Server também são do Neovim (só este PC)
      local lows = {}
      for key, t in pairs(S.active) do
        lows[#lows + 1] = { label = "túnel " .. (t.tunnel.name or key), url = ("localhost:%d"):format(t.tunnel["local"]) }
      end
      if package.loaded["custom.liveserver"] and require("custom.liveserver").port then
        lows[#lows + 1] = { label = "Live Server", url = ("localhost:%d"):format(require("custom.liveserver").port) }
      end

      local function draw(scan)
        if mine ~= gen or not (view and api.nvim_buf_is_valid(view.buf)) then
          return
        end
        lines, items, hl = {}, {}, {}
        local counts = { alto = 0, medio = 0, baixo = #lows }
        for _, e in ipairs(mine_items) do
          counts[e.risk] = counts[e.risk] + 1
        end
        if scan then
          for _ in ipairs(scan.ports) do
            counts.medio = counts.medio + 1
          end
          for _, c in ipairs(scan.containers) do
            if c.public then
              counts.medio = counts.medio + 1
            end
          end
          if scan.ssh and scan.ssh.on and not M.items["ssh-local"] then
            counts[M.risk_of_ssh(scan.ssh)] = counts[M.risk_of_ssh(scan.ssh)] + 1
          end
        end
        add(("  %s %d alto   %s %d médio   %s %d baixo%s"):format(HIGH, counts.alto, MED, counts.medio, LOW, counts.baixo, scan and "" or "   … verificando"), nil, "Comment")

        title("ABERTO PELO NEOVIM (fecha no prazo, perguntando antes)")
        if #mine_items == 0 and #lows == 0 then
          add("    nada — compartilhar pasta/app: e · SSH deste PC: h", nil, "Comment")
        end
        for _, e in ipairs(mine_items) do
          local left = M.remaining(e)
          local when = left and ("fecha em " .. M.human(left)) or "sem prazo"
          if e.hits then
            when = when .. " · " .. e.hits .. " acesso(s)"
          end
          row(M.icons[e.risk], e.label, e.audience, e.url or "", when, { kind = "mine", e = e }, HL[e.risk])
        end
        for _, l in ipairs(lows) do
          row(LOW, l.label, "só este PC", l.url, "fecha ao sair", nil, "Comment")
        end

        title("NESTE PC, ABERTO POR FORA DO NEOVIM")
        if not scan then
          add("    verificando…", nil, "Comment")
        else
          local any = false
          for _, e in ipairs(scan.ports) do
            any = true
            row(MED, ("%s (porta %d)"):format(e.proc, e.port), "rede local", table.concat(e.addrs, ", "),
              e.age and ("há " .. M.human(e.age)) or "", { kind = "port", port = e }, e.age and e.age > M.config.long_running and "DiagnosticWarn" or nil)
          end
          for _, c in ipairs(scan.containers) do
            any = true
            row(c.public and MED or LOW, "container " .. c.name, c.public and "rede" or "só este PC", c.ports ~= "" and c.ports or "sem portas", c.age,
              { kind = "container", c = c }, c.public and "DiagnosticWarn" or "Comment")
          end
          if scan.ssh and scan.ssh.on and not M.items["ssh-local"] then
            any = true
            local r = M.risk_of_ssh(scan.ssh)
            row(M.icons[r], "SSH deste PC (sistema)", "rede", scan.ssh.password and "aceita SENHA" or "só chave", "h desliga/endurece", { kind = "ssh" }, HL[r])
          end
          if not any then
            add(("  %s nada aberto na rede por outros programas"):format(OK), nil, "DiagnosticOk")
          end
        end

        title("TECLAS")
        local keys = {
          "x fechar (do Neovim)", "+ mais 30 min", "X fechar tudo do Neovim", "K encerrar processo/parar container",
          "e compartilhar pasta/app", "h SSH deste PC", "y copiar endereço", "a atualizar sozinho", "? ajuda",
        }
        local line, max = "   ", width() - 4
        for _, k in ipairs(keys) do
          local piece = (line == "   " and "" or " · ") .. k
          if vim.fn.strdisplaywidth(line .. piece) > max then
            add(line, nil, "Comment")
            line, piece = "   ", k
          end
          line = line .. piece
        end
        add(line, nil, "Comment")
        set(lines, items, hl)
      end
      draw(nil)
      M.scan(draw)
    end,
    keys = {
      { "x", function(it, v)
        if it and it.kind == "mine" then
          M.close(it.e.id, "fechado por você")
          vim.defer_fn(v.refresh, 300)
        elseif it and it.kind == "ssh" then
          M.ssh_disable(v.refresh)
        else
          notify("x fecha o que o Neovim abriu; para processos/containers use K")
        end
      end, "fechar" },
      { "+", function(it, v)
        if it and it.kind == "mine" then
          local e = it.e
          e.ttl = (M.remaining(e) and (os.time() - e.started + M.remaining(e)) or (os.time() - e.started)) + 30 * 60
          v.refresh()
        end
      end, "+30 min" },
      { "X", function(_, v)
        vim.ui.select({ "Sim, fechar tudo que o Neovim abriu", "Não" }, { prompt = "Fechar todos os compartilhamentos?" }, function(c)
          if c and c:find("^Sim") then
            M.close_all()
            v.refresh()
          end
        end)
      end, "fechar tudo" },
      { "K", function(it, v)
        if it and it.kind == "port" and it.port.pid then
          local p = it.port
          if vim.fn.confirm(("Encerrar %s (PID %d, porta %d)?"):format(p.proc, p.pid, p.port), "&Sim\n&Não", 2) == 1 then
            pcall(uv.kill, p.pid, "sigterm")
            vim.defer_fn(v.refresh, 500)
          end
        elseif it and it.kind == "container" then
          if vim.fn.confirm("Parar o container " .. it.c.name .. "?", "&Sim\n&Não", 2) == 1 then
            S.run(nil, "docker stop " .. vim.fn.shellescape(it.c.name), function(ok, _, err)
              notify(ok and ("Parado: " .. it.c.name) or err, ok and vim.log.levels.INFO or vim.log.levels.ERROR)
              v.refresh()
            end)
          end
        elseif it and it.kind == "ssh" then
          M.ssh_disable(v.refresh)
        end
      end, "encerrar" },
      { "y", function(it)
        local url = it and it.e and it.e.url
        if url then
          vim.fn.setreg("+", url)
          notify("Copiado: " .. url)
        end
      end, "copiar" },
      { "e", function() require("custom.compartilhar").open() end, "compartilhar" },
      { "h", function() M.local_ssh() end, "SSH" },
      { "?", function() D.explain("Segurança — ajuda", HELP) end, "ajuda" },
    },
  })
end

--- resumo para o Painel: {alto, medio, baixo} só do que o Neovim abriu
function M.summary()
  local c = { alto = 0, medio = 0, baixo = 0 }
  for _, e in pairs(M.items) do
    c[e.risk] = c[e.risk] + 1
  end
  return c
end

return M
