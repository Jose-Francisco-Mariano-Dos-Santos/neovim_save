------------------------------------------------------------------
-- PUBLICAR · 2) STACK DE CONTAINERS (~/stack/compose.yaml no servidor):
-- bancos (bancos_do_servidor.lua), proxy com HTTPS (Caddy ou Nginx+certbot), Cloudflare
-- Tunnel e as apps. Bancos e apps só escutam em 127.0.0.1; só o proxy
-- (80/443) fica exposto.
------------------------------------------------------------------
local M = {}
local ui = require("custom.base.avisos_e_perguntas")
local input, select = ui.input, ui.select
local Exec = require("custom.servidores.executar_com_previa")
local Comum = require("custom.servidores.publicar.dados_de_publicacao")
local Bancos = require("custom.servidores.publicar.bancos_do_servidor")
local sh = Comum.sh
local notify = ui.notifier("Servidores")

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
function M.proxied_sites(apps)
  local sites = {}
  for _, d in ipairs(apps) do
    local p = d.publish or {}
    if (p.mode == "dominio" or p.mode == "sslip") and p.domain then
      sites[#sites + 1] = { domain = p.domain, port = d.port }
    end
  end
  return sites
end

--- sites desta lista + os que já estavam no servidor e ficam (extra, do M.compare)
local function all_sites(apps, extra)
  return vim.list_extend(M.proxied_sites(apps), vim.deepcopy((extra or {}).sites or {}))
end

--- Gera os arquivos do stack de um servidor → { [caminho relativo a ~/stack] = conteúdo }
---@param extra? {sites:table[], services:{name:string, text:string}[], volumes:string[]} o que já
--- está no servidor, este PC não conhece e a pessoa quis manter
function M.stack_files(st, apps, extra)
  local files, services, volumes = {}, {}, {}
  local function svc(text)
    services[#services + 1] = text
  end

  for _, b in ipairs(Bancos.ligados(st)) do
    svc(b.servico)
    for _, v in ipairs(b.volumes) do
      volumes[#volumes + 1] = ("  %s:"):format(v)
    end
  end

  local sites = all_sites(apps, extra)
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
      local db_env, deps = Bancos.env(st, d)
      vim.list_extend(env, db_env)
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

  for _, x in ipairs((extra or {}).services or {}) do
    svc(x.text)
  end
  for _, v in ipairs((extra or {}).volumes or {}) do
    if not vim.tbl_contains(volumes, v) then
      volumes[#volumes + 1] = v
    end
  end

  local compose = { "# Gerado pelo Neovim (lua/custom/servidores/publicar). Senhas em .env (só no servidor)." }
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

--- portas públicas antigas (de quando a app era IP:porta) que já podem fechar:
--- d.fechar das apps, menos 80/443 e o que outra app ainda publica
function M.ports_to_close(apps, extra)
  local used = { [80] = true, [443] = true }
  for _, d in ipairs(apps) do
    if (d.publish or {}).mode == "ip" then
      used[d.publish.public_port or d.port] = true
    end
  end
  for _, x in ipairs((extra or {}).services or {}) do
    for p in x.text:gmatch("(%d+):%d+") do
      used[tonumber(p)] = true
    end
  end
  local out = {}
  for _, d in ipairs(apps) do
    if d.fechar and not used[d.fechar] then
      used[d.fechar] = true
      out[#out + 1] = d.fechar
    end
  end
  return out
end

--- depois de um Aplicar/deploy que deu certo: o que estava pendente foi feito
function M.applied(server_name, sent_token)
  for _, d in ipairs(Comum.deploys_of(server_name)) do
    if d.fechar then
      d.fechar = nil
      Comum.save_deploy(d)
    end
  end
  local st = Comum.stack_of(server_name)
  if sent_token and st.cf_pendente then
    st.cf_pendente = nil
    Comum.save_stack(st)
  end
end

-- token do Cloudflare digitado e ainda não gravado no servidor (só na memória)
M.cf_token = {} ---@type table<string, string>

--- falta o token? (digitado antes, mas o Aplicar/deploy não chegou a rodar)
function M.cf_missing(st)
  return st.cloudflared and st.cf_pendente and not M.cf_token[st.server] or false
end

--- pede o token do túnel → cb(). Fica "pendente" até um Aplicar/deploy dar certo.
function M.ask_cf_token(st, cb)
  Exec.explain("Cloudflare Tunnel", M.cf_explain)
  input("Token do túnel (Enter = cancelar): ", "", function(token)
    if token == "" then
      return
    end
    M.cf_token[st.server] = token
    Comum.stack_toggle(st, "cloudflared", true)
    st.cf_pendente = true
    Comum.save_stack(st)
    cb()
  end)
end

--- Script que grava os arquivos em ~/stack e sobe tudo.
--- opts.build = app a (re)construir; opts.cf_token = token novo do Cloudflare;
--- opts.extra = o que manter do servidor (M.compare)
function M.stack_script(st, apps, opts)
  opts = opts or {}
  local files = M.stack_files(st, apps, opts.extra)
  local names = vim.tbl_keys(files)
  table.sort(names)
  local out = {
    "set -e",
    'command -v sudo >/dev/null || sudo() { "$@"; } # root sem sudo instalado',
    "mkdir -p ~/stack ~/apps && cd ~/stack",
    'DC="docker compose"; docker info >/dev/null 2>&1 || DC="sudo docker compose"',
    "",
    "# senhas geradas no servidor na 1ª vez (nunca saem de lá)",
    "touch .env && chmod 600 .env",
    "rnd() { head -c 24 /dev/urandom | od -An -tx1 | tr -d ' \\n'; }",
  }
  vim.list_extend(out, Bancos.linhas_antes(st))
  if opts.cf_token then
    vim.list_extend(out, {
      "sed -i '/^CF_TUNNEL_TOKEN=/d' .env",
      "echo " .. sh("CF_TUNNEL_TOKEN=" .. opts.cf_token) .. " >> .env",
    })
  end
  vim.list_extend(out, {
    "",
    "# cópia do que está valendo, antes de trocar (ficam as 10 últimas em ~/stack/copias)",
    "if [ -f compose.yaml ]; then",
    '  C="copias/$(date +%Y%m%d-%H%M%S)"; mkdir -p "$C"; cp -p compose.yaml "$C/"',
    '  if [ -f Caddyfile ]; then cp -p Caddyfile "$C/"; fi',
    '  if [ -d nginx-src ]; then cp -Rp nginx-src "$C/"; fi',
    '  ls -1 copias | sort -r | tail -n +11 | while read -r x; do rm -rf "copias/$x"; done',
    "fi",
  })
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
  local sites = all_sites(apps, opts.extra)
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
      "  if command -v ufw >/dev/null && grep -qs '^ENABLED=yes' /etc/ufw/ufw.conf; then sudo ufw allow \"$1/tcp\"",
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

  local close = M.ports_to_close(apps, opts.extra)
  if #close > 0 then
    vim.list_extend(out, {
      "",
      "# fecha a porta pública de quando a app era IP:porta (nunca a do SSH)",
      M.CLOSE_PORT,
    })
    for _, p in ipairs(close) do
      out[#out + 1] = "fechar " .. p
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
  -- só apps em systemd e sem proxy: não há container, e o Docker nem precisa existir lá
  local has_services = files["compose.yaml"]:find("\nservices:\n") ~= nil
  if not has_services then
    vim.list_extend(out, {
      "# nenhum container nesta stack: só tira os que tenham ficado de antes",
      "if command -v docker >/dev/null; then $DC down --remove-orphans || true; fi",
    })
    if opts.check then
      vim.list_extend(out, M.check_lines(opts.check, st))
    end
    return table.concat(out, "\n")
  end
  if opts.build then
    out[#out + 1] = "$DC build " .. opts.build
  end
  vim.list_extend(out, Bancos.linhas_criar(st, apps, sh))
  vim.list_extend(out, {
    "SVCS=",
    "for s in $($DC config --services); do",
    '  if [ -d ~/apps/"$s" ] && [ ! -f ~/apps/"$s"/Dockerfile ]; then echo "aviso: $s ainda sem código em ~/apps/$s (faça o deploy dela)"; continue; fi',
    '  SVCS="$SVCS $s"',
    "done",
    '# sem nenhum nome, o "up" subiria todas, inclusive as que ainda não têm código',
    'if [ -n "$SVCS" ]; then',
    "  $DC up -d --remove-orphans $SVCS",
    'else echo "nenhum container pronto para subir"; fi',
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
  if st.proxy and #sites > 0 then
    vim.list_extend(out, {
      "if grep -qsiE '^[[:space:]]*Port[[:space:]]+443([[:space:]]|$)' /etc/ssh/sshd_config /etc/ssh/sshd_config.d/*.conf; then",
      '  echo; echo "AVISO: o SSH deste servidor está na porta 443, a mesma do HTTPS: o proxy não consegue atender. Tire /etc/ssh/sshd_config.d/01-porta-443.conf e recarregue o SSH (deixe outra sessão aberta)."',
      "fi",
    })
  end
  if st.cloudflared then
    out[#out + 1] =
      "grep -q '^CF_TUNNEL_TOKEN=.' .env || echo 'AVISO: falta o token do Cloudflare Tunnel em ~/stack/.env: desmarque e marque o túnel em <leader>kx para informar de novo'"
  end
  if opts.check then
    vim.list_extend(out, M.check_lines(opts.check, st))
  end
  return table.concat(out, "\n")
end

--- função de shell `fechar PORTA`: tira a liberação do firewall, menos a do SSH
M.CLOSE_PORT = [[fechar() {
  for p in 22 $(cat /etc/ssh/sshd_config /etc/ssh/sshd_config.d/*.conf 2>/dev/null | awk 'tolower($1)=="port"{print $2}') $(echo "$SSH_CONNECTION" | awk '{print $4}'); do
    if [ "$p" = "$1" ]; then echo "a porta $1 é a do SSH: continua aberta"; return 0; fi
  done
  if command -v ufw >/dev/null && grep -qs '^ENABLED=yes' /etc/ufw/ufw.conf; then sudo ufw delete allow "$1/tcp" || true
  elif systemctl is-active --quiet firewalld; then { sudo firewall-cmd -q --permanent --remove-port="$1/tcp" && sudo firewall-cmd -q --reload; } || true
  elif [ -f /etc/iptables/rules.v4 ]; then
    { sudo iptables -D INPUT -p tcp --dport "$1" -m conntrack --ctstate NEW -j ACCEPT 2>/dev/null && sudo netfilter-persistent save; } || true
  fi
}]]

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

---------------------------------------------------------------
-- O que já está no servidor × a lista deste PC. O "up --remove-orphans" remove
-- todo container fora do compose.yaml: sem comparar, uma app só tirada da
-- lista (ou publicada por outro PC) sairia do ar sem aviso.
---------------------------------------------------------------
--- serviços e volumes de um compose.yaml → { {name, text, deps} }, linhas dos volumes
function M.parse_compose(text)
  local services, volumes = {}, {}
  local section, indent, current
  for _, line in ipairs(vim.split(text or "", "\r?\n")) do
    local top = line:match("^([%w_-]+):")
    if top then
      section, indent, current = top, nil, nil
    elseif section == "services" and line:find("%S") and not line:match("^%s*#") then
      local spaces = #line:match("^ *")
      indent = indent or spaces
      local name = spaces == indent and line:match("^%s*[\"']?([%w_.-]+)[\"']?:")
      if name then
        current = { name = name, lines = {} }
        services[#services + 1] = current
      end
      if current then
        -- sempre 2 espaços, como o arquivo gerado (um compose à mão pode usar 4)
        current.lines[#current.lines + 1] = "  " .. line:sub(indent + 1)
      end
    elseif section == "volumes" and line:find("%S") and not line:match("^%s*#") then
      indent = indent or #line:match("^ *")
      volumes[#volumes + 1] = "  " .. line:sub(indent + 1)
    end
  end
  for _, s in ipairs(services) do
    s.text = table.concat(s.lines, "\n")
    s.lines = nil
    s.deps = {}
    for dep in (s.text:match("depends_on: %[([^%]]*)%]") or ""):gmatch("[%w_.-]+") do
      s.deps[#s.deps + 1] = dep
    end
  end
  return services, volumes
end

--- sites nas configs do proxy (Caddyfile, ou os .http.conf do Nginx) → { {domain, port} }
function M.parse_sites(text)
  local out, domain = {}, nil
  for line in (text or ""):gmatch("[^\r\n]+") do
    domain = line:match("^([%w.-]+%.[%w.-]+) {") or line:match("^%s*server_name ([%w.-]+);") or domain
    local port = line:match("reverse_proxy 127%.0%.0%.1:(%d+)") or line:match("proxy_pass http://127%.0%.0%.1:(%d+)")
    if domain and port then
      out[#out + 1] = { domain = domain, port = tonumber(port) }
      domain = nil
    end
  end
  return out
end

-- separadores que não aparecem nos arquivos; "containers=ok" = deu para perguntar ao Docker
local SNAPSHOT = [[cd ~/stack 2>/dev/null || exit 0
cat compose.yaml 2>/dev/null; echo; echo '@@nvim-sites'
if grep -qs '^  nginx:' compose.yaml; then cat nginx-src/*.http.conf 2>/dev/null; else cat Caddyfile 2>/dev/null; fi
echo; echo '@@nvim-containers'
D=docker; docker info >/dev/null 2>&1 || D="sudo -n docker"
$D ps -a --filter label=com.docker.compose.project=stack --format '{{.Label "com.docker.compose.service"}}' 2>/dev/null && echo containers=ok
true]]
M.snapshot_script = SNAPSHOT

--- O que o próximo Aplicar tiraria do servidor → itens para o ui.marcar
--- ("marcado" = fica). `removed` = app que acabou de ser desligada.
function M.leftovers(snapshot, st, apps, removed)
  local compose, rest = snapshot:match("^(.-)\n@@nvim%-sites\n(.*)$")
  if not compose then
    return {}, {}
  end
  local sites_text, running_text = rest:match("^(.-)\n@@nvim%-containers\n(.*)$")
  local services, volumes = M.parse_compose(compose)
  local running = running_text:find("containers=ok", 1, true) and {} or nil
  if running then
    for line in running_text:gmatch("[^\r\n]+") do
      running[line] = true
    end
  end
  local novo = {}
  for _, s in ipairs((M.parse_compose(M.stack_files(st, apps)["compose.yaml"]))) do
    novo[s.name] = true
  end
  local proxies = { caddy = true, nginx = true, certbot = true }
  local tirar = st.tirar or {} -- desmarcado aqui de propósito: já começa em "SAI"
  local items = {}
  for _, s in ipairs(services) do
    local gone = novo[s.name] or (running and not running[s.name]) or (removed and removed.name == s.name)
    if not gone then
      local b = Bancos.por_id[s.name]
      if b then
        items[#items + 1] = {
          texto = ("banco %s (se sair, os dados ficam no volume)"):format(b.nome),
          marcado = not tirar[s.name],
          banco = s.name,
        }
      elseif s.name == "cloudflared" then
        items[#items + 1] = { texto = "Cloudflare Tunnel", marcado = not tirar.cloudflared, cloudflared = true }
      elseif proxies[s.name] then
        -- caddy ↔ nginx é troca, não perda; o certbot acompanha o nginx
        if not st.proxy and s.name ~= "certbot" then
          items[#items + 1] = {
            texto = ("proxy %s (sem ele, os sites com domínio saem do ar)"):format(s.name),
            marcado = st.proxy == nil,
            proxy = s.name,
          }
        end
      else
        items[#items + 1] = { texto = "app " .. s.name, marcado = true, service = s }
      end
    end
  end
  -- site de porta conhecida = app desta lista que mudou de endereço
  local ports, domains = {}, {}
  for _, d in ipairs(vim.list_extend({ removed }, apps)) do
    ports[d.port] = true
  end
  for _, s in ipairs(M.proxied_sites(apps)) do
    domains[s.domain] = true
  end
  for _, s in ipairs(M.parse_sites(sites_text)) do
    if not ports[s.port] and not domains[s.domain] then
      items[#items + 1] = { texto = ("site %s (porta %d)"):format(s.domain, s.port), marcado = true, site = s }
    end
  end
  return items, volumes
end

--- transforma os itens marcados em mudanças na stack (o que este PC sabe gerar)
--- e em `extra` (o que é copiado do servidor como está) → st, extra
function M.keep(items, volumes, st)
  st = vim.deepcopy(st)
  local extra = { services = {}, sites = {}, volumes = {} }
  local changed = false
  for _, it in ipairs(items) do
    if it.marcado then
      if it.banco then
        Comum.stack_toggle(st, it.banco, true)
        changed = true
      elseif it.cloudflared then
        Comum.stack_toggle(st, "cloudflared", true)
        changed = true
      elseif it.proxy then
        st.proxy, changed = it.proxy, true
      elseif it.site then
        extra.sites[#extra.sites + 1] = it.site
      elseif it.service then
        extra.services[#extra.services + 1] = it.service
      end
    end
  end
  for _, s in ipairs(extra.services) do
    for _, dep in ipairs(s.deps) do
      if Bancos.por_id[dep] and not st[dep] then
        Comum.stack_toggle(st, dep, true)
        changed = true
        notify(("%s fica: a app %s depende dele"):format(Bancos.por_id[dep].nome, s.name), vim.log.levels.WARN)
      end
    end
  end
  if #extra.services > 0 then
    extra.volumes = volumes
  end
  return st, extra, changed
end

--- Compara com o servidor antes de aplicar e pergunta o que fazer com o que
--- sairia de lá → cb(stack, extra). Esc cancela.
---@param opts {removed?:table}
function M.compare(server, st, apps, opts, cb)
  require("custom.servidores.ssh").run(server, SNAPSHOT, function(ok, out, err)
    if not ok then
      return ui.ask_yes(
        ("Não consegui ver o que já roda em %s (%s). Aplicar sem comparar? Apps que não estão nesta lista sairiam do ar."):format(
          server.name,
          vim.trim(err)
        ),
        function()
          cb(st, {})
        end,
        true
      )
    end
    local items, volumes = M.leftovers(out, st, apps, opts.removed)
    if #items == 0 then
      return cb(st, {})
    end
    ui.marcar(
      items,
      ("Já está em %s, mas não na lista deste PC. O que fica?"):format(server.name),
      { sim = "fica", nao = "SAI" },
      function()
        local kept, extra, changed = M.keep(items, volumes, st)
        if changed then
          Comum.save_stack(kept)
        end
        cb(kept, extra)
      end
    )
  end)
end

--- aplica o stack do servidor (compara → prévia → terminal).
--- opts.removed = app recém-desligada (não perguntar por ela)
function M.apply_stack(server, opts, after)
  opts = opts or {}
  local apps = Comum.deploys_of(server.name)
  local stack = Comum.stack_of(server.name)
  if M.cf_missing(stack) then
    return M.ask_cf_token(stack, function()
      M.apply_stack(server, opts, after)
    end)
  end
  local token = M.cf_token[server.name]
  M.compare(server, stack, apps, opts, function(st, extra)
    Exec.confirm_run(
      server,
      "Aplicar stack",
      M.stack_script(st, apps, { cf_token = token, extra = extra }),
      Exec.finished("Stack", function(done)
        if done then
          M.cf_token[server.name] = nil
          M.applied(server.name, token ~= nil)
        end
        if after then
          after(done)
        end
      end),
      {
        "Grava ~/stack (compose.yaml e configs do proxy) e sobe os containers.",
        "Senhas ficam em ~/stack/.env no servidor; a versão anterior dos arquivos, em ~/stack/copias.",
      }
    )
  end)
end

function M.choose_proxy(st, cb)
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
        Comum.save_stack(st)
        cb()
      end)
    end
  )
end

M.cf_explain = {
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

--- Lista de marcar os bancos do servidor. Marcar só grava a escolha neste PC:
--- nada muda no servidor até o ▶ Aplicar.
function M.bancos_menu(srv)
  local st = Comum.stack_of(srv.name)
  local largura = 0
  for _, b in ipairs(Bancos.lista) do
    largura = math.max(largura, vim.fn.strdisplaywidth(b.nome))
  end
  local items = {}
  for _, b in ipairs(Bancos.lista) do
    local nome = b.nome .. (" "):rep(largura - vim.fn.strdisplaywidth(b.nome))
    items[#items + 1] = {
      ("[%s] %s  porta %-5d%s"):format(st[b.id] and "x" or " ", nome, b.porta, b.aviso and ("  " .. b.aviso) or ""),
      function()
        Comum.stack_toggle(st, b.id, not st[b.id])
        Comum.save_stack(st)
        if st[b.id] and b.nota then
          notify(b.nota)
        elseif not st[b.id] then
          local usam = {}
          for _, d in ipairs(Comum.deploys_of(srv.name)) do
            -- app antiga (sem lista de bancos) usa todos os ligados
            if d.mode ~= "systemd" and (d.bancos == nil or vim.tbl_contains(d.bancos, b.id)) then
              usam[#usam + 1] = d.name
            end
          end
          if #usam > 0 then
            notify(
              ("%s desmarcado, mas %s usa(m) este banco: depois do Aplicar a app fica sem ele. Os dados continuam no volume."):format(
                b.nome,
                table.concat(usam, ", ")
              ),
              vim.log.levels.WARN
            )
          end
        end
        M.bancos_menu(srv)
      end,
    }
  end
  items[#items + 1] = {
    "← Voltar (as mudanças valem no ▶ Aplicar)",
    function()
      M.stack_menu(srv)
    end,
  }
  select(items, "Bancos de dados · " .. srv.name, function(x)
    return x[1]
  end, function(x)
    x[2]()
  end)
end

--- bancos que dá para abrir: cada banco ligado × cada banco de app dentro dele
function M.bancos_abriveis(st, apps)
  local out = {}
  for _, b in ipairs(Bancos.ligados(st)) do
    local nomes = { "app" }
    for _, d in ipairs(apps) do
      local n = Bancos.nome_do_banco(d)
      if d.bancos and vim.tbl_contains(d.bancos, b.id) and not vim.tbl_contains(nomes, n) then
        nomes[#nomes + 1] = n
      end
    end
    for _, n in ipairs(b.compartilhado and { "app" } or nomes) do
      out[#out + 1] = { banco = b, nome = n }
    end
  end
  return out
end

--- Guarda a conexão na lista do <leader>Dd e abre na tela do banco (lazysql,
--- dblab, vi-mongo, iredis). A senha fica só na memória desta sessão, nunca em arquivo.
function M.registrar_no_editor(nome, url)
  require("custom.codigo.banco_de_dados").from_stack(nome, url)
end

--- Abre um banco do servidor no editor: túnel SSH + senha lida no servidor + <leader>D
function M.abrir_banco(srv)
  local st = Comum.stack_of(srv.name)
  local opcoes = M.bancos_abriveis(st, Comum.deploys_of(srv.name))
  if #opcoes == 0 then
    return notify("Nenhum banco ligado neste servidor: marque em “Bancos de dados” e aplique", vim.log.levels.WARN)
  end
  select(opcoes, "Abrir no editor · " .. srv.name, function(x)
    return x.banco.compartilhado and x.banco.nome or ("%s · banco %s"):format(x.banco.nome, x.nome)
  end, function(x)
    local b = x.banco
    local cliente = b.cliente
    -- os outros abrem numa tela (lazysql, dblab…), que avisa se faltar
    if b.terminal and vim.fn.executable(cliente) == 0 then
      return notify(
        ("Falta o cliente “%s” neste PC: instale pelo :DevCheck (grupo Back-end)"):format(cliente),
        vim.log.levels.ERROR
      )
    end
    local Tuneis = require("custom.servidores.tuneis_ssh")
    local aberto = Tuneis.find(srv.name, b.porta)
    local porta = aberto and aberto["local"] or Tuneis.free_port(b.porta + 10000)
    local function abrir(senha)
      -- no Oracle cada app é um usuário; o compartilhado é o usuário "app"
      if b.terminal then
        return require("custom.servidores.ssh").term(
          nil,
          b.terminal(x.nome, porta, senha),
          b.nome .. " · " .. srv.name
        )
      end
      M.registrar_no_editor(("%s · %s · %s"):format(srv.name, b.id, x.nome), b.editor(x.nome, porta, senha))
    end
    require("custom.servidores.ssh").run(
      srv,
      ("grep '^%s=' ~/stack/.env | cut -d= -f2-"):format(b.segredo),
      function(ok, out, err)
        local senha = vim.trim(out)
        if not ok or senha == "" then
          return notify(
            ("Não achei a senha do %s em ~/stack/.env: o banco já foi aplicado (▶ Aplicar)?\n%s"):format(
              b.nome,
              vim.trim(err)
            ),
            vim.log.levels.ERROR
          )
        end
        if aberto then
          return abrir(senha)
        end
        Tuneis.tunnel_start({
          name = ("%s %s"):format(srv.name, b.id),
          server = srv.name,
          ["local"] = porta,
          remote_host = "127.0.0.1",
          remote = b.porta,
        }, function(up)
          if up then
            abrir(senha)
          end
        end)
      end
    )
  end)
end

--- Menu do stack de um servidor
function M.stack_menu(server)
  Comum.with_server(server, function(srv)
    local st = Comum.stack_of(srv.name)
    local on = function(b)
      return b and "[x] " or "[ ] "
    end
    local items = {
      {
        "Bancos de dados: " .. Bancos.resumo(st) .. " (trocar)",
        function()
          M.bancos_menu(srv)
        end,
      },
      {
        "Abrir um banco no editor (túnel + <leader>D)",
        function()
          M.abrir_banco(srv)
        end,
      },
      {
        "Proxy/HTTPS: " .. (st.proxy or "nenhum") .. " (trocar)",
        function()
          select(
            { { "caddy", "Caddy (HTTPS automático)" }, { "nginx", "Nginx + certbot" }, { false, "Nenhum" } },
            "Proxy",
            function(x)
              return x[2]
            end,
            function(x)
              local function trocar()
                st.proxy = x[1] -- false = escolhido "Nenhum" (nil = nunca escolhido)
                Comum.save_stack(st)
                M.stack_menu(srv)
              end
              local sites = M.proxied_sites(Comum.deploys_of(srv.name))
              if x[1] or #sites == 0 then
                return trocar()
              end
              ui.ask_yes(
                ("Sem proxy, saem do ar no próximo Aplicar: %s. Continuar?"):format(
                  table.concat(
                    vim.tbl_map(function(s)
                      return s.domain
                    end, sites),
                    ", "
                  )
                ),
                trocar,
                true
              )
            end
          )
        end,
      },
      {
        "E-mail do Let's Encrypt: " .. ((st.email or "") ~= "" and st.email or "(nenhum)"),
        function()
          input("E-mail: ", st.email or "", function(v)
            st.email = v
            Comum.save_stack(st)
            M.stack_menu(srv)
          end)
        end,
      },
      {
        on(st.cloudflared) .. "Cloudflare Tunnel (publicar sem abrir portas)",
        function()
          if st.cloudflared then
            Comum.stack_toggle(st, "cloudflared", false)
            st.cf_pendente = nil
            Comum.save_stack(st)
            return M.stack_menu(srv)
          end
          M.ask_cf_token(st, function()
            M.apply_stack(srv)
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
          Exec.run_script(
            srv,
            "cd ~/stack && { docker compose ps 2>/dev/null || sudo docker compose ps; }; echo; df -h / | tail -1",
            "docker compose ps"
          )
        end,
      },
      {
        "Logs ao vivo (todos)",
        function()
          Exec.run_script(
            srv,
            "cd ~/stack && { docker compose logs -f --tail 100 2>/dev/null || sudo docker compose logs -f --tail 100; }",
            "logs"
          )
        end,
      },
      {
        "Ver senhas (~/stack/.env)",
        function()
          Exec.run_script(srv, "cat ~/stack/.env; echo; read -rp 'Enter para fechar'", ".env")
        end,
      },
    }
    local apps = Comum.deploys_of(srv.name)
    for _, d in ipairs(apps) do
      items[#items + 1] = {
        ("  app %s → %s"):format(d.name, M.url(d, srv)),
        function()
          require("custom.servidores.publicar").deploy_menu(d)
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

return M
