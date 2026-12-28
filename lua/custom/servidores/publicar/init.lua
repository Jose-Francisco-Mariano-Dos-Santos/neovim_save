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
RUN CGO_ENABLED=0 go build -o /app __GO_PKG__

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

--- pasta com o "package main" do Go: "." ou "./cmd/<nome>" (a do nome da app, se houver várias)
function M.go_package(dir, name)
  local function is_main(path)
    for f, kind in vim.fs.dir(path) do
      if kind ~= "directory" and f:match("%.go$") and not f:match("_test%.go$") then
        for _, l in ipairs(vim.fn.readfile(path .. "/" .. f, "", 200)) do
          if l:match("^package%s+main%f[%W]") then
            return true
          end
        end
      end
    end
    return false
  end
  if is_main(dir) then
    return "."
  end
  local found = {}
  if vim.uv.fs_stat(dir .. "/cmd") then
    for sub, kind in vim.fs.dir(dir .. "/cmd") do
      if kind == "directory" and is_main(dir .. "/cmd/" .. sub) then
        found[#found + 1] = "./cmd/" .. sub
      end
    end
    if is_main(dir .. "/cmd") then
      found[#found + 1] = "./cmd"
    end
  end
  table.sort(found)
  return vim.tbl_contains(found, "./cmd/" .. (name or "")) and "./cmd/" .. name or found[1] or "."
end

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
    elseif kind == "go" then
      text = text:gsub("__GO_PKG__", M.go_package(d.dir, d.name))
    end
    f:write(text)
    f:close()
    if not vim.uv.fs_stat(d.dir .. "/.dockerignore") then
      local g = assert(io.open(d.dir .. "/.dockerignore", "w"))
      -- "build"/"dist" que estão no git são código: precisam entrar na imagem
      local tracked = M.tracked_sources(d.dir)
      g:write((dockerignore:gsub("[^\n]+\n", function(line)
        for _, p in ipairs(tracked) do
          if vim.startswith(p, vim.trim(line) .. "/") then
            return ""
          end
        end
      end)))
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

--- quem já usa a porta `port` DENTRO do servidor (127.0.0.1): outra app ou um
--- banco ligado → nome, ou nil. A própria app não conta.
function M.port_owner(d, server_name, port)
  local Stack = require("custom.servidores.publicar.containers_do_servidor")
  for _, x in ipairs(Comum.deploys_of(server_name)) do
    if x.name ~= d.name and Stack.local_port(x) == port then
      return x.name
    end
  end
  for _, b in ipairs(Bancos.ligados(Comum.stack_of(server_name))) do
    if b.porta == port then
      return b.nome
    end
  end
end

--- App nova: a porta no servidor está livre? Se não, pergunta outra → cb().
--- (só depois da forma de publicar: em IP:porta quem ocupa o servidor é a pública)
local function ensure_free_port(d, server, cb)
  local Stack = require("custom.servidores.publicar.containers_do_servidor")
  local owner = M.port_owner(d, server.name, Stack.local_port(d))
  if not owner then
    return cb()
  end
  local free = d.port
  repeat
    free = free + 1
  until not M.port_owner(d, server.name, free)
  notify(
    ("A porta %d de %s já é de %s: as duas não sobem juntas. Escolha outra para %s; a app recebe o número na variável PORT."):format(
      d.port,
      server.name,
      owner,
      d.name
    ),
    vim.log.levels.WARN
  )
  ui.input_valid("Porta de " .. d.name .. " (livre no servidor): ", tostring(free), function(p)
    local port = ui.valid_port(p)
    if not port then
      return false, "Porta inválida: “" .. p .. "” — use um número de 1 a 65535"
    end
    local who = M.port_owner(d, server.name, port)
    if who then
      return false, ("Porta ocupada: a %d já é de %s neste servidor"):format(port, who)
    end
    return true
  end, function(p)
    d.port = ui.valid_port(p)
    if (d.publish or {}).public_port and d.mode == "systemd" then
      d.publish.public_port = d.port
    end
    cb()
  end)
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
        local Stack = require("custom.servidores.publicar.containers_do_servidor")
        if st.cloudflared and not Stack.cf_missing(st) then
          return done()
        end
        Stack.ask_cf_token(st, done) -- vai no próximo deploy/aplicar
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
          local owner = M.port_owner(d, server.name, port)
          if owner then
            return false, ("A porta %d já é usada por %s neste servidor: escolha outra"):format(port, owner)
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

-- nunca vão, em qualquer pasta
local NEVER = { ".git", "node_modules", ".env", ".venv", "__pycache__", ".cache" }
-- resultado de compilação: só vai o que estiver no git ou o que o modo systemd precisa
local BUILT = { "target", "build", "dist" }
local EXCLUDES = vim.list_extend(vim.deepcopy(NEVER), BUILT)

--- arquivos dentro de target/build/dist que estão no git (código, não resultado de compilação)
function M.tracked_sources(dir)
  local ok, proc = pcall(vim.system, { "git", "-C", dir, "ls-files", "-z" }, { text = true })
  local res = ok and proc:wait(5000) or {}
  local out = {}
  for p in (res.code == 0 and res.stdout or ""):gmatch("[^%z]+") do
    for part in vim.fs.dirname(p):gmatch("[^/]+") do
      if vim.tbl_contains(BUILT, part) then
        out[#out + 1] = p
        break
      end
    end
  end
  return out
end

--- arquivos (e links) que o deploy enviaria → { "src/a.js", ... } em ordem, e o que
--- ficou de fora em target/build/dist
---@param keep? string[] arquivos ou pastas de target/build/dist que vão mesmo assim
function M.project_files(dir, keep)
  local skip, built, out, left = {}, {}, {}, {}
  for _, x in ipairs(NEVER) do
    skip[x] = true
  end
  for _, x in ipairs(BUILT) do
    built[x] = true
  end
  keep = keep or M.tracked_sources(dir)
  -- "all" = a pasta/arquivo vai inteiro; "some" = há algo dentro que vai
  local wanted = {}
  for _, p in ipairs(keep) do
    wanted[p] = "all"
    for i in p:gmatch("()/") do
      wanted[p:sub(1, i - 1)] = wanted[p:sub(1, i - 1)] or "some"
    end
  end
  local function walk(rel, inside)
    for name, kind in vim.fs.dir(dir .. "/" .. rel) do
      local want = wanted[rel .. name]
      if not skip[name] and (inside or built[name]) and not want then
        left[#left + 1] = rel .. name
      elseif not skip[name] then
        local path = rel .. name
        if not kind or kind == "unknown" then
          kind = (vim.uv.fs_lstat(dir .. "/" .. path) or {}).type
        end
        if kind == "directory" then
          walk(path .. "/", (inside or built[name]) and want ~= "all")
        else
          out[#out + 1] = path
        end
      end
    end
  end
  walk("", false)
  table.sort(out)
  return out, left
end

--- .env.production, .env.local… do projeto (o .env nunca vai; exemplos não têm senha)
function M.env_files(dir)
  return vim.tbl_filter(function(p)
    local tail = vim.fs.basename(p):match("^%.env%.(.+)$")
    return tail ~= nil
      and not tail:find("example")
      and not tail:find("sample")
      and not tail:find("template")
      and not tail:find("exemplo")
      and tail ~= "dist"
  end, M.project_files(dir))
end

--- Pergunta quais .env.* vão junto → cb(lista dos que NÃO vão). Todos começam
--- marcados: Next.js e Vite leem o .env.production ao compilar.
local function choose_env_files(d, cb)
  local files = M.env_files(d.dir)
  if #files == 0 then
    return cb({})
  end
  notify(
    ("Estes arquivos podem ter senhas e vão para o servidor%s: %s\nNext.js e Vite precisam do .env.production para compilar; o .env.local costuma ser só deste PC."):format(
      d.mode == "systemd" and "" or " e para dentro da imagem Docker",
      table.concat(files, ", ")
    ),
    vim.log.levels.WARN
  )
  local items = vim.tbl_map(function(f)
    return { texto = f, marcado = true }
  end, files)
  ui.marcar(items, "Arquivos de ambiente: quais enviar?", { sim = "envia", nao = "NÃO envia" }, function()
    local out = {}
    for _, it in ipairs(items) do
      if not it.marcado then
        out[#out + 1] = it.texto
      end
    end
    cb(out)
  end)
end

--- Arquivos que só existem no servidor, agrupados para mostrar: pasta que o
--- projeto não tem vira uma linha ("uploads/ (214 arquivos)")
---@return {texto:string, marcado:boolean, files:string[]}[]
function M.group_remote_only(remote, sent)
  local have, dirs = {}, {}
  for _, p in ipairs(sent) do
    have[p] = true
    for i in p:gmatch("()/") do
      dirs[p:sub(1, i)] = true
    end
  end
  local groups, by = {}, {}
  for _, p in ipairs(remote) do
    if not have[p] then
      local key = p
      for i in p:gmatch("()/") do
        if not dirs[p:sub(1, i)] then
          key = p:sub(1, i)
          break
        end
      end
      if not by[key] then
        by[key] = { texto = key, marcado = false, files = {} }
        groups[#groups + 1] = by[key]
      end
      table.insert(by[key].files, p)
    end
  end
  for _, g in ipairs(groups) do
    if g.texto:sub(-1) == "/" then
      g.texto = ("%s (%d arquivo%s)"):format(g.texto, #g.files, #g.files == 1 and "" or "s")
    end
  end
  return groups
end

--- Pergunta o que apagar do que só existe no servidor → cb(caminhos a apagar)
--- ou cancel(). O padrão é manter: pode ser upload de cliente ou banco SQLite.
local function choose_deletions(d, server, remote, sent, cb, cancel)
  local groups = M.group_remote_only(remote, sent)
  if #groups == 0 then
    return cb({})
  end
  ui.marcar(
    groups,
    ("Só em %s:~/apps/%s (não estão neste PC; podem ser dados da app). O que apagar?"):format(server.name, d.name),
    { sim = "APAGA", nao = "fica", cancelar = cancel },
    function()
      local out = {}
      for _, g in ipairs(groups) do
        if g.marcado then
          vim.list_extend(out, g.files)
        end
      end
      if #out == 0 then
        return cb(out)
      end
      vim.ui.select({ "Não", "Sim" }, {
        prompt = ("Apagar %d arquivo(s) de ~/apps/%s em %s? Não tem volta."):format(#out, d.name, server.name),
      }, function(x)
        if x == "Sim" then
          cb(out)
        else
          cancel()
        end
      end)
    end
  )
end

--- roda um script bash no servidor pela entrada padrão (sem limite de tamanho)
local function run_stdin(server, script, cb)
  vim.system(
    vim.list_extend(Ssh.ssh_base(server, { batch = true }), { "bash -s" }),
    { text = true, stdin = script },
    vim.schedule_wrap(function(res)
      cb(res.code == 0, res.stderr)
    end)
  )
end

--- linhas que definem `apagar` e a chamam para cada caminho aprovado
local function deletion_lines(files, body)
  local out = { "apagar() {", body, '  rmdir -p -- "$(dirname -- "$1")" 2>/dev/null || true # só pastas vazias', "}" }
  for _, f in ipairs(files) do
    out[#out + 1] = "apagar " .. sh("./" .. f)
  end
  return out
end

--- Troca o código de ~/apps/<nome> pelo que chegou em ~/apps/.<nome>.novo, um
--- arquivo por vez (mv na mesma partição). O .env e os dados da app nem são
--- tocados. O que sai (trocado ou apagado) fica em ~/apps/.<nome>.antigo até a
--- app nova responder; depois de um deploy que falhou, essa cópia continua sendo
--- a da última versão boa.
function M.swap_script(name, deletions)
  local out = {
    "set -e",
    ("cd ~/apps; APP=~/apps/%s; NOVO=~/apps/.%s.novo; ANTIGO=~/apps/.%s.antigo"):format(name, name, name),
    'mkdir -p "$APP" "$ANTIGO"',
    'L=$(mktemp); trap \'rm -f "$L"\' EXIT; cd "$NOVO"; find . ! -type d -print0 > "$L"',
    "# pasta do servidor onde o projeto tem um arquivo: para antes de mexer em qualquer coisa",
    "while IFS= read -r -d '' f; do",
    '  if [ -d "$APP/$f" ] && [ ! -L "$APP/$f" ]; then echo "no servidor, $f é uma pasta; no projeto, é um arquivo. Tire um dos dois." >&2; exit 1; fi',
    'done < "$L"',
    "guardar() { # só a primeira cópia vale: é a da versão que funcionava",
    '  [ -e "$APP/$1" ] || [ -L "$APP/$1" ] || return 0',
    '  [ ! -e "$ANTIGO/$1" ] && [ ! -L "$ANTIGO/$1" ] || return 0',
    '  mkdir -p -- "$ANTIGO/$(dirname -- "$1")"; cp -pP -- "$APP/$1" "$ANTIGO/$1"',
    "}",
    "while IFS= read -r -d '' d; do mkdir -p -- \"$APP/$d\"; done < <(find . -type d -print0)",
    "while IFS= read -r -d '' f; do",
    '  guardar "$f"; mv -f -- "$f" "$APP/$f"',
    'done < "$L"',
    'cd "$APP"; rm -rf -- "$NOVO"',
  }
  vim.list_extend(out, deletion_lines(deletions, '  guardar "$1"; rm -f -- "$1"'))
  return table.concat(out, "\n")
end

--- Envia o projeto para ~/apps/<nome> no servidor → cb(ok, erro).
--- Com rsync (Linux/macOS): só o que mudou. Sem rsync (Windows): tar | ssh para
--- uma pasta temporária, e só então a troca.
--- Nada some sem perguntar: o que só existe lá é listado antes (uploads, SQLite).
---@param opts? {sem?:string[], compilado?:string[]} sem = caminhos do projeto que não vão;
--- compilado = resultado de compilação que vai (modo systemd)
function M.upload(d, server, cb, opts)
  local dest = "apps/" .. d.name
  local without = (opts or {}).sem or {}
  local tracked = M.tracked_sources(d.dir)
  local files, left = M.project_files(d.dir, vim.list_extend(vim.deepcopy(tracked), (opts or {}).compilado or {}))
  local function fail(msg)
    cb(false, msg)
  end

  local function send_rsync(deletions)
    -- BatchMode: sem pedir senha/confirmação escondido em segundo plano
    -- (sem chave, falha na hora com a mensagem do ssh)
    local base = Ssh.ssh_base(server, { batch = true })
    local target = table.remove(base)
    table.remove(base, 1)
    local e = "ssh" .. (#base > 0 and (" " .. table.concat(vim.tbl_map(sh, base), " ")) or "")
    -- sem --delete: ele apagaria também o que a app gravou depois da pergunta
    local args = { "rsync", "-az" }
    for _, x in ipairs(NEVER) do
      vim.list_extend(args, { "--exclude", x })
    end
    for _, x in ipairs(vim.list_extend(vim.deepcopy(without), left)) do
      vim.list_extend(args, { "--exclude", "/" .. x:gsub("[%*%?%[\\]", "\\%0") })
    end
    vim.list_extend(args, { "-e", e, d.dir .. "/", ("%s:%s/"):format(target, dest) })
    vim.system(
      args,
      { text = true },
      vim.schedule_wrap(function(res)
        if res.code ~= 0 or #deletions == 0 then
          return cb(res.code == 0, res.stderr)
        end
        local lines = deletion_lines(deletions, '  rm -f -- "$1"')
        table.insert(lines, 1, "set -e; cd ~/" .. dest)
        run_stdin(server, table.concat(lines, "\n"), cb)
      end)
    )
  end

  -- tar | ssh: o tar.exe já vem no Windows 10+; aqui o "cano" é feito em Lua
  local function send_tar(deletions)
    local new = ("apps/.%s.novo"):format(d.name)
    -- começa limpando o que um envio interrompido deixou
    local remote = ("rm -rf %s && mkdir -p %s && { tar -xzf - -C %s || { rm -rf %s; exit 1; }; }"):format(
      new,
      new,
      new,
      new
    )
    local res = {}
    -- só troca com os DOIS lados certos: um tar que falhou ainda fecha um
    -- arquivo válido, e o servidor não teria como saber que falta código
    local finish = vim.schedule_wrap(function()
      if not (res.tar and res.ssh) then
        return
      elseif res.tar.code ~= 0 then
        return fail("tar neste PC: " .. vim.trim(res.tar.stderr or ""))
      elseif res.ssh.code ~= 0 then
        return fail(res.ssh.stderr)
      end
      run_stdin(server, M.swap_script(d.name, deletions), cb)
    end)
    local ssh = vim.system(
      vim.list_extend(Ssh.ssh_base(server, { batch = true }), { remote }),
      { stdin = true, text = true },
      function(r)
        res.ssh = r
        finish()
      end
    )
    local args = { "tar", "-czf", "-" }
    for _, x in ipairs(NEVER) do
      args[#args + 1] = "--exclude=" .. x
    end
    for _, x in ipairs(vim.list_extend(vim.deepcopy(without), left)) do
      args[#args + 1] = "--exclude=./" .. x:gsub("[%*%?%[\\]", "\\%0")
    end
    vim.list_extend(args, { "-C", d.dir, "." })
    local ok_tar = pcall(vim.system, args, {
      stdout = function(_, data)
        pcall(ssh.write, ssh, data) -- nil = fim do arquivo; o ssh pode já ter caído
      end,
    }, function(r)
      res.tar = r
      if r.code ~= 0 then
        pcall(ssh.kill, ssh, 15)
      end
      finish()
    end)
    if not ok_tar then
      pcall(ssh.kill, ssh, 15)
      fail("tar não encontrado neste PC")
    end
  end

  -- o que já existe lá, menos as pastas que o deploy nunca toca
  local prune = table.concat(
    vim.tbl_map(function(x)
      return "-name " .. x
    end, EXCLUDES),
    " -o "
  )
  -- a 1ª linha diz se dá para usar o rsync: ele precisa existir dos dois lados
  local list = ("{ command -v rsync >/dev/null 2>&1 && printf '@@rsync\\0'; mkdir -p %s && cd %s && find . \\( %s \\) -prune -o ! -type d -print0; }"):format(
    dest,
    dest,
    prune
  )
  Ssh.run(server, list, function(ok, out, err)
    if not ok and out == "" then
      return fail(err)
    end
    local remote, rsync_there = {}, false
    for p in out:gmatch("[^%z]+") do
      if p == "@@rsync" then
        rsync_there = true
      else
        remote[#remote + 1] = (p:gsub("^%./", ""))
      end
    end
    table.sort(remote)
    local sent = vim.tbl_filter(function(p)
      return not vim.tbl_contains(without, p)
    end, files)
    choose_deletions(d, server, remote, sent, function(deletions)
      if rsync_there and O.has("rsync") and not O.is_win then
        send_rsync(deletions)
      else
        send_tar(deletions)
      end
    end, function()
      fail("cancelado: nada foi enviado nem apagado")
    end)
  end)
end

--- o .jar que roda (nem fontes, nem documentação, nem o "-plain" do Gradle), o mais novo → caminho
function M.find_jar(dir)
  local best, newest
  for _, where_ in ipairs({ "target", "build/libs" }) do
    for name, kind in vim.fs.dir(dir .. "/" .. where_) do
      if
        kind == "file"
        and name:match("%.jar$")
        and not name:match("%-plain%.jar$")
        and not name:match("%-sources%.jar$")
        and not name:match("%-javadoc%.jar$")
        and not name:match("^original%-")
      then
        local stat = vim.uv.fs_stat(dir .. "/" .. where_ .. "/" .. name)
        if stat and (not newest or stat.mtime.sec > newest) then
          best, newest = where_ .. "/" .. name, stat.mtime.sec
        end
      end
    end
  end
  return best
end

--- scripts do package.json, ou {}
local function npm_scripts(dir)
  local f = io.open(dir .. "/package.json")
  local ok, data = pcall(vim.json.decode, f and f:read("*a") or "")
  if f then
    f:close()
  end
  return ok and type(data) == "table" and type(data.scripts) == "table" and data.scripts or {}
end

--- comando que compila o projeto neste PC (modo systemd), ou nil se não precisa
function M.build_command(dir)
  local kind = M.project_kind(dir)
  local function wrapper(name, tool)
    local file = dir .. "/" .. name .. (O.is_win and (name == "mvnw" and ".cmd" or ".bat") or "")
    return vim.uv.fs_stat(file) and vim.fn.executable(file) == 1 and file or tool
  end
  if kind == "maven" then
    return { wrapper("mvnw", O.is_win and "mvn.cmd" or "mvn"), "-q", "-B", "package", "-DskipTests" }
  elseif kind == "gradle" then
    return { wrapper("gradlew", O.is_win and "gradle.bat" or "gradle"), "-q", "assemble" }
  elseif kind == "node" and npm_scripts(dir).build then
    return { O.is_win and "npm.cmd" or "npm", "run", "build" }
  end
end

--- Modo systemd: compila NESTE PC (numa VPS de 1 GB, compilar trava o servidor)
--- → cb(caminhos compilados que vão junto). Falhou: explica e não chama cb.
function M.build_here(d, cb)
  local cmd = M.build_command(d.dir)
  local kind = M.project_kind(d.dir)
  local function result()
    if kind == "maven" or kind == "gradle" then
      local jar = M.find_jar(d.dir)
      if not jar then
        return notify("Compilou, mas não achei o .jar em target/ nem em build/libs/", vim.log.levels.ERROR)
      end
      return cb({ jar })
    elseif kind == "node" then
      return cb(vim.tbl_filter(function(p)
        return vim.uv.fs_stat(d.dir .. "/" .. p) ~= nil
      end, { "dist", "build" }))
    end
    cb({})
  end
  if not cmd then
    return result()
  elseif not O.has(cmd[1]) then
    if kind ~= "node" and M.find_jar(d.dir) then
      notify(
        ("%s não está instalado neste PC: vou enviar o .jar que já existe (%s)"):format(cmd[1], M.find_jar(d.dir)),
        vim.log.levels.WARN
      )
      return result()
    end
    return notify(
      ("Para enviar %s é preciso compilar neste PC, e %s não está instalado (:DevCheck)"):format(d.name, cmd[1]),
      vim.log.levels.ERROR
    )
  end
  notify(("Compilando %s neste PC (%s)..."):format(d.name, vim.fs.basename(table.concat(cmd, " "))))
  vim.system(
    cmd,
    { cwd = d.dir, text = true },
    vim.schedule_wrap(function(res)
      if res.code ~= 0 then
        local out = vim.split(vim.trim((res.stdout or "") .. "\n" .. (res.stderr or "")), "\n")
        return notify(
          "A compilação falhou; nada foi enviado:\n"
            .. table.concat(vim.list_slice(out, math.max(1, #out - 14)), "\n"),
          vim.log.levels.ERROR
        )
      end
      result()
    end)
  )
end

---@param built? string[] o que o build_here compilou
function M.systemd_script(d, built)
  local exec = (d.exec or "")
  -- "target/*.jar" pegaria também o .jar da versão anterior que ficou no servidor
  local jar = (built or {})[1]
  if jar and jar:match("%.jar$") then
    exec = exec
      :gsub("%f[%w]target/%*%.jar", (jar:gsub("%%", "%%%%")))
      :gsub("%f[%w]build/libs/%*%.jar", (jar:gsub("%%", "%%%%")))
  end
  local kind = d.dir and M.project_kind(d.dir)
  local install = {}
  if kind == "node" then
    -- o node_modules deste PC não serve lá (outro sistema, outro processador)
    local flag = npm_scripts(d.dir).build and " --omit=dev" or ""
    install = {
      "# dependências instaladas no servidor",
      'command -v npm >/dev/null || { echo "ERRO: falta o Node no servidor (o modo systemd usa o de lá)"; exit 1; }',
      ('(cd "$D" && if [ -f package-lock.json ]; then npm ci%s; else npm install%s; fi)'):format(flag, flag),
    }
  elseif kind == "maven" or kind == "gradle" then
    install = {
      'command -v java >/dev/null || { echo "ERRO: falta o Java no servidor (o modo systemd usa o de lá)"; exit 1; }',
    }
  end
  exec = exec:gsub("'", [['"'"']])
  -- o heredoc abaixo não tem aspas (precisa expandir $N/$D/$U): escapa $, ` e \
  -- do comando para ele chegar intacto (ex: --port $PORT); % é especial no systemd
  exec = exec:gsub("[\\$`]", "\\%0"):gsub("%%", "%%%%")
  return table.concat({
    "set -e",
    'command -v sudo >/dev/null || sudo() { "$@"; } # root sem sudo instalado',
    ("N=%s; D=$HOME/apps/%s; U=$(id -un)"):format(d.name, d.name),
    'touch "$D/.env"',
    table.concat(install, "\n"),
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

--- as duas respostas são da mesma app? true | false | nil (não dá para dizer).
--- Compara o código HTTP e o <title>: o resto da página muda a cada pedido.
function M.same_answer(code, body, inside_code, inside_body)
  if not inside_code or inside_code == 0 or (inside_code >= 300 and inside_code < 400) then
    return nil
  elseif code ~= inside_code then
    return false
  end
  local function title(t)
    return vim.trim((t or ""):match("<[tT][iI][tT][lL][eE][^>]*>(.-)</") or "")
  end
  return title(body) == title(inside_body)
end

--- pergunta à app DENTRO do servidor e compara com o que chegou aqui → cb(true|false|nil).
--- Só serve para avisar: uma API sem página em "/" responde 404 nos dois lados e está certa.
function M.compare_answer(d, server, body, code, cb)
  if not server.name then
    return cb(nil)
  end
  local port = require("custom.servidores.publicar.containers_do_servidor").local_port(d)
  local domain = (d.publish or {}).domain
  local host = domain and ("-H " .. sh("Host: " .. domain) .. " -H 'X-Forwarded-Proto: https' ") or ""
  Ssh.run(server, ("curl -s -m 8 %s-w '\\n%%{http_code}' http://127.0.0.1:%d/"):format(host, port), function(ok, out)
    local inside, status = out:match("^(.*)\n(%d+)%s*$")
    if not ok or not status then
      return cb(nil)
    end
    cb(M.same_answer(code, body, tonumber(status), inside))
  end)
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
      { "curl", "-s", "-w", "\n%{http_code}", "-m", "8", url },
      { text = true },
      vim.schedule_wrap(function(res)
        local body, status = (res.stdout or ""):match("^(.*)\n(%d+)%s*$")
        local code = tonumber(status or "") or 0
        -- qualquer resposta < 500 = a app respondeu (404 numa API sem "/" também);
        -- 502/503 = o proxy respondeu, mas a app atrás dele não
        if res.code == 0 and code > 0 and code < 500 then
          notify(("No ar: %s (HTTP %d, conferido deste PC)"):format(url, code))
          M.compare_answer(d, server, body, code, function(same)
            if same == false then
              notify(
                ("%s respondeu, mas com uma página diferente da que a app dá dentro do servidor: pode ser a página de bloqueio desta rede. Confira pelo celular, fora do Wi-Fi."):format(
                  url
                ),
                vim.log.levels.WARN
              )
            end
          end)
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
  local Stack = require("custom.servidores.publicar.containers_do_servidor")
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
  local function preview(without, st, extra, built)
    local apps = Comum.deploys_of(server.name)
    local token = Stack.cf_token[server.name] -- só sai da memória quando o deploy dá certo
    local remote
    if d.mode == "systemd" then
      -- o stack continua cuidando do proxy/HTTPS das apps systemd
      remote = M.systemd_script(d, built)
        .. "\n\n# proxy / stack\n"
        .. require("custom.servidores.publicar.containers_do_servidor").stack_script(
          st,
          apps,
          { cf_token = token, check = d, extra = extra }
        )
    else
      remote = require("custom.servidores.publicar.containers_do_servidor").stack_script(
        st,
        apps,
        { build = d.name, cf_token = token, check = d, extra = extra }
      )
    end
    -- com "set -e" só chega aqui se a app respondeu
    remote = remote
      .. ("\n\n# no ar: a cópia da versão anterior (envio por tar) já pode sair\nrm -rf ~/apps/.%s.antigo"):format(
        d.name
      )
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
        "   (sem .git, node_modules, target, build, dist, .env — o .env de produção fica no servidor)"
          .. (#(built or {}) > 0 and "\n#    compilado aqui e enviado: " .. table.concat(built, ", ") or ""),
        "   "
          .. (#without > 0 and "não vai: " .. table.concat(without, ", ") .. " · " or "")
          .. "antes, pergunta o que fazer com arquivos que só existem lá",
        "2) no servidor, o script abaixo (editável): "
          .. (d.mode == "systemd" and "serviço systemd + proxy" or "docker compose up -d --build " .. d.name),
      },
      run = function(text)
        notify(("Enviando %s para %s..."):format(d.name, server.name))
        M.upload(d, server, function(ok, err)
          if not ok and vim.startswith(tostring(err), "cancelado") then
            return notify("Deploy " .. err)
          elseif not ok then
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
                Stack.cf_token[server.name] = nil
                Stack.applied(server.name, token ~= nil)
                return M.check_public(d, server)
              end
              if O.is_win or not O.has("rsync") then
                notify(("O código da versão anterior continua no servidor, em ~/apps/.%s.antigo"):format(d.name))
              end
            end)
          )
        end, { sem = without, compilado = built })
      end,
    })
  end
  local function go(built)
    local stack = Comum.stack_of(server.name)
    if Stack.cf_missing(stack) then
      return Stack.ask_cf_token(stack, function()
        go(built)
      end)
    end
    choose_env_files(d, function(without)
      Stack.compare(server, stack, Comum.deploys_of(server.name), {}, function(st, extra)
        preview(without, st, extra, built)
      end)
    end)
  end
  -- testa o SSH antes: fora do ar, explica o motivo em vez de um erro seco do rsync
  Ssh.ensure_reachable(server, function(s)
    server = s
    if d.mode == "systemd" then
      M.build_here(d, go)
    else
      ensure_dockerfile(d, function()
        go()
      end)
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
    postgres = { "postgres" },
    mysql = { "mysql", "mariadb" },
    oracle = { "oracle" },
    sqlserver = { "mssql" },
    mongodb = { "mongo" },
    cassandra = { "cassandra" },
    redis = { "redis" },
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
  local usa = {}
  for line in ("\n" .. text):gmatch("\n%s*image:%s*([^\r\n]+)") do
    -- "docker.io/library/postgres:17" → postgres; "gvenzl/oracle-free" e ".../mssql/server" também
    local image = line:gsub("[\"']", ""):gsub("%s.*$", ""):gsub(":[^/]*$", "")
    for id, names in pairs(imagens) do
      for _, n in ipairs(names) do
        for part in image:gmatch("[^/]+") do
          -- mongo-express e afins são telas, não o banco
          if part == n or (id == "oracle" and part:match("^oracle")) then
            usa[id] = true
          end
        end
      end
    end
  end
  local out = {}
  for _, b in ipairs(Bancos.lista) do
    if usa[b.id] then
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
      Comum.stack_toggle(st, id, true)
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

--- nomes que já são de um serviço do stack (o compose.yaml sairia com dois
--- iguais, e nenhum deploy do servidor funcionaria) ou do próprio servidor (em
--- modo systemd, "ssh" trocaria o serviço que deixa você entrar)
local RESERVED = {
  caddy = true,
  nginx = true,
  certbot = true,
  cloudflared = true,
  ssh = true,
  sshd = true,
  docker = true,
  containerd = true,
}
for _, b in ipairs(Bancos.lista) do
  RESERVED[b.id] = true
end

--- nome para uma app NOVA → ok, motivo (as já cadastradas não passam por aqui)
function M.check_new_name(name)
  if not name:match("^[a-z0-9][a-z0-9-]*$") then
    return false,
      ("Nome inválido: “%s” — use só letras minúsculas, números e hífen (ex: %s)"):format(
        name,
        M.app_name(name)
      )
  elseif RESERVED[name] then
    return false,
      ("Nome reservado: “%s” — já é o nome de um serviço do servidor; use outro (ex: %s-app)"):format(
        name,
        name
      )
  end
  return true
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
  local function ask_name(default, server)
    ui.input_valid(
      ("Nome da app (pasta %s): "):format(vim.fn.fnamemodify(dir, ":~")),
      default,
      M.check_new_name,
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
            ensure_free_port(d, server, function()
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
    out[#out + 1] = 'rm -rf "$HOME/apps/$N" "$HOME/apps/.$N.novo" "$HOME/apps/.$N.antigo" && echo "apagado ~/apps/$N"'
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
            require("custom.servidores.publicar.containers_do_servidor").apply_stack(server, { removed = d })
          end)
        end
      end),
      note
    )
  end
  local items = {
    {
      "Só remover da lista (continua rodando; o próximo Aplicar ou deploy pergunta se ela fica)",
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
          -- de IP:porta para as outras formas, a porta no servidor passa a ser a da app
          local Stack = require("custom.servidores.publicar.containers_do_servidor")
          local port = Stack.local_port(vim.tbl_extend("force", d, { publish = publish }))
          local owner = port ~= Stack.local_port(d) and M.port_owner(d, server.name, port)
          if owner then
            return notify(
              ("Nada mudou: nessa forma %s usaria a porta %d do servidor, que já é de %s. Use IP:porta, ou cadastre a app de novo com outra porta."):format(
                d.name,
                port,
                owner
              ),
              vim.log.levels.ERROR
            )
          end
          -- a porta pública de antes fica aberta no firewall até o próximo Aplicar/deploy
          local old = d.publish or {}
          local before = old.mode == "ip" and (old.public_port or d.port) or d.fechar
          d.fechar = before ~= (publish.mode == "ip" and publish.public_port) and before or nil
          d.publish = publish
          Comum.save_deploy(d)
          ask_yes("Aplicar agora (atualiza o proxy no servidor)?", function()
            require("custom.servidores.publicar.containers_do_servidor").apply_stack(server)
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
