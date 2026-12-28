------------------------------------------------------------------
-- PUBLICAR · BANCOS DA STACK: o que cada banco põe no compose do
-- servidor, o que as apps recebem e como nasce o banco de cada app.
--
-- Um container por tipo de banco no servidor. Dentro dele:
--   * app SEM "bancos" (deploy antigo): usa o banco compartilhado "app" de
--     todos os bancos ligados, como sempre foi;
--   * app COM "bancos" (escolhidos no <leader>kw): recebe só as variáveis
--     deles e ganha um banco próprio com o nome da app.
-- Todos escutam só em 127.0.0.1; as senhas nascem no servidor (~/stack/.env).
------------------------------------------------------------------
local M = {}

-- 'PRON'||'TO': a palavra só aparece se a consulta rodou (mensagem de erro não a contém)
local ORACLE_OK =
  [[echo "select 'PRON'||'TO' from dual;" | sqlplus -s -L %s/"$APP_USER_PASSWORD"@//localhost:1521/FREEPDB1 | grep -q PRONTO]]
local SQLCMD = [[/opt/mssql-tools18/bin/sqlcmd -S localhost -U sa -P "$MSSQL_SA_PASSWORD" -C -b -Q ]]
local CQL = [[cqlsh -u app -p "$APP_PASSWORD" -e ]]

--- A ordem é a do menu. Entre os relacionais, é também a prioridade do
--- DATABASE_URL (uma variável só: aponta para o primeiro que a app usa).
---   segredos   { VARIÁVEL = prefixo } criados em ~/stack/.env na 1ª vez
---   url/jdbc   endereço que a app recebe (n = nome do banco da app)
---   pronto     comando DENTRO do container que só dá certo com o banco no ar
---   criar      comando DENTRO do container que cria o banco n (pode repetir)
---   padrao_existe  a imagem já cria o banco "app" sozinha
---   exige      linhas de shell no servidor: param com "exit 1" se o banco não roda lá
---   aviso      requisito curto, no menu · nota: explicação ao ligar
---   editor     endereço para o <leader>D (lazysql, dblab, vi-mongo, iredis), pelo túnel SSH
M.lista = {
  {
    id = "postgres",
    nome = "Postgres 16",
    porta = 5432,
    relacional = true,
    laravel = "pgsql",
    segredos = { POSTGRES_PASSWORD = "" },
    segredo = "POSTGRES_PASSWORD",
    volumes = { "pg" },
    servico = [[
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
      - "127.0.0.1:5432:5432"   # só local/túnel SSH, nunca exposto]],
    url = function(n)
      return "postgresql://app:${POSTGRES_PASSWORD}@postgres:5432/" .. n
    end,
    jdbc = function(n)
      return "jdbc:postgresql://postgres:5432/" .. n
    end,
    espera = 60,
    pronto = "pg_isready -U app -d app -q",
    criar = function(n)
      return ([[psql -U app -d app -tAc "SELECT 1 FROM pg_database WHERE datname = '%s'" | grep -q 1 || psql -U app -d app -qc 'CREATE DATABASE "%s"']]):format(
        n,
        n
      )
    end,
    padrao_existe = true,
    cliente = "psql",
    editor = function(n, porta, senha)
      return ("postgresql://app:%s@127.0.0.1:%d/%s"):format(senha, porta, n)
    end,
  },
  {
    id = "mysql",
    nome = "MySQL 8.4",
    porta = 3306,
    relacional = true,
    laravel = "mysql",
    var = "MYSQL_URL",
    segredos = { MYSQL_PASSWORD = "", MYSQL_ROOT_PASSWORD = "" },
    segredo = "MYSQL_PASSWORD",
    volumes = { "mysql" },
    servico = [[
  mysql:
    image: mysql:8.4
    restart: unless-stopped
    environment:
      MYSQL_DATABASE: app
      MYSQL_USER: app
      MYSQL_PASSWORD: ${MYSQL_PASSWORD}
      MYSQL_ROOT_PASSWORD: ${MYSQL_ROOT_PASSWORD}
    volumes:
      - mysql:/var/lib/mysql
    ports:
      - "127.0.0.1:3306:3306"]],
    url = function(n)
      return "mysql://app:${MYSQL_PASSWORD}@mysql:3306/" .. n
    end,
    jdbc = function(n)
      return "jdbc:mysql://mysql:3306/" .. n
    end,
    espera = 180,
    -- por TCP: na 1ª vez o MySQL sobe um servidor provisório que só atende pelo socket
    pronto = [[mysqladmin ping -h 127.0.0.1 -uroot -p"$MYSQL_ROOT_PASSWORD" --silent]],
    criar = function(n)
      return ([[mysql -h 127.0.0.1 -uroot -p"$MYSQL_ROOT_PASSWORD" -e "CREATE DATABASE IF NOT EXISTS \`%s\`; GRANT ALL PRIVILEGES ON \`%s\`.* TO 'app'@'%%'"]]):format(
        n,
        n
      )
    end,
    -- (nome entre crases: "order" e "user" são palavras do SQL; a \ evita que o shell execute a crase)
    padrao_existe = true,
    cliente = "mysql",
    editor = function(n, porta, senha)
      return ("mysql://app:%s@127.0.0.1:%d/%s"):format(senha, porta, n)
    end,
  },
  {
    id = "oracle",
    nome = "Oracle Free 23ai",
    porta = 1521,
    relacional = true,
    var = "ORACLE_URL",
    aviso = "≥ 2 GB de RAM",
    nota = "Oracle Database Free: licença grátis da Oracle, limitada a 2 CPUs, 2 GB de RAM e 12 GB de dados. Demora alguns minutos para subir na 1ª vez.",
    memoria = 2000,
    segredos = { ORACLE_PASSWORD = "o" }, -- o Oracle não aceita senha que começa com número
    segredo = "ORACLE_PASSWORD",
    volumes = { "oracle" },
    servico = [[
  oracle:
    image: gvenzl/oracle-free:23-slim
    restart: unless-stopped
    environment:
      ORACLE_PASSWORD: ${ORACLE_PASSWORD}
      APP_USER: app
      APP_USER_PASSWORD: ${ORACLE_PASSWORD}
    volumes:
      - oracle:/opt/oracle/oradata
    ports:
      - "127.0.0.1:1521:1521"]],
    -- no Oracle cada app é um usuário (esquema) dentro do banco FREEPDB1
    usuario = function(n)
      return n
    end,
    url = function(n)
      return ("oracle://%s:${ORACLE_PASSWORD}@oracle:1521/FREEPDB1"):format(n)
    end,
    jdbc = function()
      return "jdbc:oracle:thin:@//oracle:1521/FREEPDB1"
    end,
    espera = 900,
    pronto = ORACLE_OK:format("app"),
    criar = function(n)
      return ORACLE_OK:format(n) .. (' || createAppUser %s "$APP_USER_PASSWORD" FREEPDB1'):format(n)
    end,
    padrao_existe = true,
    cliente = "sqlplus",
    editor = function(n, porta, senha)
      return ("oracle://%s:%s@127.0.0.1:%d/FREEPDB1"):format(n, senha, porta)
    end,
  },
  {
    id = "sqlserver",
    nome = "SQL Server 2022",
    porta = 1433,
    relacional = true,
    laravel = "sqlsrv",
    var = "MSSQL_URL",
    aviso = "≥ 2 GB de RAM, só x86-64",
    nota = "SQL Server: ligar este banco é aceitar a licença da Microsoft. Sobe a edição Express (grátis, 10 GB por banco).",
    memoria = 2000,
    segredos = { MSSQL_PASSWORD = "Aa1" }, -- o SQL Server exige maiúscula, minúscula e número
    segredo = "MSSQL_PASSWORD",
    volumes = { "mssql" },
    servico = [[
  sqlserver:
    image: mcr.microsoft.com/mssql/server:2022-latest
    restart: unless-stopped
    environment:
      ACCEPT_EULA: "Y"          # ligar este banco = aceitar a licença da Microsoft
      MSSQL_PID: Express
      MSSQL_SA_PASSWORD: ${MSSQL_PASSWORD}
    volumes:
      - mssql:/var/opt/mssql
    ports:
      - "127.0.0.1:1433:1433"]],
    url = function(n)
      return ("sqlserver://app:${MSSQL_PASSWORD}@sqlserver:1433?database=%s&encrypt=disable"):format(n)
    end,
    jdbc = function(n)
      return ("jdbc:sqlserver://sqlserver:1433;databaseName=%s;encrypt=false"):format(n)
    end,
    exige = {
      'if [ "$(uname -m)" != x86_64 ]; then echo "ERRO: o SQL Server só tem imagem para x86-64 e este servidor é $(uname -m). Desmarque-o em <leader>kx."; exit 1; fi',
    },
    espera = 240,
    pronto = SQLCMD .. '"SELECT 1"',
    -- o login "app" (mesma senha do sa) é o dono do banco de cada app
    criar = function(n)
      return SQLCMD
        .. ([["IF SUSER_ID('app') IS NULL CREATE LOGIN app WITH PASSWORD = '$MSSQL_SA_PASSWORD', CHECK_POLICY = OFF; IF DB_ID('%s') IS NULL CREATE DATABASE [%s]; ALTER AUTHORIZATION ON DATABASE::[%s] TO app"]]):format(
          n,
          n,
          n
        )
    end,
    cliente = "sqlcmd",
    editor = function(n, porta, senha)
      return ("sqlserver://app:%s@127.0.0.1:%d/%s?trustServerCertificate=true"):format(senha, porta, n)
    end,
  },
  {
    id = "mongodb",
    nome = "MongoDB 8",
    porta = 27017,
    aviso = "CPU com AVX",
    nota = "MongoDB 8: em servidor x86-64 a CPU precisa ter AVX (VPS muito antigas ou baratas podem não ter). O Aplicar confere e avisa.",
    segredos = { MONGO_PASSWORD = "" },
    segredo = "MONGO_PASSWORD",
    volumes = { "mongo" },
    servico = [[
  mongodb:
    image: mongo:8
    restart: unless-stopped
    environment:
      MONGO_INITDB_ROOT_USERNAME: app
      MONGO_INITDB_ROOT_PASSWORD: ${MONGO_PASSWORD}
    volumes:
      - mongo:/data/db
    ports:
      - "127.0.0.1:27017:27017"]],
    env = function(n)
      return { ("MONGODB_URL: mongodb://app:${MONGO_PASSWORD}@mongodb:27017/%s?authSource=admin"):format(n) }
    end,
    exige = {
      'if [ "$(uname -m)" = x86_64 ] && ! grep -qw avx /proc/cpuinfo; then echo "ERRO: o MongoDB 5 ou mais novo precisa de CPU com AVX e a deste servidor não tem. Desmarque-o em <leader>kx."; exit 1; fi',
    },
    cliente = "mongosh",
    editor = function(n, porta, senha)
      return ("mongodb://app:%s@127.0.0.1:%d/%s?authSource=admin"):format(senha, porta, n)
    end,
  },
  {
    id = "cassandra",
    nome = "Cassandra 5",
    porta = 9042,
    aviso = "≥ 2 GB de RAM",
    nota = "Cassandra: demora 1 a 2 minutos para subir e sobe limitado a 512 MB de heap.",
    memoria = 2000,
    segredos = { CASSANDRA_PASSWORD = "" },
    segredo = "CASSANDRA_PASSWORD",
    volumes = { "cassandra" },
    -- a imagem vem sem login: o comando liga a senha, e o healthcheck cria o
    -- usuário "app" na 1ª vez e desliga o login padrão (cassandra/cassandra)
    servico = [[
  cassandra:
    image: cassandra:5
    restart: unless-stopped
    command:
      - bash
      - -c
      - |
        sed -i -e 's/^authenticator:.*/authenticator: PasswordAuthenticator/' \
               -e 's/^authorizer:.*/authorizer: CassandraAuthorizer/' /etc/cassandra/cassandra.yaml
        exec docker-entrypoint.sh cassandra -f
    environment:
      MAX_HEAP_SIZE: 512M
      HEAP_NEWSIZE: 128M
      APP_PASSWORD: ${CASSANDRA_PASSWORD}
    volumes:
      - cassandra:/var/lib/cassandra
    healthcheck:
      test:
        - CMD-SHELL
        - |
          q() { cqlsh -u "$$1" -p "$$2" -e "$$3" >/dev/null 2>&1; }
          q app "$$APP_PASSWORD" "SELECT now() FROM system.local" && exit 0
          q cassandra cassandra "CREATE ROLE IF NOT EXISTS app WITH PASSWORD = '$$APP_PASSWORD' AND LOGIN = true AND SUPERUSER = true" || exit 1
          q app "$$APP_PASSWORD" "ALTER ROLE cassandra WITH LOGIN = false"
          exit 1
      interval: 10s
      timeout: 30s
      retries: 30
      start_period: 60s
    ports:
      - "127.0.0.1:9042:9042"]],
    env = function(n)
      return {
        "CASSANDRA_HOSTS: cassandra",
        'CASSANDRA_PORT: "9042"',
        "CASSANDRA_DC: datacenter1",
        "CASSANDRA_KEYSPACE: " .. n,
        "CASSANDRA_USER: app",
        "CASSANDRA_PASSWORD: ${CASSANDRA_PASSWORD}",
      }
    end,
    espera = 600,
    pronto = CQL .. '"SELECT now() FROM system.local"',
    criar = function(n)
      return CQL
        .. ([["CREATE KEYSPACE IF NOT EXISTS \"%s\" WITH replication = {'class': 'SimpleStrategy', 'replication_factor': 1}"]]):format(
          n
        )
    end,
    cliente = "cqlsh",
    -- Cassandra não tem tela no <leader>D: abre o cqlsh num terminal
    terminal = function(n, porta, senha)
      return { "cqlsh", "127.0.0.1", tostring(porta), "-u", "app", "-p", senha, "-k", n }
    end,
  },
  {
    id = "redis",
    nome = "Redis 7",
    porta = 6379,
    compartilhado = true, -- sem banco por app: todas usam o mesmo
    segredos = { REDIS_PASSWORD = "" },
    segredo = "REDIS_PASSWORD",
    volumes = { "redis" },
    servico = [[
  redis:
    image: redis:7-alpine
    restart: unless-stopped
    command: redis-server --appendonly yes --requirepass ${REDIS_PASSWORD}
    volumes:
      - redis:/data
    ports:
      - "127.0.0.1:6379:6379"]],
    env = function()
      return { "REDIS_URL: redis://:${REDIS_PASSWORD}@redis:6379" }
    end,
    cliente = "redis-cli",
    editor = function(_, porta, senha)
      return ("redis://:%s@127.0.0.1:%d"):format(senha, porta)
    end,
  },
}

M.por_id = {}
for _, b in ipairs(M.lista) do
  M.por_id[b.id] = b
end

--- bancos ligados neste servidor, na ordem do menu
function M.ligados(st)
  return vim.tbl_filter(function(b)
    return st[b.id] == true
  end, M.lista)
end

--- "Postgres 16, Redis 7" (ou "nenhum")
function M.resumo(st)
  local nomes = vim.tbl_map(function(b)
    return b.nome
  end, M.ligados(st))
  return #nomes > 0 and table.concat(nomes, ", ") or "nenhum"
end

--- nome do banco da app: "app" (compartilhado) nos deploys antigos; senão o
--- nome da app num formato que todo banco aceita ("minha-loja" → "minha_loja")
function M.nome_do_banco(d)
  if not d.bancos then
    return "app"
  end
  local n = d.name:gsub("[^a-z0-9]", "_")
  return n:match("^%a") and n or ("app_" .. n)
end

--- bancos que a app usa, entre os ligados (deploy antigo = todos os ligados)
function M.da_app(st, d)
  if d.mode == "systemd" then
    return {}
  end
  return vim.tbl_filter(function(b)
    return d.bancos == nil or vim.tbl_contains(d.bancos, b.id)
  end, M.ligados(st))
end

--- variáveis de ambiente e depends_on de uma app → env, deps
function M.env(st, d)
  local n = M.nome_do_banco(d)
  local env, deps, principal = {}, {}, nil
  local usados = M.da_app(st, d)
  for _, b in ipairs(usados) do
    deps[#deps + 1] = b.id
    principal = principal or (b.relacional and b) or nil
  end
  if principal then
    local b = principal
    local usuario = b.usuario and b.usuario(n) or "app"
    vim.list_extend(env, {
      "DATABASE_URL: " .. b.url(n),
      "SPRING_DATASOURCE_URL: " .. b.jdbc(n),
      "SPRING_DATASOURCE_USERNAME: " .. usuario,
      ("SPRING_DATASOURCE_PASSWORD: ${%s}"):format(b.segredo),
    })
    -- nomes que o Laravel lê; só para quem escolheu os bancos (deploy antigo fica como estava)
    if d.bancos and b.laravel then
      vim.list_extend(env, {
        "DB_CONNECTION: " .. b.laravel,
        "DB_HOST: " .. b.id,
        ('DB_PORT: "%d"'):format(b.porta),
        "DB_DATABASE: " .. n,
        "DB_USERNAME: " .. usuario,
        ("DB_PASSWORD: ${%s}"):format(b.segredo),
      })
    end
  end
  for _, b in ipairs(usados) do
    if b.var then
      env[#env + 1] = b.var .. ": " .. b.url(n)
    elseif b.env then
      vim.list_extend(env, b.env(n))
    end
  end
  return env, deps
end

--- nomes de banco que precisam existir em cada banco ligado → { [id] = { "app", "loja" } }
function M.a_criar(st, apps)
  local out = {}
  for _, b in ipairs(M.ligados(st)) do
    if b.criar then
      local nomes, visto = {}, {}
      local function add(n)
        if not visto[n] then
          visto[n] = true
          nomes[#nomes + 1] = n
        end
      end
      if not b.padrao_existe then
        add("app") -- a imagem não cria o banco padrão sozinha
      end
      for _, d in ipairs(apps) do
        if d.bancos and vim.tbl_contains(M.da_app(st, d), b) then
          add(M.nome_do_banco(d))
        end
      end
      if #nomes > 0 then
        out[b.id] = nomes
      end
    end
  end
  return out
end

--- linhas do script do servidor: senhas novas e o que impede um banco de rodar lá
function M.linhas_antes(st)
  local out = {}
  -- Postgres e Redis: sempre (era assim antes dos outros bancos existirem)
  local sempre = { postgres = true, redis = true }
  for _, b in ipairs(M.lista) do
    if st[b.id] or sempre[b.id] then
      local vars = vim.tbl_keys(b.segredos)
      table.sort(vars)
      for _, var in ipairs(vars) do
        out[#out + 1] = ("grep -q '^%s=' .env || echo \"%s=%s$(rnd)\" >> .env"):format(var, var, b.segredos[var])
      end
    end
  end
  local pesados = {}
  for _, b in ipairs(M.ligados(st)) do
    vim.list_extend(out, b.exige or {})
    if b.memoria then
      pesados[#pesados + 1] = b.nome
    end
  end
  if #pesados > 0 then
    vim.list_extend(out, {
      "read -r _ kb _ < /proc/meminfo",
      ('if [ "$((kb / 1024))" -lt %d ]; then echo "AVISO: este servidor tem $((kb / 1024)) MB de RAM; %s pede cerca de 2 GB cada e pode não subir."; fi'):format(
        1900 * #pesados,
        table.concat(pesados, " e ")
      ),
    })
  end
  return out
end

--- linhas do script: sobe os bancos, espera cada um e cria o banco de cada app
function M.linhas_criar(st, apps, sh)
  local criar = M.a_criar(st, apps)
  if not next(criar) then
    return {}
  end
  local out = {
    "",
    "# bancos primeiro: espera cada um ficar pronto e cria o banco de cada app",
    "pronto() { # serviço, segundos, comando dentro do container",
    '  n=0; until $DC exec -T "$1" sh -c "$3" >/dev/null 2>&1; do',
    '    n=$((n + 3)); if [ "$n" -ge "$2" ]; then echo "ERRO: $1 não ficou pronto em $2 s. Últimos logs:"; $DC logs --tail 30 "$1"; exit 1; fi',
    "    sleep 3",
    "  done",
    "}",
  }
  local ids = {}
  for _, b in ipairs(M.ligados(st)) do
    if criar[b.id] then
      ids[#ids + 1] = b.id
    end
  end
  out[#out + 1] = "$DC up -d " .. table.concat(ids, " ")
  for _, id in ipairs(ids) do
    local b = M.por_id[id]
    out[#out + 1] = ('echo "esperando %s..."; pronto %s %d %s'):format(b.nome, id, b.espera, sh(b.pronto))
    for _, n in ipairs(criar[id]) do
      out[#out + 1] = ('$DC exec -T %s sh -c %s && echo "banco %s pronto em %s"'):format(id, sh(b.criar(n)), n, b.nome)
    end
  end
  return out
end

return M
