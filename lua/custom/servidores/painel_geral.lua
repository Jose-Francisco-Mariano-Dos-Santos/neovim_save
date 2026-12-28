------------------------------------------------------------------
-- PAINEL (<leader>ks): uma tela com tudo o que está no ar.
--
--   SERVIDORES       cadastrados, se respondem e quantos containers rodam
--   APPS PUBLICADAS  onde e como cada app está publicada, e se responde
--   ESTE PC          o que outros aparelhos da rede local (Wi-Fi) conseguem
--                    abrir: http://<IP da rede>:<porta>
--   TÚNEIS/MONITOR   túneis SSH e checagens
--
-- Os status são buscados em paralelo e a tela vai se completando sozinha.
-- <CR> abre a ação do item; o rodapé mostra as outras teclas.
------------------------------------------------------------------
local Dados = require("custom.servidores.dados_salvos")
local Servidores = require("custom.servidores")
local Lista = require("custom.base.janela_de_lista")
local Monitor = require("custom.servidores.monitor")
local Remotos = require("custom.servidores.gerenciar_servidores")
local Ssh = require("custom.servidores.ssh")
local Tuneis = require("custom.servidores.tuneis_ssh")
local O = require("custom.base.sistema_operacional") -- Linux / macOS / Windows
local M = {}

local ON, OFF, WARN, WAIT, PRIV = "●", "○", "◐", "…", "◌"

local notify = require("custom.base.avisos_e_perguntas").notifier("Painel")

--- texto com largura fixa (conta acentos/ícones pela largura na tela)
local function fit(s, w)
  s = tostring(s or "")
  if vim.fn.strdisplaywidth(s) > w then
    s = vim.fn.strcharpart(s, 0, w - 1) .. "…"
  end
  return s .. (" "):rep(w - vim.fn.strdisplaywidth(s))
end

--- largura útil da janela (a mesma de servers.view)
local function win_width()
  return math.min(120, vim.o.columns - 4)
end

--- erro do curl/ssh em português curto
local function friendly(detail)
  detail = tostring(detail or "")
  local code = tonumber(detail:match("curl: %((%d+)%)"))
  local map = {
    [6] = "DNS não resolve",
    [7] = "conexão recusada",
    [28] = "sem resposta",
    [35] = "erro de HTTPS",
    [60] = "certificado inválido",
  }
  if code then
    return map[code] or ("erro de rede (curl " .. code .. ")")
  end
  return (detail:gsub("\n.*", ""))
end

local MODE_LABEL = {
  dominio = "domínio+HTTPS",
  sslip = "sslip.io+HTTPS",
  cloudflare = "Cloudflare",
  ip = "IP:porta",
  privado = "privado",
}

-- processos do sistema que não interessam na lista "este PC"
local SYSTEM_PROCS = {
  ["systemd-resolve"] = true,
  cupsd = true,
  ["cups-browsed"] = true,
  containerd = true,
  ["avahi-daemon"] = true,
  dnsmasq = true,
  ["systemd"] = true,
  sshd = true,
  ["kdeconnectd"] = true,
  -- macOS / Windows
  rapportd = true,
  ControlCenter = true,
  launchd = true,
  mDNSResponder = true,
  sharingd = true,
  System = true,
  svchost = true,
  lsass = true,
  wininit = true,
  services = true,
  spoolsv = true,
}

-- script remoto: containers rodando e todos (nomes), com ou sem sudo
local REMOTE_DOCKER = [[
D="docker"; docker ps >/dev/null 2>&1 || D="sudo -n docker"
if ! $D ps >/dev/null 2>&1; then command -v docker >/dev/null && echo "SEMACESSO" || echo "SEMDOCKER"; exit 0; fi
$D ps --format 'RUN {{.Names}}'
$D ps -a --format 'ALL {{.Names}}'
]]

--- o container é desta app? ("stack-api-1" é da api; "stack-minha-api-1" não)
function M.is_app_container(container, app)
  return container == app or container:match("^stack[-_](.+)[-_]%d+$") == app
end

--- estado que a tela desenha (vai sendo preenchido pelas coletas)
local function new_state()
  local data = Dados.load()
  return {
    servers = Dados.servers(data),
    deploys = data.deploys,
    tunnels = data.tunnels,
    checks = data.checks,
    srv = {}, -- nome -> {status, detail, running={}, all={}}
    app = {}, -- nome@servidor -> {ok, detail}
    lan = nil, -- {ip, ifname}
    ports = nil, -- lista de portas deste PC
    docker = nil, -- {running, all} local
  }
end

local function app_key(d)
  return d.name .. "@" .. d.server
end

--- monta as linhas a partir do estado
local function draw(st)
  local lines, items, hl = {}, {}, {}
  local function add(text, item, group)
    lines[#lines + 1] = text
    if item then
      items[#lines] = item
    end
    if group then
      hl[#hl + 1] = { #lines - 1, group }
    end
  end
  local function title(text)
    if #lines > 0 then
      add("")
    end
    add("  " .. text, nil, "Title")
  end

  -- resumo
  local up, cont = 0, 0
  for _, s in ipairs(st.servers) do
    local r = st.srv[s.name]
    if r and r.status == "on" then
      up = up + 1
      cont = cont + #r.running
    end
  end
  add(
    ("  %d servidor(es) · %d no ar · %d container(s) rodando · %d app(s) publicada(s)"):format(
      #st.servers,
      up,
      cont,
      #st.deploys
    ),
    nil,
    "Comment"
  )
  add(
    ("  %s no ar   %s fora   %s atenção   %s verificando   %s privado"):format(ON, OFF, WARN, WAIT, PRIV),
    nil,
    "Comment"
  )

  -- servidores
  title(("SERVIDORES (%d)"):format(#st.servers))
  if #st.servers == 0 then
    add("    nenhum cadastrado — tecla n para adicionar (ou v para criar uma VPS na Oracle)", nil, "Comment")
  end
  for _, s in ipairs(st.servers) do
    local r = st.srv[s.name]
    local icon, detail, group = WAIT, "verificando…", nil
    if r then
      if r.status == "on" then
        icon, group = ON, "DiagnosticOk"
        if r.docker == "SEMDOCKER" then
          detail = "no ar · sem Docker (b = preparar servidor)"
        elseif r.docker == "SEMACESSO" then
          detail = "no ar · Docker sem permissão (relogue ou use sudo)"
        else
          detail = ("no ar · %d de %d container(s) rodando"):format(#r.running, #r.all)
          if #r.all > #r.running then
            group = "DiagnosticWarn"
            icon = WARN
          end
        end
      elseif r.status == "nokey" then
        icon, group, detail = WARN, "DiagnosticWarn", "SSH responde, mas sem chave (Enter → Copiar minha chave)"
      elseif r.status == "error" then
        icon, group, detail = WARN, "DiagnosticWarn", "a porta do SSH atende, mas: " .. r.why
      else
        -- o motivo (outra rede, porta fechada, DNS...) em vez de só "fora do ar"
        icon, group, detail =
          OFF, "DiagnosticError", "fora do ar: " .. Ssh.ssh_error_hint(s, r.err or "timed out", true)
      end
    end
    local who = (s.user and (s.user .. "@") or "") .. (s.host or s.alias or "?")
    add(
      ("  %s %s %s %s"):format(icon, fit(s.name, 16), fit(who, 28), fit(detail, win_width() - 51)),
      { kind = "server", server = s },
      group
    )
  end

  -- apps
  title(("APPS PUBLICADAS (%d)"):format(#st.deploys))
  if #st.deploys == 0 then
    add("    nenhuma — abra um projeto e aperte w (ou <leader>kw) para publicar", nil, "Comment")
  end
  for _, d in ipairs(st.deploys) do
    local server = Dados.server_by_name(d.server)
    local mode = (d.publish or {}).mode or "privado"
    local url = require("custom.servidores.publicar.containers_do_servidor").url(d, server)
    if mode == "privado" then
      url = ("localhost:%d via túnel (t)"):format(d.port)
    end
    local srv = st.srv[d.server]
    local running
    if srv and srv.running then
      for _, n in ipairs(srv.running) do
        if M.is_app_container(n, d.name) then
          running = true
        end
      end
    end
    local r = st.app[app_key(d)]
    local icon, state, group = WAIT, "verificando…", nil
    if not server then
      icon, group, state = OFF, "DiagnosticError", "sem servidor (d)"
    elseif mode == "privado" then
      icon, group = PRIV, "Comment"
      state = d.mode == "systemd" and "systemd"
        or (running and "container rodando" or (srv and srv.status == "on" and "container parado" or "—"))
    elseif r then
      icon, group, state = r.ok and ON or OFF, r.ok and "DiagnosticOk" or "DiagnosticError", friendly(r.detail)
    end
    if mode ~= "privado" and d.mode ~= "systemd" and srv and srv.status == "on" and not running then
      state = "container parado"
      icon, group = OFF, "DiagnosticError"
    end
    -- colunas: nome 12 · onde 24 · endereço (o que sobrar) · estado 18
    local url_w = math.max(16, win_width() - 4 - 13 - 25 - 19 - 1)
    add(
      ("  %s %s %s %s %s"):format(
        icon,
        fit(d.name, 12),
        fit(d.server .. " · " .. MODE_LABEL[mode], 24),
        fit(url, url_w),
        fit(state, 18)
      ),
      { kind = "app", deploy = d, url = url:match("^https?://") and url or nil },
      group
    )
  end

  -- este PC
  local ip = st.lan and st.lan.ip
  title(
    not ip and "ESTE PC NA REDE LOCAL"
      or (st.lan.vpn and "ESTE PC NA VPN, SEM REDE LOCAL (%s · %s)" or "ESTE PC NA REDE LOCAL (%s · %s)"):format(
        ip,
        st.lan.ifname
      )
  )
  if st.ports_err then
    add("    ⚠ " .. st.ports_err, nil, "DiagnosticWarn")
  elseif not st.ports then
    add("    verificando…", nil, "Comment")
  else
    local shown = 0
    for _, e in ipairs(st.ports) do
      -- sem nome de processo e só local = coisa interna de outro usuário: esconde
      local hidden = SYSTEM_PROCS[e.proc or ""] or (not e.proc and e.exp == "local")
      if e.proto == "tcp" and e.port >= 1024 and not hidden then
        shown = shown + 1
        local proc = fit(e.proc or "?", 14)
        if e.exp == "local" then
          add(
            ("  %s %s %s só neste PC (127.0.0.1) — o celular não vê · ? explica"):format(
              WARN,
              fit(e.port, 6),
              proc
            ),
            { kind = "port", port = e },
            "DiagnosticWarn"
          )
        else
          local url = ("http://%s:%d"):format(ip or "IP", e.port)
          add(
            ("  %s %s %s %s aberto na rede"):format(ON, fit(e.port, 6), proc, fit(url, 30)),
            { kind = "port", port = e, url = url },
            "DiagnosticOk"
          )
        end
      end
    end
    if shown == 0 then
      add("    nenhum programa seu escutando agora (rode a app: <leader>rr)", nil, "Comment")
    end
  end
  if st.docker then
    add(("    Docker aqui: %d de %d container(s) rodando"):format(#st.docker.running, #st.docker.all), nil, "Comment")
  end

  -- segurança (o que o Neovim abriu; detalhes e o resto em <leader>kz)
  local sec = package.loaded["custom.servidores.seguranca.acessos_abertos"]
    and require("custom.servidores.seguranca.acessos_abertos")
  if sec then
    local c = sec.summary()
    local total = c.alto + c.medio + c.baixo
    title("SEGURANÇA")
    if total == 0 then
      add(
        win_width() >= 86 and "  ✔ nada compartilhado pelo Neovim agora · z tela de segurança · e compartilhar"
          or "  ✔ nada compartilhado pelo Neovim · z segurança · e compartilhar",
        { kind = "security" },
        "DiagnosticOk"
      )
    else
      add(
        ("  ✖ %d alto · ▲ %d médio · ● %d baixo compartilhado(s) pelo Neovim · z ver e fechar"):format(
          c.alto,
          c.medio,
          c.baixo
        ),
        { kind = "security" },
        c.alto > 0 and "DiagnosticError" or "DiagnosticWarn"
      )
    end
  end

  -- túneis e monitor
  title("TÚNEIS SSH E MONITOR")
  if #st.tunnels == 0 and not next(Tuneis.active) then
    add("    nenhum túnel salvo (t = túneis)", nil, "Comment")
  end
  for _, t in ipairs(st.tunnels) do
    local on = Tuneis.active[("%s:%d"):format(t.server, t["local"])] ~= nil
    add(
      ("  %s %s localhost:%-6d → %s %s:%d"):format(
        on and ON or OFF,
        fit(t.name or "túnel", 14),
        t["local"],
        t.server,
        t.remote_host or "127.0.0.1",
        t.remote
      ),
      { kind = "tunnel", tunnel = t },
      on and "DiagnosticOk" or "Comment"
    )
  end
  local down = 0
  for _, r in pairs(Monitor.results) do
    if not r.ok then
      down = down + 1
    end
  end
  add(
    ("  %s monitor %s · %d checagem(ns)%s"):format(
      Monitor.monitor_running() and ON or OFF,
      Monitor.monitor_running() and "ligado" or "desligado",
      #st.checks,
      down > 0 and (" · " .. down .. " fora") or ""
    ),
    { kind = "monitor" },
    down > 0 and "DiagnosticError" or "Comment"
  )

  -- legenda das teclas (quebra conforme a largura, nunca passa da borda)
  title("TECLAS")
  local keys = {
    "<CR> ação no item",
    "o abrir no navegador",
    "y copiar endereço",
    "l liberar porta na rede local",
    "d remover",
    "n novo servidor",
    "v criar VPS (Oracle)",
    "w publicar o projeto atual",
    "x containers",
    "t túneis",
    "z segurança",
    "e compartilhar",
    "m menu completo",
    "a atualizar sozinho",
    "? ajuda",
  }
  local line, max = "   ", win_width() - 4
  for _, k in ipairs(keys) do
    local piece = (line == "   " and "" or " · ") .. k
    if vim.fn.strdisplaywidth(line .. piece) > max then
      add(line, nil, "Comment")
      line, piece = "   ", k
    end
    line = line .. piece
  end
  add(line, nil, "Comment")
  return lines, items, hl
end

--- por que o SSH falhou → "off" (nem a porta atende) | "nokey" | "error", motivo
function M.ssh_problem(server, err, port_ok)
  if not port_ok then
    return "off"
  elseif (err or ""):find("Permission denied", 1, true) then
    return "nokey"
  end
  local why = Ssh.ssh_error_hint(server, err, true)
  if why == "falha no SSH" then -- sem tradução: a mensagem do próprio ssh
    why = vim.trim((err or ""):gsub("%(falha no SSH%)", "")):match("[^\n]+") or why
  end
  return "error", why
end

--- dispara todas as coletas; cada resultado redesenha a tela
local function collect(st, redraw)
  -- servidores: docker ps via ssh (BatchMode); se o ssh falhar, testa a porta
  for _, s in ipairs(st.servers) do
    Ssh.run(s, REMOTE_DOCKER, function(ok, out, err)
      if ok then
        local r = { status = "on", running = {}, all = {} }
        for line in out:gmatch("[^\n]+") do
          local k, name = line:match("^(%u+) (.+)$")
          if k == "RUN" then
            r.running[#r.running + 1] = name
          elseif k == "ALL" then
            r.all[#r.all + 1] = name
          elseif line:match("^SEM") then
            r.docker = vim.trim(line)
          end
        end
        st.srv[s.name] = r
        return redraw()
      end
      -- sem acesso: a porta SSH responde? (então falta a chave)
      if not s.host then
        st.srv[s.name] = { status = "off", running = {}, all = {}, err = err }
        return redraw()
      end
      Monitor.check(("%s:%s"):format(s.host, s.port or 22), function(port_ok)
        local status, why = M.ssh_problem(s, err, port_ok)
        st.srv[s.name] = { status = status, why = why, running = {}, all = {}, err = err }
        redraw()
      end)
    end)
  end
  -- apps: responde no endereço público?
  for _, d in ipairs(st.deploys) do
    local mode = (d.publish or {}).mode
    local server = Dados.server_by_name(d.server)
    local url = require("custom.servidores.publicar.containers_do_servidor").url(d, server)
    if server and mode ~= "privado" and url:match("^https?://") then
      Monitor.check(url, function(ok, detail)
        -- 4xx = a app respondeu (ex: API sem página em "/" dá 404): está no ar.
        -- 5xx continua fora (502 = o proxy está de pé, mas a app atrás dele não)
        local code = tonumber(tostring(detail):match("^HTTP (%d+)$"))
        if not ok and code and code >= 400 and code < 500 then
          ok, detail = true, ("no ar (HTTP %d)"):format(code)
        end
        st.app[app_key(d)] = { ok = ok, detail = detail }
        redraw()
      end)
    elseif mode == "cloudflare" then
      st.app[app_key(d)] = { ok = true, detail = "defina o hostname no painel da Cloudflare" }
    end
  end
  -- este PC: IP da rede, portas e containers locais (funciona em Linux, macOS e Windows)
  local ip, ifname, vpn = O.lan_ip()
  st.lan = ip and { ip = ip, ifname = ifname, vpn = vpn } or nil
  O.listening_ports(function(list, err)
    st.ports, st.ports_err = list, err
    redraw()
  end)
  local function names(args, cb)
    local ok = pcall(
      vim.system,
      args,
      { text = true },
      vim.schedule_wrap(function(res)
        local list = {}
        for line in (res.code == 0 and res.stdout or ""):gmatch("[^\r\n]+") do
          list[#list + 1] = line
        end
        cb(res.code == 0 and list or nil)
      end)
    )
    if not ok then
      cb(nil) -- sem docker neste PC
    end
  end
  names({ "docker", "ps", "--format", "{{.Names}}" }, function(running)
    if not running then
      return
    end
    names({ "docker", "ps", "-a", "--format", "{{.Names}}" }, function(all)
      st.docker = { running = running, all = all or running }
      redraw()
    end)
  end)
end

---------------------------------------------------------------
-- Ajuda: rede local e formas de publicar
---------------------------------------------------------------
local HELP = {
  "# Painel de servidores — como ler",
  "",
  "| Ícone | Significa |",
  "|---|---|",
  "| ● | no ar / respondendo |",
  "| ○ | fora do ar, parado ou sem resposta |",
  "| ◐ | atenção: responde, mas falta algo (chave SSH, container parado, só localhost) |",
  "| … | ainda verificando |",
  "| ◌ | privado: não fica exposto, acesse por túnel SSH |",
  "",
  "## Mostrar uma app deste PC para o celular / outro PC (mesma rede Wi-Fi)",
  "",
  "1. Rode a app normalmente (`<leader>rr`).",
  "2. Ela aparece em **ESTE PC NA REDE LOCAL**:",
  "   - `●  http://192.168.x.x:5173  aberto na rede` → abra esse endereço no celular.",
  "   - `◐  só neste PC (127.0.0.1)` → a app só escuta em localhost. Faça ela escutar em **0.0.0.0**:",
  "",
  "| Projeto | Como |",
  "|---|---|",
  "| Vite (React, Vue, Svelte) | `npm run dev -- --host` |",
  "| Next.js | `next dev -H 0.0.0.0` |",
  "| Angular | `ng serve --host 0.0.0.0` |",
  '| Express/Fastify/Nest | `app.listen(port, "0.0.0.0")` (Express já é 0.0.0.0 por padrão) |',
  "| Spring Boot | já escuta em todas (ou `server.address=0.0.0.0`) |",
  "| Go | `:8080` (sem `localhost` na frente) |",
  "| Python | `flask run --host 0.0.0.0` · `uvicorn app:app --host 0.0.0.0` |",
  "",
  "3. Não abriu no celular? O firewall deste PC pode estar bloqueando:",
  "   selecione a porta e aperte **l** (libera só para a rede local: 192.168.0.0/16, 10.0.0.0/8 e 172.16.0.0/12).",
  "4. Celular e PC precisam estar na **mesma rede** (Wi-Fi de visitante costuma isolar aparelhos).",
  "",
  "## Formas de publicar numa VPS (w = publicar o projeto atual)",
  "",
  "| Forma | Endereço | Quando usar |",
  "|---|---|---|",
  "| domínio + HTTPS | `https://api.seusite.com` | produção (crie o registro A apontando para o IP) |",
  "| sslip.io | `https://app.1-2-3-4.sslip.io` | HTTPS hoje, sem comprar domínio |",
  "| Cloudflare Tunnel | seu subdomínio na Cloudflare | zero portas abertas no servidor |",
  "| IP:porta | `http://IP-DO-SERVIDOR:9000` | teste rápido; sem HTTPS; na Oracle libere a porta na Security List |",
  "| privado | `localhost:<porta>` via túnel (t) | painel interno, banco, desenvolvimento |",
  "",
  "",
  "## Remover o que está fora do ar (d)",
  "",
  "| Item | O que o d faz |",
  "|---|---|",
  "| app | escolhe: só tirar da lista · desligar no servidor · desligar e apagar ~/apps/<nome> |",
  "| servidor | tira da lista com as apps e túneis dele (nada é apagado no servidor) |",
  "| host do ~/.ssh/config | só oculta do painel (volte a mostrar em `:Servers ocultos`) |",
  "",
  "Para desligar as apps de verdade, remova cada app (d → desligar) **antes** do servidor.",
  "",
  "Detalhes: docs/guias/06-publicar.md e docs/guias/07-gerenciar.md (:Guias).",
}

--- libera uma porta deste PC só para a rede local (ufw · Firewall do Windows · macOS explica)
local function allow_lan(e)
  local Exec = require("custom.servidores.executar_com_previa")
  local Oracle = require("custom.servidores.publicar.oracle_cloud")
  local Publicar = require("custom.servidores.publicar")
  local Stack = require("custom.servidores.publicar.containers_do_servidor")
  local script, admin, note = O.firewall_allow_lan(e.port)
  if not script then
    return Exec.explain("Firewall do " .. O.name, { "# Porta " .. e.port .. " na rede local", "", note })
  end
  Exec.confirm_run(
    nil,
    "Liberar porta " .. e.port .. " na rede local",
    script,
    nil,
    { note, "Só aparelhos da rede local; a internet continua bloqueada." },
    { admin = admin }
  )
end

---------------------------------------------------------------
-- Tela
---------------------------------------------------------------
function M.open()
  local Exec = require("custom.servidores.executar_com_previa")
  local Oracle = require("custom.servidores.publicar.oracle_cloud")
  local Publicar = require("custom.servidores.publicar")
  local Stack = require("custom.servidores.publicar.containers_do_servidor")
  require("custom.servidores.seguranca.acessos_abertos") -- resumo "SEGURANÇA" do painel
  local view, gen = nil, 0
  view = Lista.view({
    title = "Painel · servidores, apps e rede",
    every = 30,
    fit = true,
    footer = { "<CR> ação", "? ajuda" },
    render = function(set)
      gen = gen + 1
      local mine, st = gen, new_state()
      local function redraw()
        -- resultados de uma atualização antiga não sobrescrevem a nova
        if mine == gen and view and vim.api.nvim_buf_is_valid(view.buf) then
          set(draw(st))
        end
      end
      set(draw(st))
      collect(st, redraw)
    end,
    keys = {
      {
        "<CR>",
        function(it, v)
          if not it then
            return
          end
          if it.kind == "server" then
            Remotos.server_menu(it.server)
          elseif it.kind == "app" then
            Publicar.deploy_menu(it.deploy)
          elseif it.kind == "port" then
            if it.url then
              vim.fn.setreg("+", it.url)
              notify("Copiado: " .. it.url .. " — abra no celular (mesma rede Wi-Fi)")
            else
              Exec.explain("Rede local", HELP)
            end
          elseif it.kind == "tunnel" then
            local on = Tuneis.active[("%s:%d"):format(it.tunnel.server, it.tunnel["local"])]
            if on then
              Tuneis.tunnel_stop(it.tunnel)
            else
              Tuneis.tunnel_start(it.tunnel)
            end
            vim.defer_fn(v.refresh, 800)
          elseif it.kind == "security" then
            require("custom.servidores.seguranca").open()
          elseif it.kind == "monitor" then
            Monitor.monitor_toggle()
            vim.defer_fn(v.refresh, 300)
          end
        end,
        "ação",
      },
      {
        "o",
        function(it)
          if it and it.url and it.url:match("^https?://") then
            vim.ui.open(it.url)
          end
        end,
        "navegador",
      },
      {
        "y",
        function(it)
          if it and it.url then
            vim.fn.setreg("+", it.url)
            notify("Copiado: " .. it.url)
          end
        end,
        "copiar",
      },
      {
        "l",
        function(it)
          if it and it.kind == "port" then
            allow_lan(it.port)
          else
            notify("Selecione uma porta em ESTE PC NA REDE LOCAL")
          end
        end,
        "liberar na rede",
      },
      {
        "d",
        function(it, v)
          if it and it.kind == "server" then
            Remotos.remove_server(it.server, v.refresh)
          elseif it and it.kind == "app" then
            Publicar.remove(it.deploy, v.refresh)
          else
            notify("Selecione um servidor ou uma app para remover")
          end
        end,
        "remover",
      },
      {
        "n",
        function()
          Remotos.add_server()
        end,
        "servidor",
      },
      {
        "v",
        function()
          Oracle.oci_create()
        end,
        "VPS",
      },
      {
        "w",
        function()
          Publicar.project()
        end,
        "publicar",
      },
      {
        "x",
        function(it)
          Stack.stack_menu(it and it.server)
        end,
        "containers",
      },
      {
        "t",
        function()
          Tuneis.tunnels_view()
        end,
        "túneis",
      },
      {
        "m",
        function()
          Servidores.open()
        end,
        "menu",
      },
      {
        "z",
        function()
          require("custom.servidores.seguranca").open()
        end,
        "segurança",
      },
      {
        "e",
        function()
          require("custom.servidores.compartilhar").open()
        end,
        "compartilhar",
      },
      {
        "?",
        function()
          Exec.explain("Painel — ajuda", HELP)
        end,
        "ajuda",
      },
    },
  })
end

return M
