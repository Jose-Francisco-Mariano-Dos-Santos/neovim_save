------------------------------------------------------------------
-- PUBLICAR (<leader>kw): levar o projeto atual para um servidor e deixá-lo
-- no ar — por IP:porta, domínio (sslip.io ou seu), ou Cloudflare Tunnel.
-- Envia o código (~/apps/<nome>), sobe no Docker (ou systemd) e confere
-- se responde de verdade.
--
-- Partes (lua/custom/servidores/publicar/):
--   init.lua                    este fluxo: projeto atual → servidor (deploy, remover)
--   preparar_servidor.lua       1) preparar um servidor novo (segurança + Docker)
--   containers_do_servidor.lua  2) containers do servidor (bancos, proxy/HTTPS)
--   bancos_do_servidor.lua      os bancos da stack e o banco próprio de cada app
--   oracle_cloud.lua            criar VPS grátis na Oracle Cloud / abrir portas
--   dados_de_publicacao.lua     dados de stack/deploy no servers.json
-- Prévia editável + terminal: ../executar_com_previa.lua
--
-- servers.json ganha:
--   "deploys": [{ "name": "api", "server": "vps", "dir": "/home/eu/api", "mode": "docker",
--                 "port": 3000, "publish": { "mode": "sslip", "domain": "api.1-2-3-4.sslip.io" } }]
--   "stacks":  [{ "server": "vps", "proxy": "caddy", "email": "", "postgres": true, "redis": false,
--                 "cloudflared": false }]
-- Senhas dos bancos e o token do Cloudflare ficam só no servidor, em ~/stack/.env.
------------------------------------------------------------------
local M = {}
local api = vim.api
local O = require("custom.base.sistema_operacional") -- Linux / macOS / Windows
local ui = require("custom.base.avisos_e_perguntas")
local ask_yes, input, select = ui.ask_yes, ui.input, ui.select
local Dados = require("custom.servidores.dados_salvos")
local Remotos = require("custom.servidores.gerenciar_servidores")
local Ssh = require("custom.servidores.ssh")
local Exec = require("custom.servidores.executar_com_previa")
local Comum = require("custom.servidores.publicar.dados_de_publicacao")
local Bancos = require("custom.servidores.publicar.bancos_do_servidor")
local sh, where = Comum.sh, Comum.where
local notify = require("custom.base.avisos_e_perguntas").notifier("Deploy")

-- 3) PUBLICAR / DEPLOY do projeto atual
---------------------------------------------------------------
function M.project_root()
  local file = api.nvim_buf_get_name(0)
  local start = file ~= "" and file or vim.fn.getcwd()
  local found = vim.fs.root(start, {
    "package.json",
    "pom.xml",
    "build.gradle",
    "build.gradle.kts",
    "go.mod",
    "Cargo.toml",
    "composer.json",
    "pyproject.toml",
    "requirements.txt",
    "Dockerfile",
    ".git",
  })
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

function M.project_kind(dir)
  local has = function(f)
    return vim.uv.fs_stat(dir .. "/" .. f) ~= nil
  end
  -- Laravel antes de Node: projetos Laravel também têm package.json (Vite)
  if has("artisan") and has("composer.json") then
    return "laravel", 8080
  elseif has("package.json") then
    return "node", 3000
  elseif has("pom.xml") then
    return "maven", 8080
  elseif has("build.gradle") or has("build.gradle.kts") then
    return "gradle", 8080
  elseif has("go.mod") then
    return "go", 8080
  elseif has("requirements.txt") or has("pyproject.toml") then
    return "python", 8000
  elseif has("index.html") then
    return "static", 8080 -- site estático (HTML/CSS/JS puro)
  end
  return nil, 8080
end

local dockerfiles = {
  node = [[
# Node: instala, faz o build (se existir) e roda "npm start"
FROM node:24-alpine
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
FROM maven:3.9-eclipse-temurin-25 AS build
WORKDIR /app
COPY pom.xml .
RUN mvn -q -B dependency:go-offline
COPY src ./src
RUN mvn -q -B package -DskipTests

FROM eclipse-temurin:25-jre
WORKDIR /app
COPY --from=build /app/target/*.jar app.jar
EXPOSE %d
ENTRYPOINT ["java", "-jar", "app.jar"]
]],
  gradle = [[
# Java (Gradle): build com JDK, roda com JRE
FROM gradle:9-jdk25 AS build
WORKDIR /app
COPY . .
RUN gradle -q bootJar -x test || gradle -q build -x test
RUN cp "$(find build/libs -name '*.jar' ! -name '*-plain.jar' | head -1)" app.jar

FROM eclipse-temurin:25-jre
WORKDIR /app
COPY --from=build /app/app.jar app.jar
EXPOSE %d
ENTRYPOINT ["java", "-jar", "app.jar"]
]],
  go = [[
# Go: binário estático numa imagem mínima
FROM golang:1.27-alpine AS build
WORKDIR /src
COPY go.* ./
RUN go mod download
COPY . .
RUN CGO_ENABLED=0 go build -o /app .

FROM alpine:3
COPY --from=build /app /app
EXPOSE %d
ENTRYPOINT ["/app"]
]],
  python = [[
# Python: FastAPI/Flask/Django pelo que estiver nas dependências (confira o CMD)
FROM python:3.13-slim
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1 PIP_NO_CACHE_DIR=1
WORKDIR /app
COPY . .
RUN if [ -f requirements.txt ]; then pip install -r requirements.txt; else pip install .; fi
RUN useradd -r app
USER app
EXPOSE %d
CMD __PYTHON_CMD__
]],
  laravel = [[
# Laravel: PHP 8.4-FPM + Caddy no mesmo container, sem root
FROM composer:2 AS vendor
WORKDIR /app
COPY composer.json composer.lock ./
RUN composer install --no-dev --no-scripts --no-autoloader --prefer-dist --no-interaction --ignore-platform-reqs
COPY . .
RUN composer dump-autoload --optimize --no-dev

# PHP 8.4 já compilado (pacotes do Alpine): sem docker-php-ext-install, que
# compila tudo e leva muitos minutos
FROM alpine:3.24
RUN apk add --no-cache caddy php84 php84-fpm php84-pdo_mysql php84-opcache php84-mbstring \
      php84-openssl php84-tokenizer php84-xml php84-dom php84-ctype php84-fileinfo php84-session \
      php84-curl php84-phar php84-iconv php84-simplexml php84-xmlwriter php84-bcmath php84-intl \
 && ln -sf /usr/bin/php84 /usr/bin/php \
 && adduser -D -H -h /var/www app \
 && sed -i 's|^;*error_log = .*|error_log = /tmp/php-fpm.log|' /etc/php84/php-fpm.conf \
 && sed -i 's|^user = .*|;user = app|; s|^group = .*|;group = app|' /etc/php84/php-fpm.d/www.conf \
 && printf ':%d {\n\troot * /var/www/public\n\tencode zstd gzip\n\tphp_fastcgi 127.0.0.1:9000\n\tfile_server\n}\n' > /etc/caddy/Caddyfile
WORKDIR /var/www
COPY --from=vendor --chown=app:app /app /var/www
# sem root: FPM, Caddy e artisan como "app" (logs e cache com o dono certo)
ENV XDG_DATA_HOME=/tmp/caddy XDG_CONFIG_HOME=/tmp/caddy
USER app
EXPOSE %d
HEALTHCHECK --interval=15s --timeout=3s --start-period=20s CMD wget -qO- http://127.0.0.1:%d/up >/dev/null || exit 1
CMD ["sh", "-c", "php artisan config:cache && php artisan migrate --force && php-fpm84 -D && exec caddy run --config /etc/caddy/Caddyfile"]
]],
  static = [[
# Site estático (HTML/CSS/JS): o Caddy serve a pasta na porta da app
FROM caddy:2-alpine
COPY . /srv
EXPOSE %d
CMD ["caddy", "file-server", "--root", "/srv", "--listen", ":%d"]
]],
}

local dockerignore = "node_modules\n.git\ntarget\nbuild\ndist\n.env\n*.log\n__pycache__\n.venv\nvendor\n"

--- CMD do Dockerfile Python pelo framework das dependências → texto JSON
function M.python_cmd(dir, port)
  local deps = ""
  for _, f in ipairs({ "requirements.txt", "pyproject.toml" }) do
    local h = io.open(dir .. "/" .. f)
    if h then
      deps = deps .. h:read("*a"):lower()
      h:close()
    end
  end
  local has = function(f)
    return vim.uv.fs_stat(dir .. "/" .. f) ~= nil
  end
  local bind = "0.0.0.0:" .. port
  if deps:find("fastapi") then
    -- app/main.py (estrutura comum) ou main.py na raiz
    local mod = has("app/main.py") and "app.main:app" or "main:app"
    return ('["uvicorn", "%s", "--host", "0.0.0.0", "--port", "%d"]'):format(mod, port)
  elseif has("manage.py") then
    local wsgi = vim.fs.find("wsgi.py", { path = dir, limit = 1, type = "file" })[1]
    local mod = wsgi and vim.fs.basename(vim.fs.dirname(wsgi)) .. ".wsgi" or "config.wsgi"
    return ('["gunicorn", "-b", "%s", "%s"]'):format(bind, mod)
  elseif deps:find("flask") then
    return ('["gunicorn", "-b", "%s", "app:app"]'):format(bind)
  end
  return '["python", "main.py"]'
end

--- Garante um Dockerfile no projeto (oferece criar pelo tipo detectado)
local function ensure_dockerfile(d, cb)
  if vim.uv.fs_stat(d.dir .. "/Dockerfile") then
    return cb()
  end
  local kind = M.project_kind(d.dir)
  if not kind then
    notify(
      ("Sem Dockerfile em %s e o tipo de projeto não foi reconhecido (Node, Maven, Gradle, Go, Python, Laravel ou site com index.html). Crie um Dockerfile nessa pasta (há modelos em templates/docker)"):format(
        vim.fn.fnamemodify(d.dir, ":~")
      ),
      vim.log.levels.WARN
    )
    return
  end
  ask_yes(("O projeto não tem Dockerfile. Criar um para %s?"):format(kind), function()
    local f = assert(io.open(d.dir .. "/Dockerfile", "w"))
    -- a porta pode aparecer mais de uma vez (EXPOSE e --listen)
    local text = dockerfiles[kind]:gsub("%%d", tostring(d.port))
    if kind == "python" then
      text = text:gsub("__PYTHON_CMD__", M.python_cmd(d.dir, d.port))
    end
    f:write(text)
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
      Exec.explain("DNS de " .. domain, {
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

--- nome.1-2-3-4.sslip.io: HTTPS sem domínio próprio (precisa do IPv4 do servidor)
function M.sslip(name, server)
  local ip = server.host or ""
  if not ip:match("^%d+%.%d+%.%d+%.%d+$") then
    return nil
  end
  return ("%s.%s.sslip.io"):format(name, ip:gsub("%.", "-"))
end

--- domínio digitado (aceita colar com https:// ou /caminho) → ok, motivo
function M.check_domain(text)
  local host = text:gsub("^%a+://", ""):gsub("/.*$", "")
  if host == "" then
    return false, "Domínio vazio: digite o endereço (ex: api.meusite.com.br)"
  elseif host:match("^%d+%.%d+%.%d+%.%d+$") then
    return false, "Isso é um IP, não um domínio: para usar o IP escolha “IP:porta” ou “sslip.io”"
  elseif not host:match("^[%w-]+%.[%w.-]*%a$") or host:find("%.%.") then
    return false, ("Domínio inválido: “%s” — ex: api.meusite.com.br (sem espaços)"):format(text)
  end
  return true
end

--- Pergunta como publicar → cb(publish)
local function choose_publish(d, server, cb)
  local st = Comum.stack_of(server.name)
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
        ui.input_valid(
          "Domínio (ex: api.meusite.com.br): ",
          (d.publish or {}).domain or "",
          M.check_domain,
          function(domain)
            domain = domain:gsub("^%a+://", ""):gsub("/.*$", ""):lower()
            require("custom.servidores.publicar.containers_do_servidor").choose_proxy(st, function()
              check_dns(domain, server, function()
                cb({ mode = mode, domain = domain })
              end)
            end)
          end
        )
      elseif mode == "sslip" then
        local domain = M.sslip(d.name, server)
        if not domain then
          return notify(
            "sslip.io precisa do IP do servidor no campo host (hoje: " .. tostring(server.host) .. ")",
            vim.log.levels.ERROR
          )
        end
        require("custom.servidores.publicar.containers_do_servidor").choose_proxy(st, function()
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
        Exec.explain("Cloudflare Tunnel", require("custom.servidores.publicar.containers_do_servidor").cf_explain)
        input("Token do túnel (Enter = cancelar): ", "", function(token)
          if token == "" then
            return
          end
          st.cloudflared = true
          Comum.save_stack(st)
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
        local function check(p)
          local port = ui.valid_port(p, 1)
          if not port then
            return false, "Porta inválida: “" .. p .. "” — use um número de 1 a 65535 (ex: 8080)"
          elseif port == require("custom.servidores.publicar.preparar_servidor").ssh_port(server) then
            return false, ("A porta %d é a do SSH deste servidor: escolha outra (ex: 8080)"):format(port)
          elseif
            (port == 80 or port == 443)
            and st.proxy
            and #require("custom.servidores.publicar.containers_do_servidor").proxied_sites(
                Comum.deploys_of(server.name)
              )
              > 0
          then
            return false, ("A porta %d já é do proxy (%s) deste servidor: escolha outra"):format(port, st.proxy)
          end
          for _, x in ipairs(Comum.deploys_of(server.name)) do
            local xp = x.publish or {}
            if x.name ~= d.name and xp.mode == "ip" and (xp.public_port or x.port) == port then
              return false, ("A porta %d já é usada por %s neste servidor: escolha outra"):format(port, x.name)
            end
          end
          return true
        end
        ui.input_valid("Porta pública: ", tostring((d.publish or {}).public_port or d.port), check, function(p)
          cb({ mode = mode, public_port = ui.valid_port(p) })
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
  Ssh.run(server, "mkdir -p " .. dest, function(ok, _, err)
    if not ok then
      return fail(err)
    end
    if O.has("rsync") and not O.is_win then
      -- BatchMode: sem pedir senha/confirmação escondido em segundo plano
      -- (sem chave, falha na hora com a mensagem do ssh)
      local base = Ssh.ssh_base(server, { batch = true })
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
      vim.list_extend(Ssh.ssh_base(server, { batch = true }), { remote }),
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

function M.systemd_script(d)
  local exec = (d.exec or ""):gsub("'", [['"'"']])
  -- o heredoc abaixo não tem aspas (precisa expandir $N/$D/$U): escapa $, ` e \
  -- do comando para ele chegar intacto (ex: --port $PORT); % é especial no systemd
  exec = exec:gsub("[\\$`]", "\\%0"):gsub("%%", "%%%%")
  return table.concat({
    "set -e",
    'command -v sudo >/dev/null || sudo() { "$@"; } # root sem sudo instalado',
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
    if Dados.is_private(server.host) then
      return ("%s é IP de rede local: só abre nesta rede (para a internet use um VPS, Cloudflare Tunnel ou redirecionamento de porta no roteador)"):format(
        tostring(server.host)
      )
    end
    return ("a porta %d está fechada por fora: firewall do provedor (Oracle: Security List → menu do servidor → Oracle Cloud: abrir portas)"):format(
      p.public_port or d.port
    )
  elseif curl_rc == 6 then
    return "o domínio ainda não resolve (DNS): crie o registro A → "
      .. tostring(server.host)
      .. " e espere propagar"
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
  local url = require("custom.servidores.publicar.containers_do_servidor").url(d, server)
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
  local server = Dados.server_by_name(d.server)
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
    local st = Comum.stack_of(server.name)
    local apps = Comum.deploys_of(server.name)
    local remote
    if d.mode == "systemd" then
      -- o stack continua cuidando do proxy/HTTPS das apps systemd
      remote = M.systemd_script(d)
        .. "\n\n# proxy / stack\n"
        .. require("custom.servidores.publicar.containers_do_servidor").stack_script(
          st,
          apps,
          { cf_token = M._cf_token, check = d }
        )
    else
      remote = require("custom.servidores.publicar.containers_do_servidor").stack_script(
        st,
        apps,
        { build = d.name, cf_token = M._cf_token, check = d }
      )
    end
    M._cf_token = nil
    Exec.preview({
      title = "Deploy " .. d.name .. where(server),
      script = remote,
      note = {
        "Deploy de " .. d.name .. " → " .. require("custom.servidores.publicar.containers_do_servidor").url(
          d,
          server
        ),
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
            local hint = Ssh.ssh_error_hint(server, err)
            return notify(
              "Falha ao enviar o código:\n"
                .. vim.trim(tostring(err))
                .. (hint ~= "falha no SSH" and ("\n→ " .. hint) or ""),
              vim.log.levels.ERROR
            )
          end
          Exec.run_script(
            server,
            text,
            "deploy " .. d.name,
            Exec.finished("Deploy " .. d.name, function(done)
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
  Ssh.ensure_reachable(server, function(s)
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

--- bancos que o projeto parece usar, pelo compose.yaml dele (as imagens dos serviços)
function M.guess_dbs(dir)
  local imagens = {
    postgres = "image:%s*postgres",
    mysql = "image:%s*mysql",
    oracle = "image:%s*[%w%./-]*oracle",
    sqlserver = "image:%s*[%w%./-]*mssql",
    mongodb = "image:%s*mongo",
    cassandra = "image:%s*cassandra",
    redis = "image:%s*redis",
  }
  local text = ""
  for _, name in ipairs({ "compose.yaml", "compose.yml", "docker-compose.yml", "docker-compose.yaml" }) do
    local f = io.open(dir .. "/" .. name)
    if f then
      text = f:read("*a")
      f:close()
      break
    end
  end
  local out = {}
  for _, b in ipairs(Bancos.lista) do
    if text:find(imagens[b.id]) then
      out[#out + 1] = b.id
    end
  end
  return out
end

--- Lista de marcar: os bancos da stack que ESTA app usa → cb(lista de ids).
--- A app recebe só as variáveis deles e ganha um banco próprio com o nome dela.
function M.choose_dbs(d, marcados, cb)
  local set = {}
  for _, id in ipairs(marcados) do
    set[id] = true
  end
  local function menu()
    local items = {}
    for _, b in ipairs(Bancos.lista) do
      items[#items + 1] = { b.id, ("[%s] %s"):format(set[b.id] and "x" or " ", b.nome) }
    end
    items[#items + 1] = { false, "▶ Continuar" }
    select(
      items,
      ("Bancos que %s usa (banco próprio: %s)"):format(d.name, Bancos.nome_do_banco({ name = d.name, bancos = {} })),
      function(x)
        return x[2]
      end,
      function(x)
        if x[1] then
          set[x[1]] = not set[x[1]] or nil
          return menu()
        end
        local ids = {}
        for _, b in ipairs(Bancos.lista) do
          if set[b.id] then
            ids[#ids + 1] = b.id
          end
        end
        cb(ids)
      end
    )
  end
  menu()
end

--- grava os bancos da app e liga na stack do servidor os que faltavam
function M.set_dbs(d, ids)
  d.bancos = ids
  local st = Comum.stack_of(d.server)
  local novos = {}
  for _, id in ipairs(ids) do
    if not st[id] then
      st[id] = true
      novos[#novos + 1] = Bancos.por_id[id].nome
    end
  end
  if #novos > 0 then
    Comum.save_stack(st)
    notify(("%s ligado na stack de %s (sobe no próximo deploy)"):format(table.concat(novos, ", "), d.server))
    for _, id in ipairs(ids) do
      local b = Bancos.por_id[id]
      if b.nota and vim.tbl_contains(novos, b.nome) then
        notify(b.nota)
      end
    end
  end
end

--- Cria a configuração de deploy do projeto (assistente)
local function new_deploy(dir)
  if vim.fs.normalize(dir) == vim.fs.normalize(vim.fn.expand("~")) then
    return notify(
      "O projeto seria a sua pasta pessoal inteira: abra um arquivo do site/projeto (ex: o index.html) e tente de novo",
      vim.log.levels.ERROR
    )
  end
  local kind, port = M.project_kind(dir)
  local function check_name(name)
    if not name:match("^[a-z0-9][a-z0-9-]*$") then
      return false,
        ("Nome inválido: “%s” — use só letras minúsculas, números e hífen (ex: %s)"):format(
          name,
          M.app_name(name)
        )
    end
    return true
  end
  local function ask_name(default, server)
    ui.input_valid(
      ("Nome da app (pasta %s): "):format(vim.fn.fnamemodify(dir, ":~")),
      default,
      check_name,
      function(name)
        local function with_server(s)
          -- outro projeto com o mesmo nome no mesmo servidor: o deploy de um
          -- sobrescreveria o outro (mesma pasta ~/apps/<nome> e mesmo container)
          for _, x in ipairs(Comum.deploys_of(s.name)) do
            if x.name == name and x.dir ~= dir then
              notify(
                ("Já existe a app %s em %s (de %s): escolha outro nome"):format(
                  name,
                  s.name,
                  vim.fn.fnamemodify(x.dir or "?", ":~")
                ),
                vim.log.levels.WARN
              )
              return ask_name(name .. "-2", s)
            end
          end
          M._new_deploy_rest(dir, kind, port, name, s)
        end
        if server then
          return with_server(server)
        end
        Remotos.pick_server(with_server)
      end
    )
  end
  ask_name(M.app_name(dir))
end

--- resto do assistente (depois de nome e servidor)
function M._new_deploy_rest(dir, kind, port, name, server)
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
      ui.input_port("Porta em que a app escuta: ", port, function(p)
        local d = { name = name, server = server.name, dir = dir, mode = m[1], port = p, kind = kind }
        local function finish()
          choose_publish(d, server, function(publish)
            d.publish = publish
            Comum.save_deploy(d)
            notify(
              ("Deploy de %s salvo → %s"):format(
                name,
                require("custom.servidores.publicar.containers_do_servidor").url(d, server)
              )
            )
            ask_yes("Fazer o primeiro deploy agora?", function()
              M.deploy(d)
            end)
          end)
        end
        local publicar = finish
        if m[1] == "docker" and kind == "static" then
          d.bancos = {} -- site só de arquivos: não pergunta
        elseif m[1] == "docker" then
          finish = function()
            M.choose_dbs(d, M.guess_dbs(dir), function(ids)
              M.set_dbs(d, ids)
              publicar()
            end)
          end
        end
        if m[1] == "systemd" then
          local exec = ({
            node = "npm start",
            maven = "java -jar target/*.jar",
            gradle = "java -jar build/libs/*.jar",
            go = "./" .. name,
          })[kind] or ""
          ui.input_valid("Comando para iniciar (no servidor, dentro de ~/apps/" .. name .. "): ", exec, function(e)
            if e == "" then
              return false, "Comando vazio: diga como a app inicia (ex: npm start, python3 app.py, ./servidor)"
            end
            return true
          end, function(e)
            d.exec = e
            finish()
          end)
        else
          finish()
        end
      end, { why = "a porta que o seu código abre, ex: 3000 no Node, 8080 no Spring" })
    end
  )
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
    for _, x in ipairs(Comum.deploys_of(d.server)) do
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
      "if command -v ufw >/dev/null && grep -qs '^ENABLED=yes' /etc/ufw/ufw.conf; then sudo ufw delete allow \"$P/tcp\" || true",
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
  local server = Dados.server_by_name(d.server)
  local p = d.publish or {}
  local proxied = p.mode == "dominio" or p.mode == "sslip" or p.mode == "cloudflare"
  local function forget()
    Comum.remove_deploy(d)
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
    Exec.confirm_run(
      server,
      "Desligar " .. d.name,
      M.remove_script(d, wipe),
      Exec.finished("Desligar " .. d.name, function(ok)
        if not ok then
          return
        end
        forget()
        if proxied then
          ask_yes("Atualizar o proxy do servidor (tirar o endereço de " .. d.name .. ")?", function()
            require("custom.servidores.publicar.containers_do_servidor").apply_stack(server)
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
  local server = Dados.server_by_name(d.server)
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
            Remotos.add_server()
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
  local url = require("custom.servidores.publicar.containers_do_servidor").url(d, server)
  -- sudo: o usuário criado no "Preparar" não está no grupo que lê o journal
  local logs = d.mode == "systemd" and ('$([ "$(id -u)" = 0 ] || echo sudo) journalctl -u %s -f -n 200'):format(d.name)
    or ("cd ~/stack && { docker compose logs -f --tail 200 %s 2>/dev/null || sudo docker compose logs -f --tail 200 %s; }"):format(
      d.name,
      d.name
    )
  local bancos_item = {
    "Bancos desta app: "
      .. (d.bancos == nil and "todos os da stack, banco compartilhado “app”" or (#d.bancos == 0 and "nenhum" or table.concat(
        vim.tbl_map(function(id)
          return Bancos.por_id[id] and Bancos.por_id[id].nome or id
        end, d.bancos),
        ", "
      )))
      .. " (trocar)",
    function()
      if d.bancos == nil then
        notify(
          ("Hoje %s usa o banco compartilhado “app”. Ao escolher os bancos ela passa a usar um banco próprio (“%s”), que começa vazio; os dados antigos continuam no banco “app”."):format(
            d.name,
            Bancos.nome_do_banco({ name = d.name, bancos = {} })
          ),
          vim.log.levels.WARN
        )
      end
      M.choose_dbs(d, d.bancos or M.guess_dbs(d.dir or ""), function(ids)
        M.set_dbs(d, ids)
        Comum.save_deploy(d)
        notify("Bancos de " .. d.name .. " salvos: valem no próximo ▶ Deploy")
        M.deploy_menu(d)
      end)
    end,
  }

  local items = {
    {
      "▶ Deploy agora (enviar código e reiniciar)",
      function()
        M.deploy(d)
      end,
    },
    {
      "Logs ao vivo",
      function()
        Exec.run_script(server, logs, "logs " .. d.name)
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
          Comum.save_deploy(d)
          ask_yes("Aplicar agora (atualiza o proxy no servidor)?", function()
            require("custom.servidores.publicar.containers_do_servidor").apply_stack(server, { cf_token = M._cf_token })
            M._cf_token = nil
          end)
        end)
      end,
    },
    {
      "Editar .env de produção (no servidor)",
      function()
        Exec.run_script(server, ("${EDITOR:-nano} ~/apps/%s/.env"):format(d.name), ".env " .. d.name)
      end,
    },
    {
      "Remover (só da lista, ou desligando no servidor)",
      function()
        M.remove(d)
      end,
    },
  }
  if d.mode ~= "systemd" then
    table.insert(items, 5, bancos_item)
  end
  select(items, ("%s → %s (%s)"):format(d.name, d.server, d.mode), function(x)
    return x[1]
  end, function(x)
    x[2]()
  end)
end

--- <leader>kw: deploy do projeto atual (cria a configuração na 1ª vez)
function M.project()
  local dir = M.project_root()
  local found = vim.tbl_filter(function(d)
    return d.dir == dir
  end, Dados.load().deploys)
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

return M
