------------------------------------------------------------------
-- BANCO DE DADOS (<leader>D): acha as conexões do projeto e abre cada uma na
-- tela (TUI) do tipo dela ou no cliente do próprio banco, e roda um arquivo
-- .sql (ou a seleção) numa conexão.
--
-- Tela de cada banco (M.kinds[].tui; o :DevCheck instala todas):
--   lazysql   PostgreSQL, MySQL/MariaDB, SQLite, SQL Server: tabelas, editar
--             células/linhas como planilha, SQL
--   dblab     Oracle (o lazysql não fala Oracle): esquemas, tabelas, editor
--             de SQL estilo Vim; editar dados = UPDATE/INSERT no editor
--   vi-mongo  MongoDB: coleções, filtros, editar documentos (no Neovim)
--   iredis    Redis: comandos com autocompletar e ajuda (sem ele: redis-cli)
--   Cassandra não tem tela boa: abre o cqlsh
--
-- De onde vêm as conexões (M.collect):
--   .env do projeto      DATABASE_URL, *_URL, Laravel (DB_*), Spring (SPRING_DATASOURCE_*)
--   compose.yaml         serviços de banco (postgres, mysql, mongo, redis, mssql, oracle,
--                        cassandra), com usuário/senha/banco lidos do environment + .env
--   arquivos SQLite      *.db, *.sqlite, *.sqlite3 na pasta do projeto
--   sessão               as que a stack abre por túnel (<leader>kx) e as coladas
--
-- Banco que só existe dentro do Docker (o "db" do compose, sem porta para fora):
--   cliente e "rodar .sql" usam `docker compose exec` (nada a instalar no PC);
--   as telas passam por uma ponte: um container socat ligado só em 127.0.0.1,
--   fechado ao sair do Neovim (M.ponte).
--
-- Senhas: vão por variável de ambiente para os clientes (PGPASSWORD, MYSQL_PWD,
-- SQLCMDPASSWORD, REDISCLI_AUTH) e ficam só na memória desta sessão.
------------------------------------------------------------------
local M = {}
local uv = vim.uv
local ui = require("custom.base.avisos_e_perguntas")
local notify = ui.notifier("Banco de dados")

---@class BancoConn
---@field name string
---@field kind string postgres|mysql|sqlite|sqlserver|oracle|mongodb|redis|cassandra
---@field user? string
---@field pass? string
---@field host? string
---@field port? integer
---@field db? string
---@field params? table<string,string>
---@field path? string        SQLite: o arquivo
---@field tls? boolean        Redis: rediss://
---@field srv? boolean        MongoDB Atlas: mongodb+srv:// (o DNS diz host e porta)
---@field prisma? boolean     SQLite de "file:…": relativo à pasta prisma/
---@field service? string     compose: nome do serviço (banco dentro do Docker)
---@field root? string        compose: pasta do projeto
---@field from string         .env · compose · sqlite · sessão

M.kinds = {
  postgres = { label = "PostgreSQL", cliente = "psql", porta = 5432, tui = "lazysql" },
  mysql = { label = "MySQL/MariaDB", cliente = "mysql", alt = "mariadb", porta = 3306, tui = "lazysql" },
  sqlite = { label = "SQLite", cliente = "sqlite3", tui = "lazysql" },
  sqlserver = { label = "SQL Server", cliente = "sqlcmd", porta = 1433, tui = "lazysql" },
  oracle = { label = "Oracle", cliente = "sqlplus", porta = 1521, tui = "dblab" },
  mongodb = { label = "MongoDB", cliente = "mongosh", porta = 27017, tui = "vi-mongo" },
  redis = { label = "Redis", cliente = "redis-cli", porta = 6379, tui = "iredis" },
  cassandra = { label = "Cassandra", cliente = "cqlsh", porta = 9042 },
}

-- o que cada tela faz (aparece no menu da conexão)
M.tuis = {
  lazysql = "tabelas, editar dados, SQL",
  dblab = "esquemas, tabelas, SQL estilo Vim",
  ["vi-mongo"] = "coleções, filtros, editar documentos",
  iredis = "comandos com autocompletar",
}

local SCHEMES = {
  postgres = "postgres",
  postgresql = "postgres",
  pgsql = "postgres",
  mysql = "mysql",
  mariadb = "mysql",
  sqlserver = "sqlserver",
  mssql = "sqlserver",
  sqlsrv = "sqlserver",
  oracle = "oracle",
  mongodb = "mongodb",
  ["mongodb+srv"] = "mongodb",
  redis = "redis",
  rediss = "redis",
  cassandra = "cassandra",
  sqlite = "sqlite",
  sqlite3 = "sqlite",
}

M.session = {} ---@type BancoConn[] conexões desta sessão (stack, coladas)
M.last = {} ---@type table<string, string> pasta do projeto → nome da última conexão usada

---------------------------------------------------------------
-- URLs
---------------------------------------------------------------
local function decode(s)
  return s and (s:gsub("%%(%x%x)", function(h)
    return string.char(tonumber(h, 16))
  end)) or nil
end

local function encode(s)
  return (tostring(s):gsub("[^%w%-%._~]", function(c)
    return ("%%%02X"):format(c:byte())
  end))
end

local SQLITE_EXT = { db = true, sqlite = true, sqlite3 = true }

--- "a=1<sep>b=2" → tabela (sem os códigos %XX)
local function parse_params(text, sep)
  local params = {}
  for k, v in text:gmatch(("([^%s=]+)=?([^%s]*)"):format(sep, sep)) do
    params[decode(k)] = decode(v)
  end
  return params
end

--- parâmetros de volta para a URL, em ordem fixa
local function query(params)
  local keys = vim.tbl_keys(params)
  table.sort(keys)
  if #keys == 0 then
    return ""
  end
  return "?"
    .. table.concat(
      vim.tbl_map(function(k)
        return encode(k) .. "=" .. encode(params[k])
      end, keys),
      "&"
    )
end

--- valor de um parâmetro, sem ligar para maiúsculas (o JDBC escreve de vários jeitos)
local function param(c, name)
  for k, v in pairs(c.params or {}) do
    if k:lower() == name:lower() then
      return v
    end
  end
end

--- caminho depois de "sqlite://": /rel (SQLAlchemy) é relativo; //abs é absoluto.
--- "/abs" que existe de verdade vale como está
local function sqlite_path(rest)
  rest = rest:gsub("%?.*$", "")
  if rest:match("^//") then
    return (rest:gsub("^/+", "/"))
  elseif not rest:match("^/") then
    return rest
  end
  local dir = vim.fs.dirname(rest)
  local absolute = not rest:match("^/%.") and (uv.fs_stat(rest) or (dir ~= "/" and uv.fs_stat(dir)))
  return absolute and rest or rest:sub(2)
end

--- "postgresql://u:p@h:5432/db?x=1" (também jdbc:…, sqlite:arquivo, caminho .db) → BancoConn
---@return BancoConn?
function M.parse_url(url, name)
  url = vim.trim(url or ""):gsub("^jdbc:", "")
  local scheme, rest = url:match("^([%w+_.-]+)://(.*)$")
  local prisma = url:match("^file:([^/].*)$") or url:match("^file:(/[^/].*)$")
  if prisma then
    return {
      name = name or url,
      kind = "sqlite",
      path = prisma:gsub("%?.*$", ""),
      prisma = true,
      from = "sessão",
    }
  end
  local file = url:match("^sqlite3?:(.+)$")
  if not scheme and (file or SQLITE_EXT[(url:match("%.(%w+)$") or ""):lower()]) then
    return {
      name = name or url,
      kind = "sqlite",
      path = (file or url):gsub("^//", ""):gsub("%?.*$", ""),
      from = "sessão",
    }
  end
  -- "postgresql+asyncpg", "mysql+pymysql" (SQLAlchemy): o que vem depois do + é o driver
  scheme = scheme and scheme:lower()
  local kind = scheme and (SCHEMES[scheme] or SCHEMES[scheme:match("^[^+]+")])
  if not kind then
    return nil
  end
  if kind == "sqlite" then
    return { name = name or url, kind = "sqlite", path = sqlite_path(rest), from = "sessão" }
  end
  local text = rest:match("%?(.*)$") or ""
  local jdbc -- SQL Server no JDBC: host:1433;databaseName=x;encrypt=true
  if kind == "sqlserver" then
    rest, jdbc = rest:match("^([^;]*);?(.*)$")
  end
  rest = rest:gsub("%?.*$", "")
  local userinfo, hostpath = rest:match("^(.*)@([^@]*)$")
  hostpath = hostpath or rest
  local user, pass = nil, nil
  if userinfo then
    user, pass = userinfo:match("^([^:]*):(.*)$")
    user = user or userinfo
  end
  local hostport, path = hostpath:match("^([^/]*)/?(.*)$")
  local host, port = hostport:match("^(.-):(%d+)$")
  host = host or hostport
  local params = parse_params(text, "&")
  for k, v in pairs(parse_params(jdbc or "", ";")) do
    params[k] = v
  end
  local p = { params = params }
  local db = decode(path ~= "" and path or nil) or params.database or params.dbname or param(p, "databaseName")
  if kind == "sqlserver" then
    user, pass = user or param(p, "user"), pass or param(p, "password")
  end
  local srv = scheme == "mongodb+srv" or nil
  return {
    name = name or url,
    kind = kind,
    user = decode(user ~= "" and user or nil),
    pass = decode(pass),
    host = host ~= "" and host or "127.0.0.1",
    port = tonumber(port) or (not srv and M.kinds[kind].porta or nil),
    db = db,
    params = params,
    srv = srv,
    tls = scheme == "rediss" or nil,
    from = "sessão",
  }
end

local LOCAL = { ["127.0.0.1"] = true, localhost = true, ["::1"] = true, ["0.0.0.0"] = true }

--- a conexão chega daqui? Um host sem ponto (db, postgres, mysql) é nome de
--- serviço da rede do Docker: só existe lá dentro
function M.is_internal(c)
  return c.kind ~= "sqlite" and c.host ~= nil and not LOCAL[c.host] and not c.host:find("[.:]")
end

--- Postgres: modo de TLS pedido pela conexão (sslmode, ou ssl=true/require do JDBC e do asyncpg)
local function sslmode(c)
  local ssl = param(c, "ssl")
  return param(c, "sslmode") or (ssl and ((ssl == "true" or ssl == "1") and "require" or ssl)) or nil
end

--- SQL Server: a conexão pede criptografia?
local function encrypted(c)
  local e = (param(c, "encrypt") or ""):lower()
  return e ~= "" and e ~= "false" and e ~= "disable" and e ~= "optional" and e ~= "no" and e ~= "0"
end

--- MongoDB: parâmetros da conexão. Os de uma URL vão como vieram (tls, replicaSet, authSource…);
--- sem URL (compose), o usuário criado pela imagem fica no banco admin
local function mongo_params(c)
  if c.params and next(c.params) then
    return c.params
  end
  return c.user and not c.srv and { authSource = "admin" } or {}
end

--- URL da conexão no formato que a tela dela entende (lazysql, dblab, vi-mongo, iredis)
function M.url(c)
  local auth = c.user and (encode(c.user) .. (c.pass and (":" .. encode(c.pass)) or "") .. "@") or ""
  local addr = ("%s:%d"):format(c.host or "127.0.0.1", c.port or M.kinds[c.kind].porta or 0)
  if c.kind == "sqlite" then
    return c.path
  elseif c.kind == "postgres" then
    -- o banco do Docker/túnel não tem TLS: sem isto o driver recusa a conexão
    local ssl = sslmode(c) or (LOCAL[c.host or ""] and "disable") or nil
    return ("postgres://%s%s/%s%s"):format(auth, addr, c.db or "postgres", ssl and ("?sslmode=" .. ssl) or "")
  elseif c.kind == "mysql" then
    return ("mysql://%s%s/%s"):format(auth, addr, c.db or "")
  elseif c.kind == "sqlserver" then
    local trust = param(c, "trustServerCertificate")
    local tls = not encrypted(c) and "disable"
      or (param(c, "encrypt") .. (trust and ("&TrustServerCertificate=" .. encode(trust)) or ""))
    return ("sqlserver://%s%s?database=%s&encrypt=%s"):format(auth, addr, encode(c.db or "master"), tls)
  elseif c.kind == "oracle" then
    return ("oracle://%s%s/%s"):format(auth, addr, c.db or "FREEPDB1")
  elseif c.kind == "mongodb" then
    if c.srv then
      return ("mongodb+srv://%s%s/%s%s"):format(auth, c.host, c.db or "", query(mongo_params(c)))
    end
    return ("mongodb://%s%s/%s%s"):format(auth, addr, c.db or "", query(mongo_params(c)))
  elseif c.kind == "redis" then
    local who = c.pass and ((c.user and encode(c.user) or "") .. ":" .. encode(c.pass) .. "@") or ""
    return ("%s://%s%s/%s"):format(c.tls and "rediss" or "redis", who, addr, c.db or "0")
  end
end

--- texto curto para a lista: onde está e qual banco
function M.describe(c)
  if c.kind == "sqlite" then
    return vim.fn.fnamemodify(c.path, ":~:.")
  end
  local where = c.service and not c.port_host and ("docker: " .. c.service)
    or c.srv and c.host
    or ("%s:%s"):format(c.host or "?", c.port or "?")
  return where .. (c.db and ("/" .. c.db) or "")
end

---------------------------------------------------------------
-- .env e compose.yaml
---------------------------------------------------------------
--- KEY=valor (sem comentários, sem aspas; ${OUTRA} resolvido) → tabela
function M.read_env(lines)
  local env = {}
  for _, l in ipairs(lines or {}) do
    local k, v = l:match("^%s*export%s+([%w_]+)%s*=%s*(.-)%s*$")
    if not k then
      k, v = l:match("^%s*([%w_]+)%s*=%s*(.-)%s*$")
    end
    if k then
      -- entre aspas: até a aspa que fecha (o # depois dela é comentário); sem aspas: corta o " #…"
      v = v:match('^"(.-)"%s*#')
        or v:match("^'(.-)'%s*#")
        or v:match('^"(.*)"$')
        or v:match("^'(.*)'$")
        or v:gsub("%s+#.*$", "")
      env[k] = v
    end
  end
  for k, v in pairs(env) do
    env[k] = M.expand(v, env)
  end
  return env
end

--- ${VAR}, ${VAR:-padrão}, ${VAR:?erro}, $VAR com os valores de `env`
function M.expand(v, env)
  v = v:gsub("%${([%w_]+)(:?)([-?]?)([^}]*)}", function(k, colon, op, def)
    local has = env[k]
    if has and not (has == "" and colon == ":") then
      return has
    end
    return op == "-" and def or ""
  end)
  return (v:gsub("%$([%w_]+)", function(k)
    return env[k] or ("$" .. k)
  end))
end

local LARAVEL = { mysql = "mysql", mariadb = "mysql", pgsql = "postgres", sqlite = "sqlite", sqlsrv = "sqlserver" }

--- conexões descritas num .env
---@return BancoConn[]
function M.from_env(env, root)
  local out, seen = {}, {}
  local function add(c)
    if c and not seen[M.url(c) or c.name] then
      seen[M.url(c) or c.name] = true
      c.from, c.root = ".env", root
      out[#out + 1] = c
    end
  end
  local keys = vim.tbl_keys(env)
  table.sort(keys)
  for _, k in ipairs(keys) do
    if k:match("URL$") or k:match("_URI$") or k == "DATABASE_URL" then
      local c = M.parse_url(env[k], k)
      if c and c.kind ~= "sqlite" and k == "SPRING_DATASOURCE_URL" then
        c.user = env.SPRING_DATASOURCE_USERNAME or c.user
        c.pass = env.SPRING_DATASOURCE_PASSWORD or c.pass
      end
      if c and c.kind == "sqlite" and root and not c.path:match("^/") and not c.path:match("^%a:") then
        -- Prisma: "file:./dev.db" é relativo à pasta do schema.prisma
        local at_prisma = root .. "/prisma/" .. c.path
        local at_root = root .. "/" .. c.path
        local prisma = c.prisma
          and (uv.fs_stat(at_prisma) or (uv.fs_stat(root .. "/prisma/schema.prisma") and not uv.fs_stat(at_root)))
        c.path = vim.fs.normalize(prisma and at_prisma or at_root)
      end
      add(c)
    end
  end
  -- Laravel: DB_CONNECTION + DB_HOST/DB_PORT/DB_DATABASE/DB_USERNAME/DB_PASSWORD
  local kind = env.DB_CONNECTION and LARAVEL[env.DB_CONNECTION]
  if kind == "sqlite" then
    add({
      name = "DB_DATABASE",
      kind = "sqlite",
      path = env.DB_DATABASE or (root and (root .. "/database/database.sqlite")),
    })
  elseif kind then
    add({
      name = "DB_* (" .. env.DB_CONNECTION .. ")",
      kind = kind,
      host = env.DB_HOST or "127.0.0.1",
      port = tonumber(env.DB_PORT) or M.kinds[kind].porta,
      db = env.DB_DATABASE,
      user = env.DB_USERNAME,
      pass = env.DB_PASSWORD,
    })
  end
  return out
end

-- imagem → tipo de banco (o primeiro padrão que bater)
local IMAGES = {
  { "postgres", "postgres" },
  { "postgis", "postgres" },
  { "mariadb", "mysql" },
  { "mysql", "mysql" },
  { "mssql", "sqlserver" },
  { "oracle", "oracle" },
  { "mongo", "mongodb" },
  { "valkey", "redis" },
  { "redis", "redis" },
  { "cassandra", "cassandra" },
}

-- telas, coletores e ferramentas com o nome do banco na imagem: não são o banco
local NOT_A_DB = { "express", "commander", "insight", "exporter", "postgrest", "backup", "admin", "%-ui$", "%-gui$" }

--- imagem do compose → tipo de banco (nil = não é banco)
function M.image_kind(image)
  image = (image or ""):lower()
  local base = image:gsub("@.*$", ""):gsub(":[^:/]*$", ""):match("[^/]*$")
  for _, p in ipairs(NOT_A_DB) do
    if base:find(p) then
      return nil
    end
  end
  for _, it in ipairs(IMAGES) do
    if image:find(it[1], 1, true) then
      return it[2]
    end
  end
end

local function unquote(s)
  return (s:gsub("^[\"']", ""):gsub("[\"']$", ""))
end

--- Lê os serviços de um compose.yaml (sem biblioteca de YAML: só o que importa,
--- pela indentação, de 2, 4 ou quantos espaços for)
--- → { nome = { image, env = {}, ports = {}, env_file = {}, command } }
function M.compose_services(text)
  local services, cur, section = {}, nil, nil
  local in_services = false
  local at_name, at_key -- quantos espaços antes do nome do serviço e das chaves dele
  for line in (text .. "\n"):gmatch("([^\n]*)\n") do
    local indent = #(line:match("^(%s*)"))
    local s = line:gsub("%s+#.*$", "")
    if s:match("^%s*#") then
      s = "" -- linha só de comentário
    end
    if s:match("^%S") then
      in_services = s:match("^services:%s*$") ~= nil
      cur, at_name = nil, nil
    elseif in_services and s:match("%S") then
      at_name = at_name or indent
      local name = indent == at_name and s:match("^%s*[\"']?([%w_.-]+)[\"']?:%s*$")
      if name then
        cur = { env = {}, ports = {}, env_file = {} }
        services[name] = cur
        section, at_key = nil, nil
      elseif cur and indent > at_name and indent == (at_key or indent) and not s:match("^%s*%-") then
        at_key = indent
        local k, v = s:match("^%s+([%w_]+):%s*(.-)%s*$")
        section = k
        if k == "image" or k == "command" then
          cur[k] = unquote(v)
        elseif (k == "ports" or k == "env_file") and v ~= "" then
          for p in v:gsub("^%[", ""):gsub("%]$", ""):gmatch("[^,%s]+") do
            table.insert(cur[k], unquote(p))
          end
        end
      elseif cur and at_key and indent >= at_key then
        if section == "environment" then
          local k, v = s:match("^%s+([%w_]+):%s*(.-)%s*$")
          if not k then
            k, v = s:match("^%s+%-%s*([%w_]+)=(.-)%s*$")
          end
          if k then
            cur.env[k] = unquote(unquote(v or ""))
          end
        elseif section == "env_file" then
          -- "- arquivo" ou "- path: arquivo"
          local p = s:match("^%s*%-?%s*path:%s*(%S+)") or s:match("^%s*%-%s*([^%s:]+)%s*$")
          if p then
            cur.env_file[#cur.env_file + 1] = unquote(p)
          end
        elseif section == "ports" then
          local p = s:match("^%s+%-%s*[\"']?([^\"'%s]+)")
          if p then
            cur.ports[#cur.ports + 1] = p
          end
        end
      end
    end
  end
  return services
end

--- porta publicada para fora do Docker (só as que este PC alcança) → número
local function published(ports, internal)
  for _, p in ipairs(ports) do
    local parts = vim.split(p:gsub("/tcp$", ""), ":", { plain = true })
    local inner, outer, ip = tonumber(parts[#parts]), tonumber(parts[#parts - 1]), parts[#parts - 2]
    if inner == internal and outer and (not ip or LOCAL[ip] or ip == "") then
      return outer
    end
  end
end

local function read(path)
  local f = io.open(path, "r")
  if not f then
    return nil
  end
  local s = f:read("*a")
  f:close()
  return s
end

--- conexões dos serviços de banco de um compose.yaml
---@return BancoConn[]
function M.from_compose(text, env, root)
  local out = {}
  local services = M.compose_services(text)
  local names = vim.tbl_keys(services)
  table.sort(names)
  for _, name in ipairs(names) do
    local svc = services[name]
    local kind = M.image_kind(svc.image)
    if kind then
      local e = {}
      -- env_file primeiro: o que está em environment vale mais
      for _, f in ipairs(svc.env_file) do
        f = M.expand(f, env or {})
        local abs = (f:match("^/") or f:match("^%a:")) and f or ((root or ".") .. "/" .. f)
        for k, v in pairs(M.read_env(vim.split(read(abs) or "", "\r?\n"))) do
          e[k] = v
        end
      end
      for k, v in pairs(svc.env) do
        e[k] = M.expand(v, env or {})
      end
      local c = { name = "compose · " .. name, kind = kind, service = name, root = root, from = "compose" }
      if kind == "postgres" then
        c.user, c.pass = e.POSTGRES_USER or "postgres", e.POSTGRES_PASSWORD
        c.db = e.POSTGRES_DB or c.user
      elseif kind == "mysql" then
        local root_pw = e.MYSQL_ROOT_PASSWORD or e.MARIADB_ROOT_PASSWORD
        c.user = e.MYSQL_USER or e.MARIADB_USER or "root"
        c.pass = e.MYSQL_PASSWORD or e.MARIADB_PASSWORD or root_pw
        c.db = e.MYSQL_DATABASE or e.MARIADB_DATABASE
      elseif kind == "sqlserver" then
        c.user, c.pass, c.db = "sa", e.MSSQL_SA_PASSWORD or e.SA_PASSWORD, "master"
      elseif kind == "oracle" then
        c.user = e.APP_USER or "system"
        c.pass = e.APP_USER and e.APP_USER_PASSWORD or e.ORACLE_PASSWORD
        c.db = "FREEPDB1"
      elseif kind == "mongodb" then
        c.user, c.pass = e.MONGO_INITDB_ROOT_USERNAME, e.MONGO_INITDB_ROOT_PASSWORD
        c.db = e.MONGO_INITDB_DATABASE or "admin"
      elseif kind == "redis" then
        c.pass = (svc.command or ""):match("%-%-requirepass%s+[\"']?([^\"'%s]+)")
        c.pass = c.pass and M.expand(c.pass, env or {})
      elseif kind == "cassandra" then
        c.user, c.pass = "cassandra", "cassandra"
      end
      local inner = M.kinds[kind].porta
      local outer = published(
        vim.tbl_map(function(p)
          return M.expand(p, env or {})
        end, svc.ports),
        inner
      )
      c.host, c.port, c.port_host = "127.0.0.1", outer or inner, outer ~= nil
      out[#out + 1] = c
    end
  end
  return out
end

---------------------------------------------------------------
-- Tudo o que o projeto tem
---------------------------------------------------------------
local COMPOSE = { "compose.yaml", "compose.yml", "docker-compose.yml", "docker-compose.yaml" }

--- pasta do projeto do buffer atual (onde estão .env / compose / .git)
function M.root(buf)
  local markers = vim.list_extend({ ".env", ".git" }, vim.deepcopy(COMPOSE))
  return vim.fs.root(buf or 0, markers) or vim.fn.getcwd()
end

---@return BancoConn[]
function M.collect(root)
  local out = {}
  local env = M.read_env(vim.split(read(root .. "/.env") or "", "\n"))
  vim.list_extend(out, M.from_env(env, root))
  for _, f in ipairs(COMPOSE) do
    local text = read(root .. "/" .. f)
    if text then
      vim.list_extend(out, M.from_compose(text, env, root))
      break
    end
  end
  -- .env com host de dentro do Docker ("db"): já está como serviço do compose
  out = vim.tbl_filter(function(c)
    if c.from ~= ".env" or not M.is_internal(c) then
      return true
    end
    for _, o in ipairs(out) do
      if o.service == c.host then
        return false
      end
    end
    return true
  end, out)
  local known = {} -- o SQLite que o .env já aponta não aparece duas vezes
  for _, c in ipairs(out) do
    if c.kind == "sqlite" and c.path then
      known[uv.fs_realpath(c.path) or c.path] = true
    end
  end
  for name, kind in vim.fs.dir(root, { depth = 3 }) do
    local path = root .. "/" .. name
    if
      kind == "file"
      and SQLITE_EXT[(name:match("%.(%w+)$") or ""):lower()]
      and not name:find("node_modules", 1, true)
      and not known[uv.fs_realpath(path) or path]
    then
      out[#out + 1] = { name = vim.fs.basename(name), kind = "sqlite", path = path, from = "sqlite" }
    end
  end
  vim.list_extend(out, M.session)
  return out
end

---------------------------------------------------------------
-- Comandos dos clientes
---------------------------------------------------------------
--- container do serviço do compose, pelos rótulos que o compose põe nele
--- (não depende do plugin `docker compose`) → id ou nil se não está rodando
function M.container(c)
  local out = vim.fn.system({
    "docker",
    "ps",
    "-q",
    "--filter",
    "label=com.docker.compose.service=" .. c.service,
    "--filter",
    "label=com.docker.compose.project.working_dir=" .. c.root,
  })
  return vim.v.shell_error == 0 and out:match("^(%x+)") or nil
end

--- Cliente interativo ou para rodar SQL (`batch`) → cmd, env (nil se o banco do Docker está parado).
--- Banco só do Docker: o cliente roda lá dentro (`docker exec` no container do serviço).
function M.client(c, batch)
  local k = M.kinds[c.kind]
  local env = {}
  if c.service and not c.port_host then
    local id = M.container(c)
    if not id then
      return nil
    end
    local cmd = { "docker", "exec", batch and "-i" or "-it" }
    local inner
    if c.kind == "postgres" then
      inner = { "psql", "-U", c.user, "-d", c.db }
      if batch then
        vim.list_extend(inner, { "-v", "ON_ERROR_STOP=1" })
      end
    elseif c.kind == "mysql" then
      vim.list_extend(cmd, { "-e", "MYSQL_PWD=" .. (c.pass or "") })
      inner = { "mysql", "-u", c.user, c.db }
    elseif c.kind == "oracle" then
      inner = { "sqlplus", ("%s/%s@//localhost:1521/%s"):format(c.user, c.pass or "", c.db) }
      if batch then
        table.insert(inner, 2, "-S")
      end
    elseif c.kind == "mongodb" then
      inner = { "mongosh", "--quiet" }
      if c.user then
        vim.list_extend(inner, { "-u", c.user, "-p", c.pass or "", "--authenticationDatabase", "admin" })
      end
      inner[#inner + 1] = c.db
    elseif c.kind == "redis" then
      inner = { "redis-cli" }
      if c.pass then
        vim.list_extend(cmd, { "-e", "REDISCLI_AUTH=" .. c.pass })
      end
    elseif c.kind == "cassandra" then
      inner = { "cqlsh", "-u", c.user, "-p", c.pass or "" }
    elseif c.kind == "sqlserver" then
      inner = { "/opt/mssql-tools18/bin/sqlcmd", "-C", "-S", "localhost", "-U", c.user, "-P", c.pass or "", "-d", c.db }
    end
    cmd[#cmd + 1] = id
    return vim.list_extend(cmd, inner), env
  end
  local bin = (vim.fn.executable(k.cliente) == 1 or not k.alt) and k.cliente or k.alt
  local host, port = c.host or "127.0.0.1", tostring(c.port or k.porta or "")
  local cmd
  if c.kind == "sqlite" then
    cmd = { bin, c.path }
  elseif c.kind == "postgres" then
    env.PGPASSWORD = c.pass
    env.PGSSLMODE = sslmode(c)
    env.PGSSLROOTCERT = param(c, "sslrootcert")
    cmd = { bin, "-h", host, "-p", port, "-U", c.user or "postgres", "-d", c.db or "postgres" }
    if batch then
      vim.list_extend(cmd, { "-v", "ON_ERROR_STOP=1" })
    end
  elseif c.kind == "mysql" then
    env.MYSQL_PWD = c.pass
    cmd = { bin, "-h", host, "-P", port, "-u", c.user or "root", "--protocol=TCP" }
    if c.db then
      cmd[#cmd + 1] = c.db
    end
  elseif c.kind == "sqlserver" then
    env.SQLCMDPASSWORD = c.pass
    cmd = { bin, "-S", host .. "," .. port, "-U", c.user or "sa", "-d", c.db or "master" }
    -- -C aceita qualquer certificado: só onde a conexão não pede criptografia conferida
    if encrypted(c) then
      table.insert(cmd, 2, "-N")
    end
    if not encrypted(c) or (param(c, "trustServerCertificate") or ""):lower() == "true" then
      table.insert(cmd, 2, "-C")
    end
    if batch then
      cmd[#cmd + 1] = "-b"
    end
  elseif c.kind == "oracle" then
    cmd = { bin, ("%s/%s@//%s:%s/%s"):format(c.user or "system", c.pass or "", host, port, c.db or "FREEPDB1") }
    if batch then
      table.insert(cmd, 2, "-S")
    end
  elseif c.kind == "mongodb" then
    cmd = { bin, M.url(c) }
    if batch then
      cmd[#cmd + 1] = "--quiet"
    end
  elseif c.kind == "redis" then
    env.REDISCLI_AUTH = c.pass
    cmd = { bin, "-h", host, "-p", port }
    if c.tls then
      vim.list_extend(cmd, { "--tls", "--sni", host })
    end
    if c.user then
      vim.list_extend(cmd, { "--user", c.user })
    end
    if c.db then
      vim.list_extend(cmd, { "-n", c.db })
    end
  elseif c.kind == "cassandra" then
    cmd = { bin, host, port, "-u", c.user or "cassandra", "-p", c.pass or "cassandra" }
  end
  return cmd, env, nil
end

--- avisa que o banco do Docker não está rodando
local function parado(c)
  notify(
    ("O banco “%s” não está rodando: suba com `docker compose up -d %s` (<leader>rs: tarefas)"):format(
      c.service,
      c.service
    ),
    vim.log.levels.WARN
  )
end

--- comando do cliente pronto para rodar, ou nil (e avisa o que falta)
local function client_ready(c, batch)
  local cmd, env = M.client(c, batch)
  if not cmd then
    return parado(c)
  end
  if vim.fn.executable(cmd[1]) == 0 then
    return notify(("Falta o cliente “%s”: :DevCheck instala (grupo Back-end)"):format(cmd[1]), vim.log.levels.WARN)
  end
  return cmd, env
end

--- o que o SQL precisa em volta para parar no primeiro erro e sair (Oracle)
function M.wrap_script(c, text)
  if c.kind == "oracle" then
    return "WHENEVER SQLERROR EXIT SQL.SQLCODE\nSET FEEDBACK ON\n" .. text .. "\nEXIT\n"
  end
  return text
end

---------------------------------------------------------------
-- Ponte para o banco que só existe dentro do Docker (para o lazysql)
---------------------------------------------------------------
M.pontes = {} ---@type table<string, boolean> nomes dos containers de ponte abertos

local function ponte_nome(c)
  return "nvim-ponte-" .. vim.fn.sha256(c.root .. "|" .. c.service):sub(1, 10)
end

--- sobe (ou reaproveita) a ponte e chama cb(c) com host/porta daqui
function M.ponte(c, cb)
  local nome = ponte_nome(c)
  local inner = M.kinds[c.kind].porta
  local function porta_da_ponte(after)
    vim.system({ "docker", "port", nome, tostring(inner) }, { text = true }, function(r)
      local p = r.code == 0 and tonumber((r.stdout or ""):match(":(%d+)"))
      vim.schedule(function()
        after(p)
      end)
    end)
  end
  porta_da_ponte(function(p)
    if p then
      return cb(vim.tbl_extend("force", c, { host = "127.0.0.1", port = p }))
    end
    local id = M.container(c)
    if not id then
      return parado(c)
    end
    -- rede e nome do container: o nome resolve na rede mesmo sem o apelido do serviço
    local info = vim.fn.system({
      "docker",
      "inspect",
      "-f",
      "{{.Name}} {{range $k, $v := .NetworkSettings.Networks}}{{$k}} {{end}}",
      id,
    })
    local alvo, net = info:match("^/?(%S+)%s+(%S+)")
    local res = vim
      .system({
        "docker",
        "run",
        "-d",
        "--rm",
        "--name",
        nome,
        "--network",
        net or "bridge",
        "-p",
        "127.0.0.1::" .. inner,
        "alpine/socat",
        ("TCP-LISTEN:%d,fork,reuseaddr"):format(inner),
        ("TCP:%s:%d"):format(alvo or c.service, inner),
      }, { text = true })
      :wait()
    if res.code ~= 0 then
      return notify("Não consegui abrir a ponte até o banco:\n" .. (res.stderr or ""), vim.log.levels.ERROR)
    end
    if vim.tbl_isempty(M.pontes) then
      vim.api.nvim_create_autocmd("VimLeavePre", {
        group = vim.api.nvim_create_augroup("custom_banco", { clear = true }),
        callback = M.fechar_pontes,
      })
    end
    M.pontes[nome] = true
    porta_da_ponte(function(port)
      if port then
        cb(vim.tbl_extend("force", c, { host = "127.0.0.1", port = port }))
      end
    end)
  end)
end

--- fecha as pontes abertas nesta sessão
function M.fechar_pontes()
  local nomes = vim.tbl_keys(M.pontes)
  if #nomes > 0 then
    vim.system(vim.list_extend({ "docker", "rm", "-f" }, nomes)):wait(5000)
  end
  M.pontes = {}
end

---------------------------------------------------------------
-- Ações
---------------------------------------------------------------
local function terminal(cmd, title, env)
  if _G.Snacks and Snacks.terminal then
    Snacks.terminal(
      cmd,
      { env = env, win = { position = "float", width = 0.92, height = 0.9, title = " " .. title .. " " } }
    )
  else
    vim.cmd.tabnew()
    vim.fn.jobstart(cmd, { term = true, env = env })
    vim.cmd.startinsert()
  end
end

--- <leader>Dl: o lazysql sozinho, com as conexões que ele mesmo guarda
function M.lazysql()
  if vim.fn.executable("lazysql") == 0 then
    return notify("Falta o lazysql: :DevCheck instala (grupo Back-end)", vim.log.levels.WARN)
  end
  terminal({ "lazysql", "--no-telemetry" }, "lazysql")
end

--- vi-mongo não aceita URL na linha de comando: um config dele só para esta
--- conexão, com a URL lida de uma variável de ambiente (a senha não vai para o arquivo)
function M.vimongo_config(c)
  local dir = vim.fn.stdpath("state") .. "/banco"
  vim.fn.mkdir(dir, "p")
  local path = dir .. "/vi-mongo.yaml"
  local f = assert(io.open(path, "w"))
  f:write(table.concat({
    "showConnectionPage: false",
    "showWelcomePage: false",
    "currentConnection: nvim",
    "editor:",
    "  command: " .. (vim.v.progpath ~= "" and vim.json.encode(vim.v.progpath) or "nvim"),
    "connections:",
    "  - name: nvim",
    '    url: "$NVIM_BANCO_URL"',
    "    timeout: 10",
    "",
  }, "\n"))
  f:close()
  return path
end

--- comando da tela da conexão (sem ponte: c já aponta para host/porta daqui) → cmd, env
function M.tui_cmd(c)
  local tui = M.kinds[c.kind].tui
  if tui == "lazysql" then
    return { "lazysql", "--no-telemetry", M.url(c) }, nil
  elseif tui == "dblab" then
    -- com --url a árvore de esquemas/tabelas fica vazia: vai campo a campo
    -- (--pass também na linha de comando, como o sqlplus usuario/senha@…)
    return {
      "dblab",
      "--driver",
      "oracle",
      "--host",
      c.host or "127.0.0.1",
      "--port",
      tostring(c.port or 1521),
      "--user",
      c.user or "system",
      "--pass",
      c.pass or "",
      "--db",
      c.db or "FREEPDB1",
      "--limit",
      "100",
    },
      nil
  elseif tui == "vi-mongo" then
    return { "vi-mongo", "-c", M.vimongo_config(c), "-n", "nvim" }, { NVIM_BANCO_URL = M.url(c) }
  elseif tui == "iredis" then
    -- a URL (com a senha) vai por variável que o iredis lê: fora da linha de comando/`ps`
    return { "iredis" }, { IREDIS_URL = M.url(c) }
  end
end

--- abre a conexão na tela do tipo dela (passando pela ponte, se o banco só existe no Docker)
function M.tui(c)
  local tui = M.kinds[c.kind].tui
  if not tui then
    return M.open_client(c)
  end
  if vim.fn.executable(tui) == 0 then
    if tui == "iredis" then
      return M.open_client(c) -- sem iredis: o redis-cli de sempre
    end
    return notify(("Falta o %s: :DevCheck instala (grupo Back-end)"):format(tui), vim.log.levels.WARN)
  end
  local function go(x)
    local cmd, env = M.tui_cmd(x)
    terminal(cmd, tui .. " · " .. c.name, env)
  end
  if c.service and not c.port_host then
    return M.ponte(c, go)
  end
  go(c)
end

--- abre o cliente do banco (psql, mysql, sqlite3, sqlcmd, sqlplus, mongosh, redis-cli, cqlsh)
function M.open_client(c)
  local cmd, env = client_ready(c, false)
  if cmd then
    terminal(cmd, M.kinds[c.kind].cliente .. " · " .. c.name, env)
  end
end

--- Roda `text` (um arquivo .sql, .js do Mongo, comandos do Redis…) na conexão;
--- o resultado abre numa janela embaixo
function M.run_text(c, text, label)
  local cmd, env = client_ready(c, true)
  if not cmd then
    return
  end
  local t0 = uv.hrtime()
  notify(("Rodando %s em %s…"):format(label, c.name))
  vim.system(cmd, { text = true, stdin = M.wrap_script(c, text), env = env }, function(res)
    vim.schedule(function()
      local ms = (uv.hrtime() - t0) / 1e6
      local lines = {
        ("%s %s · %s · %.0f ms%s"):format(
          res.code == 0 and "✔" or "✖",
          label,
          c.name,
          ms,
          res.code == 0 and "" or (" · código " .. res.code)
        ),
        "",
      }
      vim.list_extend(lines, vim.split(vim.trim((res.stdout or "") .. "\n" .. (res.stderr or "")), "\n"))
      vim.cmd("botright 15split")
      local buf = vim.api.nvim_create_buf(false, true)
      vim.api.nvim_win_set_buf(0, buf)
      vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
      vim.bo[buf].bufhidden = "wipe"
      vim.bo[buf].modifiable = false
      vim.keymap.set("n", "q", "<cmd>close<cr>", { buffer = buf, desc = "Fechar" })
    end)
  end)
end

--- texto a rodar: a seleção (modo visual / intervalo) ou o arquivo inteiro
local function current_text(range)
  if range then
    return table.concat(vim.api.nvim_buf_get_lines(0, range[1] - 1, range[2], false), "\n"),
      ("linhas %d–%d"):format(range[1], range[2])
  end
  local name = vim.api.nvim_buf_get_name(0)
  return table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n"),
    name ~= "" and vim.fs.basename(name) or "o buffer"
end

local function conn_label(c)
  return ("%-13s %-22s %s  [%s]"):format(M.kinds[c.kind].label, c.name, M.describe(c), c.from)
end

--- escolhe uma conexão do projeto → cb(c)
function M.pick(root, prompt, cb)
  local conns = M.collect(root)
  local items = vim.deepcopy(conns)
  items[#items + 1] = { action = "colar", label = "+ Colar uma URL de conexão (postgres://, mysql://, …)" }
  ui.select(items, prompt, function(x)
    return x.action and x.label or conn_label(x)
  end, function(x)
    if x.action == "colar" then
      return M.paste(cb)
    end
    cb(x)
  end)
end

--- nova conexão a partir de uma URL (fica nesta sessão)
function M.paste(cb)
  ui.input("URL do banco (postgres://usuario:senha@host:5432/banco, arquivo.db…)", "", function(url)
    local c = M.parse_url(url)
    if not c then
      return notify(
        "Não reconheci essa URL (postgres, mysql, sqlserver, oracle, mongodb, redis, sqlite)",
        vim.log.levels.WARN
      )
    end
    c.name = M.describe(c)
    M.add(c)
    if cb then
      cb(c)
    end
  end)
end

--- guarda uma conexão nesta sessão (a stack chama com o túnel já aberto)
function M.add(c)
  M.session = vim.tbl_filter(function(x)
    return x.name ~= c.name
  end, M.session)
  c.from = c.from ~= "sessão" and c.from or "sessão"
  M.session[#M.session + 1] = c
end

--- menu de uma conexão
function M.menu(c, root)
  local acts = {}
  local tui = M.kinds[c.kind].tui
  if tui then
    acts[#acts + 1] = { ("Abrir no %s (%s)"):format(tui, M.tuis[tui]), M.tui }
  end
  acts[#acts + 1] = { "Abrir no " .. M.kinds[c.kind].cliente .. " (terminal do banco)", M.open_client }
  local file = vim.api.nvim_buf_get_name(0)
  if file ~= "" and vim.bo.buftype == "" then
    acts[#acts + 1] = {
      "Rodar " .. vim.fs.basename(file) .. " nesta conexão",
      function(x)
        M.last[root] = x.name
        local text, label = current_text()
        M.run_text(x, text, label)
      end,
    }
  end
  acts[#acts + 1] = {
    "Copiar a URL",
    function(x)
      vim.fn.setreg("+", M.url(x) or M.describe(x))
      notify("URL copiada (tem a senha: cuidado onde cola)")
    end,
  }
  ui.select(acts, conn_label(c), function(a)
    return a[1]
  end, function(a)
    a[2](c)
  end)
end

--- <leader>Dd: conexões do projeto → menu
function M.open()
  local root = M.root()
  M.pick(root, "Bancos · " .. vim.fn.fnamemodify(root, ":~"), function(c)
    M.menu(c, root)
  end)
end

--- o banco está neste PC? Pela stack (<leader>kx) ou por um túnel (<leader>kt) o
--- endereço é 127.0.0.1, mas o banco é o do servidor.
function M.is_local(c)
  if c.kind == "sqlite" or c.service or M.is_internal(c) then
    return true
  elseif c.from == "stack" then
    return false
  end
  local host = (c.host or ""):lower():gsub("^%[(.*)%]$", "%1")
  local here = host == ""
    or host == "localhost"
    or host == "::1"
    or host == "0.0.0.0"
    or host:match("^127%.")
    or host:match("^/")
  if not here then
    return false
  end
  local tunnels = package.loaded["custom.servidores.tuneis_ssh"]
  for _, a in pairs(tunnels and tunnels.active or {}) do
    if tonumber(a.tunnel["local"]) == tonumber(c.port) then
      return false
    end
  end
  return true
end

--- <leader>Dr: roda o arquivo (ou a seleção) na última conexão usada neste projeto
---@param range? integer[] {linha1, linha2}
function M.run(range)
  local root = M.root()
  local text, label = current_text(range)
  local function go(c)
    M.last[root] = c.name
    M.run_text(c, text, label)
  end
  for _, c in ipairs(M.collect(root)) do
    if c.name == M.last[root] then
      if M.is_local(c) then
        return go(c)
      end
      return ui.ask_yes(
        ("Rodar %s em %s (%s)? Este banco não é deste PC"):format(label, c.name, M.describe(c)),
        function()
          go(c)
        end,
        true
      )
    end
  end
  M.pick(root, "Rodar " .. label .. " em…", go)
end

--- <leader>DR: escolher de novo onde o <leader>Dr roda
function M.run_choose(range)
  M.last[M.root()] = nil
  M.run(range)
end

--- A stack (<leader>kx) abriu um túnel até o banco do servidor: guarda a
--- conexão nesta sessão e abre na tela dela
function M.from_stack(nome, url)
  local c = M.parse_url(url, nome)
  if not c then
    return notify("URL de banco não reconhecida: " .. nome, vim.log.levels.ERROR)
  end
  c.from = "stack"
  M.add(c)
  M.tui(c)
end

return M
