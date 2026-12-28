-- Publicar/deploy em servidor
local H = ...
local ok, section, wait, tmp, root, O, uv = H.ok, H.section, H.wait, H.tmp, H.root, H.O, vim.uv
local Preparar = require("custom.servidores.publicar.preparar_servidor")
local Publicar = require("custom.servidores.publicar")
local Stack = require("custom.servidores.publicar.containers_do_servidor")
local ui = require("custom.base.avisos_e_perguntas")
local files = Stack.stack_files(
  { server = "vps", proxy = "caddy", email = "", postgres = true, redis = true, cloudflared = false },
  {
    { name = "api", mode = "docker", port = 3000, publish = { mode = "sslip", domain = "api.1-2-3-4.sslip.io" } },
  }
)
ok(
  files["compose.yaml"]:find("postgres:") and files["Caddyfile"]:find("reverse_proxy 127.0.0.1:3000"),
  "stack de containers (compose + Caddy)"
)
section("Stack: outros bancos e banco por app")
do
  local Bancos = require("custom.servidores.publicar.bancos_do_servidor")
  local antigo = { name = "api", mode = "docker", port = 3000 }
  local so_pg = Stack.stack_files({ server = "vps", postgres = true, redis = true }, { antigo })["compose.yaml"]
  ok(
    so_pg:find("DATABASE_URL: postgresql://app:${POSTGRES_PASSWORD}@postgres:5432/app", 1, true)
      and so_pg:find("REDIS_URL: redis://:${REDIS_PASSWORD}@redis:6379", 1, true)
      and so_pg:find("depends_on: [postgres, redis]", 1, true)
      and not so_pg:find("DB_CONNECTION"),
    "deploy antigo (sem escolher bancos): mesmas variáveis de antes, banco compartilhado “app”",
    so_pg
  )
  local todos = { server = "vps" }
  for _, b in ipairs(Bancos.lista) do
    todos[b.id] = true
  end
  local loja = { name = "minha-loja", mode = "docker", port = 8000, bancos = { "mysql", "mongodb" } }
  local notas = { name = "9notas", mode = "docker", port = 8001, bancos = { "sqlserver", "oracle", "cassandra" } }
  local site = { name = "site", mode = "docker", port = 8002, bancos = {} }
  local c = Stack.stack_files(todos, { loja, notas, site, antigo })["compose.yaml"]
  local function bloco(nome)
    return c:match("\n  " .. vim.pesc(nome) .. ":\n(.-)\n\n") or c:match("\n  " .. vim.pesc(nome) .. ":\n(.*)$") or ""
  end
  local servicos = true
  for _, img in ipairs({
    "postgres:16",
    "mysql:8.4",
    "gvenzl/oracle-free:23",
    "mcr.microsoft.com/mssql/server:2022",
    "mongo:8",
    "cassandra:5",
    "redis:7",
  }) do
    servicos = servicos and c:find("image: " .. img, 1, true) ~= nil
  end
  ok(servicos, "cada banco ligado vira um serviço do compose", c)
  local portas_locais = true
  for porta in c:gmatch('%- "([^"]+):%d+"') do
    portas_locais = portas_locais and (porta:find("^127%.0%.0%.1:") ~= nil)
  end
  ok(portas_locais, "todo banco (e app) escuta só em 127.0.0.1")
  local l = bloco("minha-loja")
  ok(
    l:find("DATABASE_URL: mysql://app:${MYSQL_PASSWORD}@mysql:3306/minha_loja", 1, true)
      and l:find("MYSQL_URL: mysql://app:${MYSQL_PASSWORD}@mysql:3306/minha_loja", 1, true)
      and l:find("DB_CONNECTION: mysql", 1, true)
      and l:find("DB_DATABASE: minha_loja", 1, true)
      and l:find("MONGODB_URL: mongodb://app:${MONGO_PASSWORD}@mongodb:27017/minha_loja?authSource=admin", 1, true)
      and l:find("depends_on: [mysql, mongodb]", 1, true)
      and not l:find("postgres")
      and not l:find("REDIS_URL"),
    "app com bancos escolhidos: só as variáveis deles e banco com o nome da app",
    l
  )
  local n = bloco("9notas")
  ok(
    -- ordem do DATABASE_URL: Postgres, MySQL, Oracle, SQL Server → aqui o Oracle vem antes
    n:find("DATABASE_URL: oracle://app_9notas:${ORACLE_PASSWORD}@oracle:1521/FREEPDB1", 1, true)
      and n:find("SPRING_DATASOURCE_USERNAME: app_9notas", 1, true)
      and n:find(
        "MSSQL_URL: sqlserver://app:${MSSQL_PASSWORD}@sqlserver:1433?database=app_9notas&encrypt=disable",
        1,
        true
      )
      and n:find("CASSANDRA_KEYSPACE: app_9notas", 1, true),
    "DATABASE_URL aponta para o primeiro relacional da app; nome que começa com número ganha prefixo",
    n
  )
  ok(
    not bloco("site"):find("depends_on") and not bloco("site"):find("_URL"),
    "app sem banco não recebe variável de banco",
    bloco("site")
  )
  ok(
    bloco("api"):find("DATABASE_URL: postgresql://app:${POSTGRES_PASSWORD}@postgres:5432/app", 1, true)
      and bloco("api"):find("MONGODB_URL: mongodb://app:${MONGO_PASSWORD}@mongodb:27017/app", 1, true),
    "deploy antigo com bancos novos ligados: recebe todos, no banco “app”",
    bloco("api")
  )
  local script = Stack.stack_script(todos, { loja, notas, site, antigo })
  ok(
    script:find("MSSQL_PASSWORD=Aa1$(rnd)", 1, true)
      and script:find("ORACLE_PASSWORD=o$(rnd)", 1, true)
      and script:find("MYSQL_ROOT_PASSWORD=$(rnd)", 1, true),
    "senhas novas nascem no servidor (SQL Server e Oracle com o prefixo que eles exigem)"
  )
  ok(
    script:find("grep -qw avx /proc/cpuinfo", 1, true) and script:find('"$(uname -m)" != x86_64', 1, true),
    "o script confere AVX (MongoDB) e x86-64 (SQL Server) antes de subir"
  )
  local up_bancos, up_tudo =
    script:find("$DC up -d mysql oracle sqlserver cassandra", 1, true),
    script:find("$DC up -d --remove-orphans", 1, true)
  ok(
    up_bancos
      and up_bancos < up_tudo
      and script:find("CREATE DATABASE IF NOT EXISTS \\`minha_loja\\`", 1, true)
      and script:find("createAppUser app_9notas", 1, true)
      and script:find("CREATE DATABASE [app_9notas]", 1, true)
      and script:find('CREATE KEYSPACE IF NOT EXISTS \\"app_9notas\\"', 1, true),
    "os bancos sobem antes das apps e o banco de cada app é criado",
    script
  )
  local legado = Stack.stack_script({ server = "vps", postgres = true, redis = true }, { antigo })
  ok(
    not legado:find("pronto()", 1, true)
      and legado:find("POSTGRES_PASSWORD=$(rnd)", 1, true)
      and not legado:find("MYSQL"),
    "stack antiga (Postgres + Redis, sem banco por app): o script não ganha passos novos"
  )
  local abriveis = Stack.bancos_abriveis(todos, { loja, notas, site, antigo })
  local nomes = vim.tbl_map(function(x)
    return x.banco.id .. "/" .. x.nome
  end, abriveis)
  ok(
    vim.tbl_contains(nomes, "mysql/minha_loja")
      and vim.tbl_contains(nomes, "mysql/app")
      and vim.tbl_contains(nomes, "redis/app")
      and not vim.tbl_contains(nomes, "redis/minha_loja")
      and not vim.tbl_contains(nomes, "postgres/minha_loja"),
    "abrir no editor: lista o banco compartilhado e o de cada app que usa aquele banco",
    table.concat(nomes, " ")
  )
  local b = Bancos.por_id
  ok(
    b.postgres.editor("loja", 15432, "s3") == "postgresql://app:s3@127.0.0.1:15432/loja"
      and b.oracle.editor("loja", 11521, "s3") == "oracle://loja:s3@127.0.0.1:11521/FREEPDB1"
      and b.cassandra.terminal("loja", 19042, "s3")[1] == "cqlsh"
      and b.cassandra.editor == nil,
    "endereços do editor passam pelo túnel local; Cassandra abre o cqlsh"
  )
  local pasta = tmp .. "/adivinha"
  vim.fn.mkdir(pasta, "p")
  vim.fn.writefile(
    { "services:", "  db:", "    image: mcr.microsoft.com/mssql/server:2022-latest", "  cache:", "    image: redis:8" },
    pasta .. "/compose.yaml"
  )
  ok(
    vim.deep_equal(Publicar.guess_dbs(pasta), { "sqlserver", "redis" }) and #Publicar.guess_dbs(tmp) == 0,
    "o deploy sugere os bancos pelo compose.yaml do projeto",
    vim.inspect(Publicar.guess_dbs(pasta))
  )
end

vim.fn.mkdir(tmp .. "/site", "p")
vim.fn.writefile({ "<h1>oi</h1>" }, tmp .. "/site/index.html")
ok(Publicar.project_kind(tmp .. "/site") == "static", "site só com index.html é reconhecido (Dockerfile estático)")
-- sem .git/Dockerfile, o projeto é a pasta do index.html aberto, não a pasta onde o Neovim abriu
vim.fn.mkdir(tmp .. "/site/css", "p")
vim.fn.writefile({ "h1{}" }, tmp .. "/site/css/a.css")
vim.cmd.edit(vim.fn.fnameescape(tmp .. "/site/css/a.css"))
ok(
  -- realpath dos dois lados: no macOS a pasta temporária é /var → /private/var
  vim.uv.fs_realpath(Publicar.project_root()) == vim.uv.fs_realpath(tmp .. "/site"),
  "projeto = pasta do index.html",
  Publicar.project_root()
)
vim.cmd("bwipeout!")
ok(
  Publicar.app_name("/x/Área de Trabalho") == "area-de-trabalho" and Publicar.app_name("/x/Web") == "web",
  "nome da app sem acento"
)
ok(
  ui.valid_port("8080") == 8080
    and not ui.valid_port("abc")
    and not ui.valid_port("70000")
    and not ui.valid_port("80", 1024),
  "porta validada"
)
local ipf = Stack.stack_files(
  { server = "s" },
  { { name = "web", mode = "docker", port = 8080, publish = { mode = "ip", public_port = 18081 } } }
)
ok(ipf["compose.yaml"]:find('"0.0.0.0:18081:8080"', 1, true), "publicar por IP:porta mapeia a porta pública")
ok(
  require("custom.servidores.ssh")
    .ssh_error_hint({ user = "root", host = "1.2.3.4" }, "Permission denied (publickey)")
    :find("PermitRootLogin"),
  "dica quando o servidor recusa root"
)
local us = Preparar.user_script({ root = true }, "deploy")
ok(
  us:find("getent group sudo", 1, true) and us:find('^sudo%(%) { "%$@"; }'),
  "criar usuário como root mantém 'getent group sudo'",
  us
)
local sd = Publicar.systemd_script({ name = "api", port = 3000, exec = "node app.js --port $PORT --x 50%" })
ok(
  sd:find("--port \\$PORT", 1, true) and sd:find("50%%", 1, true),
  "comando systemd chega intacto ($ escapado, % dobrado)",
  sd
)
local apps2 = {
  { name = "api", mode = "docker", port = 3000, publish = { mode = "sslip", domain = "api.1-2-3-4.sslip.io" } },
  { name = "web", mode = "docker", port = 8080, publish = { mode = "ip", public_port = 18081 } },
}
local ds = Stack.stack_script(
  { server = "vps", proxy = "caddy", email = "" },
  apps2,
  { build = "api", check = apps2[1] }
)
ok(
  ds:find("$DC build api", 1, true)
    and ds:find("$DC up -d --remove-orphans $SVCS", 1, true)
    and not ds:find("up -d --remove-orphans --build", 1, true),
  "deploy constrói a app e sobe o stack inteiro (o proxy sobe já no 1º deploy)",
  ds
)
ok(
  ds:find("until no_ar 3000", 1, true)
    and ds:find("exit 1", 1, true)
    and ds:find("--resolve 'api.1-2-3-4.sslip.io:80:127.0.0.1'", 1, true),
  "deploy confere se a app e o proxy respondem"
)
ok(
  Stack.local_port(apps2[2]) == 18081 and Stack.local_port(apps2[1]) == 3000,
  "porta conferida no servidor (IP:porta = a pública)"
)
ok(
  ds:find('iptables -C INPUT -p tcp --dport "$1" -m conntrack --ctstate NEW -j ACCEPT', 1, true),
  "iptables confere a mesma regra que insere (não duplica)"
)
if vim.fn.executable("bash") == 1 and not O.is_win then
  local sdeploy = Publicar.systemd_script({ name = "api", port = 3000, exec = "npm start" })
    .. "\n"
    .. Stack.stack_script({ server = "vps", proxy = "nginx", email = "a@b.c" }, apps2, { check = apps2[2] })
  local r = vim.system({ "bash", "-n" }, { stdin = ds .. "\n" .. sdeploy }):wait()
  ok(r.code == 0, "scripts de deploy sem erro de sintaxe (bash -n)", r.stderr)
end
ok(
  Publicar.public_hint(apps2[2], { host = "192.168.0.9" }):find("rede local")
    and Publicar.public_hint(apps2[2], { host = "1.2.3.4" }):find("Security List")
    and Publicar.public_hint(apps2[1], { host = "1.2.3.4" }, 60):find("certificado"),
  "dica quando o endereço público não responde"
)
-- conferência "no ar" deste PC contra um servidor HTTP de verdade (local)
local srv_http = uv.new_tcp()
srv_http:bind("127.0.0.1", 0)
srv_http:listen(8, function()
  local c = uv.new_tcp()
  srv_http:accept(c)
  c:read_start(function(_, data)
    if data then
      c:write("HTTP/1.0 200 OK\r\nContent-Length: 2\r\n\r\nok", function()
        c:close()
      end)
    end
  end)
end)
local hport = srv_http:getsockname().port
local live
Publicar.check_public(
  { name = "web", mode = "docker", port = hport, publish = { mode = "ip", public_port = hport } },
  { host = "127.0.0.1" },
  function(good)
    live = good
  end
)
wait(function()
  return live ~= nil
end, 20000)
srv_http:close()
ok(live == true, "deploy confere deste PC que o endereço público responde", tostring(live))

---------------------------------------------------------------
section("Cenários: assistente de publicar (erros simples)")
do
  local user, ESC = H.user, H.ESC
  local Publicar = require("custom.servidores.publicar")
  local proj = tmp .. "/Meu Site"
  vim.fn.mkdir(proj, "p")
  vim.fn.writefile({ "<h1>oi</h1>" }, proj .. "/index.html")
  vim.cmd.edit(vim.fn.fnameescape(proj .. "/index.html"))
  H.with_data({
    servers = { { name = "vps", host = "1.2.3.4", port = 2222, user = "deploy" } },
    deploys = { { name = "web", server = "vps", dir = "/outro/projeto", mode = "docker", port = 8080 } },
  }, function(Dd)
    local r = user({
      "Meu Site", -- nome inválido → pergunta de novo
      "web", -- válido, mas já existe em vps (outro projeto) → pergunta de novo
      "vps",
      "web-2",
      "Container",
      "abc", -- porta inválida → pergunta de novo
      "8080",
      "IP:porta",
      "2222", -- porta do SSH → pergunta de novo
      "8081",
      "Não", -- primeiro deploy agora?
    }, function()
      Publicar.project()
    end)
    local mine = vim.tbl_filter(function(d)
      return d.name == "web-2"
    end, Dd.load().deploys)[1]
    ok(
      r.said("Nome inválido")
        and r.said("Já existe a app web")
        and r.said("Porta inválida")
        and r.said("é a do SSH"),
      "nome inválido, nome repetido no servidor, porta com letras e porta do SSH: explicam e perguntam de novo",
      r.all()
    )
    ok(
      mine and mine.port == 8080 and mine.publish.public_port == 8081 and #Dd.load().deploys == 2,
      "deploy salvo sem sobrescrever a app de outro projeto",
      vim.inspect(Dd.load().deploys)
    )
    ok(
      r.left == 0,
      "todas as respostas foram usadas (nenhuma pergunta a mais ou a menos)",
      r.left .. " sobrando · " .. vim.inspect(r.prompts)
    )
  end)
  vim.cmd("bwipeout!")
  ok(
    Publicar.check_domain("https://api.site.com.br/x")
      and not Publicar.check_domain("1.2.3.4")
      and not Publicar.check_domain("meu site.com")
      and not Publicar.check_domain("localhost"),
    "domínio: aceita colado com https://, recusa IP, espaço e nome sem ponto"
  )
end

section("Publicar: reconhece Python e Laravel")
do
  local P = require("custom.servidores.publicar")
  local py = H.tmp .. "/py-fastapi"
  vim.fn.mkdir(py .. "/app", "p")
  vim.fn.writefile({ "fastapi==0.141.1", "uvicorn" }, py .. "/requirements.txt")
  vim.fn.writefile({ "" }, py .. "/app/main.py")
  local kind, port = P.project_kind(py)
  H.ok(kind == "python" and port == 8000, "requirements.txt → Python (porta 8000)", tostring(kind))
  H.ok(
    P.python_cmd(py, 8000):find('"app.main:app"', 1, true),
    "FastAPI em app/main.py → uvicorn app.main:app",
    P.python_cmd(py, 8000)
  )
  local dj = H.tmp .. "/py-django"
  vim.fn.mkdir(dj .. "/meusite", "p")
  vim.fn.writefile({ "django", "gunicorn" }, dj .. "/requirements.txt")
  vim.fn.writefile({ "" }, dj .. "/manage.py")
  vim.fn.writefile({ "" }, dj .. "/meusite/wsgi.py")
  H.ok(
    P.python_cmd(dj, 8000):find('"meusite.wsgi"', 1, true),
    "Django → gunicorn <projeto>.wsgi",
    P.python_cmd(dj, 8000)
  )
  local lv = H.tmp .. "/laravel"
  vim.fn.mkdir(lv, "p")
  for _, f in ipairs({ "artisan", "composer.json", "package.json" }) do
    vim.fn.writefile({ "" }, lv .. "/" .. f)
  end
  H.ok(P.project_kind(lv) == "laravel", "artisan + composer.json → Laravel (mesmo com package.json do Vite)")
end

---------------------------------------------------------------
-- O que não pode se perder num deploy (servidor de mentira: H.fake_server)
---------------------------------------------------------------
local function write(path, text)
  vim.fn.mkdir(vim.fs.dirname(path), "p")
  local f = assert(io.open(path, "wb"))
  f:write(text)
  f:close()
end
local function read(path)
  local f = io.open(path, "rb")
  local text = f and f:read("*a")
  if f then
    f:close()
  end
  return text
end
local unix = not O.is_win and vim.fn.executable("bash") == 1

if unix then
  local srv = { name = "vps", host = "1.2.3.4", user = "deploy" }
  --- envia e espera → { ok, erro }, r (perguntas e avisos)
  local function upload(d, answers, opts, without_rsync)
    local res
    local r = H.user(answers, function()
      H.with(O, {
        has = function(b)
          return not (without_rsync and b == "rsync") and vim.fn.executable(b) == 1
        end,
      }, function()
        Publicar.upload(d, srv, function(...)
          res = { ... }
        end, opts)
        wait(function()
          return res ~= nil
        end, 20000)
      end)
    end)
    return res or { false, "sem resposta" }, r
  end
  local function project()
    local dir = tmp .. "/proj-" .. uv.hrtime()
    write(dir .. "/app.js", "novo")
    write(dir .. "/src/a b.js", "novo")
    return { name = "api", server = "vps", dir = dir, mode = "docker", port = 3000 }
  end
  local function old_version(home)
    write(home .. "/apps/api/app.js", "velho")
    write(home .. "/apps/api/src/sumiu.js", "velho")
    write(home .. "/apps/api/uploads/foto 1.png", "cliente")
    write(home .. "/apps/api/banco.db", "dados")
    write(home .. "/apps/api/.env", "SENHA=1")
  end

  for _, way in ipairs({ { "rsync", false }, { "tar | ssh", true } }) do
    local label, no_rsync = way[1], way[2]
    if no_rsync or vim.fn.executable("rsync") == 1 then
      section("Deploy não apaga o que a app gravou · " .. label)
      H.caso("mantém os dados", function()
        H.fake_server(function(home)
          old_version(home)
          local app = home .. "/apps/api/"
          local res, r = upload(project(), { "Continuar" }, nil, no_rsync)
          ok(
            res[1] and read(app .. "app.js") == "novo" and read(app .. "src/a b.js") == "novo",
            "o código novo chega",
            vim.inspect(res)
          )
          ok(
            read(app .. "uploads/foto 1.png") == "cliente"
              and read(app .. "banco.db") == "dados"
              and read(app .. ".env") == "SENHA=1",
            "uploads, SQLite e .env continuam (Enter = não apagar nada)",
            vim.inspect(r.prompts)
          )
          ok(
            (r.prompts[1] or ""):find("O que apagar?", 1, true),
            "pergunta antes, com o que só existe lá",
            r.prompts[1]
          )
        end)
      end)
      H.caso("apaga só o marcado", function()
        H.fake_server(function(home)
          old_version(home)
          local app = home .. "/apps/api/"
          local res = upload(project(), { "src/sumiu.js", "Continuar", "Sim" }, nil, no_rsync)
          ok(
            res[1] and not read(app .. "src/sumiu.js") and read(app .. "uploads/foto 1.png") == "cliente",
            "apaga só o arquivo marcado, depois de confirmar",
            vim.inspect(res)
          )
        end)
      end)
      H.caso("Esc cancela", function()
        H.fake_server(function(home)
          old_version(home)
          local res = upload(project(), { H.ESC }, nil, no_rsync)
          ok(
            res[1] == false and read(home .. "/apps/api/app.js") == "velho",
            "Esc na pergunta: nada é enviado nem apagado",
            vim.inspect(res)
          )
        end)
      end)
      H.caso("sem os .env recusados", function()
        H.fake_server(function(home)
          local d = project()
          write(d.dir .. "/.env.local", "x")
          write(d.dir .. "/.env.production", "y")
          local res = upload(d, {}, { sem = { ".env.local" } }, no_rsync)
          local app = home .. "/apps/api/"
          ok(
            res[1] and not read(app .. ".env.local") and read(app .. ".env.production") == "y",
            "o .env.* desmarcado não vai; o outro vai",
            vim.inspect(res)
          )
        end)
      end)
    end
  end

  section("Envio por tar: a rede cai no meio")
  H.caso("rede cai", function()
    H.fake_server(function(home)
      old_version(home)
      write(home .. "/rede-cai", "")
      write(home .. "/apps/.api.novo/lixo.js", "envio interrompido")
      local d = project()
      local res = upload(d, { "Continuar" }, nil, true)
      ok(
        res[1] == false
          and read(home .. "/apps/api/app.js") == "velho"
          and read(home .. "/apps/api/src/sumiu.js") == "velho",
        "a app antiga continua inteira no servidor",
        vim.inspect(res)
      )
      uv.fs_unlink(home .. "/rede-cai")
      res = upload(d, { "Continuar" }, nil, true)
      ok(
        res[1]
          and read(home .. "/apps/api/app.js") == "novo"
          and not read(home .. "/apps/api/lixo.js")
          and not uv.fs_stat(home .. "/apps/.api.novo"),
        "no envio seguinte a pasta temporária antiga é limpa",
        vim.inspect(res)
      )
      write(d.dir .. "/app.js", "terceiro")
      upload(d, { "Continuar" }, nil, true)
      ok(
        read(home .. "/apps/.api.antigo/app.js") == "velho" and read(home .. "/apps/api/app.js") == "terceiro",
        "a versão que funcionava fica guardada até um deploy dar certo"
      )
    end)
  end)
  H.caso("pasta × arquivo", function()
    H.fake_server(function(home)
      write(home .. "/apps/api/app.js/dado.txt", "dado")
      write(home .. "/apps/api/src/a b.js", "velho")
      local res = upload(project(), { "Continuar" }, nil, true)
      ok(
        res[1] == false
          and read(home .. "/apps/api/app.js/dado.txt") == "dado"
          and read(home .. "/apps/api/src/a b.js") == "velho",
        "pasta no servidor com nome de arquivo do projeto: para antes de mexer",
        vim.inspect(res)
      )
    end)
  end)
end

section("Deploy avisa dos .env.* que vão junto")
H.caso("env", function()
  local dir = tmp .. "/com-env"
  for _, f in ipairs({ ".env", ".env.example", ".env.production", "web/.env.local", "node_modules/x/.env.test" }) do
    write(dir .. "/" .. f, "A=1")
  end
  ok(
    vim.deep_equal(Publicar.env_files(dir), { ".env.production", "web/.env.local" }),
    "acha .env.production e .env.local, sem o .env (nunca vai) nem o exemplo",
    vim.inspect(Publicar.env_files(dir))
  )
end)
if unix then
  H.caso("pergunta no deploy", function()
    H.fake_server(function()
      local dir = tmp .. "/com-env2"
      write(dir .. "/.env.production", "A=1")
      write(dir .. "/Dockerfile", "FROM scratch")
      local d = { name = "loja", server = "vps", dir = dir, mode = "docker", port = 3000, bancos = {} }
      H.with_data({ servers = { { name = "vps", host = "1.2.3.4" } }, deploys = { d } }, function()
        local text
        local r = H.user({ ".env.production", "Continuar" }, function()
          H.with(require("custom.servidores.ssh"), {
            ensure_reachable = function(s, action)
              action(s)
            end,
          }, function()
            Publicar.deploy(d)
            wait(function()
              return vim.bo.filetype == "sh"
            end, 8000)
          end)
          text = table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n")
          pcall(vim.cmd, "close!")
        end)
        ok(
          r.said("podem ter senhas") and text:find("não vai: .env.production", 1, true),
          "avisa, pergunta e a prévia mostra o que não vai",
          r.all() .. text:sub(1, 400)
        )
        ok(
          text:find("curl -s -o /dev/null -m 3", 1, true)
            and text:find("rm -rf ~/apps/.loja.antigo", 1, true) > text:find("curl -s -o /dev/null -m 3", 1, true),
          "a cópia da versão anterior só sai depois de a app responder"
        )
      end)
    end)
  end)
end

section("Aplicar compara com o que já está no servidor")
do
  local st_full = { server = "vps", proxy = "caddy", email = "", postgres = true }
  local web = { name = "web", mode = "docker", port = 8080, publish = { mode = "privado" }, bancos = {} }
  local api_app = {
    name = "api",
    mode = "docker",
    port = 3000,
    bancos = { "postgres" },
    publish = { mode = "dominio", domain = "api.site.com" },
  }
  --- o que o servidor responderia depois de um Aplicar com esta stack
  local function snapshot(st, apps, running)
    local f = Stack.stack_files(st, apps)
    return f["compose.yaml"]
      .. "\n\n@@nvim-sites\n"
      .. (f["Caddyfile"] or "")
      .. "\n\n@@nvim-containers\n"
      .. (running and table.concat(running, "\n") .. "\ncontainers=ok\n" or "")
  end
  local function texts(items)
    return table.concat(
      vim.tbl_map(function(i)
        return (i.marcado and "+" or "-") .. i.texto
      end, items),
      " | "
    )
  end
  H.caso("leftovers", function()
    local snap = snapshot(st_full, { api_app, web }, { "api", "web", "postgres", "caddy" })
    -- segundo PC: só conhece a web
    local items, vols = Stack.leftovers(snap, { server = "vps", email = "" }, { web })
    ok(
      texts(items):find("+app api", 1, true)
        and texts(items):find("+banco Postgres", 1, true)
        and texts(items):find("+proxy caddy", 1, true)
        and texts(items):find("+site api.site.com", 1, true),
      "app, banco, proxy e site que este PC não conhece são listados, marcados para ficar",
      texts(items)
    )
    local st, extra = Stack.keep(items, vols, { server = "vps", email = "" })
    local f = Stack.stack_files(st, { web }, extra)
    ok(
      f["compose.yaml"]:find("build: ../apps/api", 1, true)
        and f["compose.yaml"]:find("\n  postgres:\n", 1, true)
        and f["compose.yaml"]:find("\n  pg:", 1, true)
        and f["Caddyfile"]:find("api.site.com {", 1, true),
      "o que fica entra no compose.yaml e no Caddyfile novos",
      f["compose.yaml"]
    )
    ok(#Stack.leftovers(snap, st_full, { api_app, web }) == 0, "mesma lista nos dois lados: nenhuma pergunta")
    local moved = vim.tbl_extend("force", api_app, { publish = { mode = "dominio", domain = "novo.site.com" } })
    ok(#Stack.leftovers(snap, st_full, { moved, web }) == 0, "trocar o domínio da própria app não vira pergunta")
    ok(
      #Stack.leftovers(snapshot(st_full, { api_app, web }, { "web", "postgres", "caddy" }), st_full, { web }, api_app)
        == 0,
      "app recém-desligada não volta na pergunta"
    )
    -- sem o banco marcado, mas com uma app que depende dele
    for _, i in ipairs(items) do
      i.marcado = i.service ~= nil
    end
    local st2
    H.user({}, function()
      st2 = Stack.keep(items, vols, { server = "vps", email = "" })
    end)
    ok(st2.postgres == true, "app mantida leva junto o banco de que depende")
  end)
  H.caso("desmarcado de propósito", function()
    local Comum = require("custom.servidores.publicar.dados_de_publicacao")
    local st = vim.deepcopy(st_full)
    Comum.stack_toggle(st, "postgres", false)
    local items = Stack.leftovers(snapshot(st_full, { web }, { "web", "postgres", "caddy" }), st, { web })
    ok(texts(items):find("^%-banco Postgres"), "banco desmarcado aqui já começa em SAI", texts(items))
  end)
  if unix then
    H.caso("apply_stack de ponta a ponta", function()
      H.fake_server(function(home)
        local f = Stack.stack_files(st_full, { api_app, web })
        write(home .. "/stack/compose.yaml", f["compose.yaml"])
        write(home .. "/stack/Caddyfile", f["Caddyfile"])
        write(home .. "/containers", "api\nweb\npostgres\ncaddy\n")
        H.with_data({
          servers = { { name = "vps", host = "1.2.3.4" } },
          stacks = { st_full },
          deploys = { vim.tbl_extend("force", web, { server = "vps" }) },
        }, function()
          local text = ""
          local r = H.user({ "Continuar" }, function()
            Stack.apply_stack({ name = "vps", host = "1.2.3.4" })
            wait(function()
              return vim.bo.filetype == "sh"
            end, 8000)
            text = table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n")
            pcall(vim.cmd, "close!")
          end)
          ok(
            (r.prompts[1] or ""):find("O que fica?", 1, true) and text:find("build: ../apps/api", 1, true),
            "app tirada só da lista: o Aplicar pergunta e ela continua no compose.yaml",
            vim.inspect(r.prompts)
          )
        end)
      end)
    end)
    H.caso("cópia do compose.yaml", function()
      H.fake_server(function(home)
        write(home .. "/stack/compose.yaml", "o que valia")
        local script = Stack.stack_script({ server = "vps", email = "" }, { web })
        vim.system({ "ssh", "x", "bash -s" }, { stdin = script }):wait(20000)
        local copies = vim.fn.glob(home .. "/stack/copias/*/compose.yaml", false, true)
        ok(#copies == 1 and read(copies[1]) == "o que valia", "guarda cópia do compose.yaml antes de trocar", #copies)
      end)
    end)
  end
  H.caso("proxy nenhum", function()
    H.with_data({
      servers = { { name = "vps", host = "1.2.3.4" } },
      stacks = { st_full },
      deploys = { vim.tbl_extend("force", api_app, { server = "vps" }) },
    }, function(Dd)
      local r = H.user({ "Proxy/HTTPS", "Nenhum", "Não" }, function()
        Stack.stack_menu({ name = "vps", host = "1.2.3.4" })
      end)
      ok(
        (r.prompts[3] or ""):find("api.site.com", 1, true) and Dd.load().stacks[1].proxy == "caddy",
        "proxy “Nenhum”: diz quais sites saem do ar e só troca com Sim",
        vim.inspect(r.prompts)
      )
    end)
  end)
  H.caso("banco de app antiga", function()
    H.with_data({
      stacks = { st_full },
      deploys = { { name = "velha", server = "vps", mode = "docker", port = 3000 } },
    }, function()
      local r = H.user({ "Postgres" }, function()
        Stack.bancos_menu({ name = "vps" })
      end)
      ok(r.said("velha usa(m)"), "desmarcar banco avisa também pelas apps antigas (sem lista de bancos)", r.all())
    end)
  end)
end

section("Assistente: porta e nome que já têm dono")
H.caso("porta repetida", function()
  local dir = tmp .. "/node2"
  write(dir .. "/package.json", "{}")
  local first =
    { name = "api", server = "vps", dir = "/x", mode = "docker", port = 3000, publish = { mode = "privado" } }
  H.with_data({ servers = { { name = "vps", host = "1.2.3.4" } }, deploys = { first } }, function(Dd)
    local vps = { name = "vps", host = "1.2.3.4" }
    local r = H.user({ "Container", "3000", "Continuar", "Privado", "3000", "3005", "Não" }, function()
      Publicar._new_deploy_rest(dir, "node", 3000, "loja", vps)
    end)
    local by = {}
    for _, d in ipairs(Dd.load().deploys) do
      by[d.name] = d.port
    end
    ok(
      by.loja == 3005 and by.api == 3000 and r.said("já é de api"),
      "porta de outra app: avisa e pede outra, sem mexer na que está no ar",
      vim.inspect(by) .. r.all()
    )
    r = H.user({ "Container", "3000", "Continuar", "IP:porta", "8081", "Não" }, function()
      Publicar._new_deploy_rest(dir, "node", 3000, "site", vps)
    end)
    ok(r.left == 0 and #Dd.load().deploys == 3, "por IP:porta a porta interna pode repetir", vim.inspect(r.prompts))
    r = H.user({ "Mudar forma", "Privado", "Não" }, function()
      Publicar.deploy_menu(vim.deepcopy(first))
    end)
    ok(not r.said("já é de"), "a própria app não conta ao republicar", r.all())
  end)
end)
H.caso("nome reservado", function()
  for _, n in ipairs({ "redis", "caddy", "postgres", "cloudflared", "certbot" }) do
    if Publicar.check_new_name(n) then
      ok(false, "nome reservado aceito: " .. n)
    end
  end
  local _, why = Publicar.check_new_name("redis")
  ok(
    why and why:find("redis-app", 1, true) and Publicar.check_new_name("redis-app"),
    "recusa nome de serviço e sugere outro",
    why
  )
  local dir = tmp .. "/redis"
  write(dir .. "/index.html", "oi")
  local old =
    { name = "redis", server = "vps", dir = dir, mode = "docker", port = 8080, publish = { mode = "privado" } }
  H.with_data({ servers = { { name = "vps", host = "1.2.3.4" } }, deploys = { old } }, function(Dd)
    H.user({ "Só remover", "Sim" }, function()
      Publicar.remove(old)
    end)
    ok(#Dd.load().deploys == 0, "app antiga com nome reservado ainda pode ser removida")
  end)
end)

---------------------------------------------------------------
-- Preparar servidor: os scripts rodam aqui, com /etc trocado por uma pasta
---------------------------------------------------------------
if unix then
  section("Preparar servidor: não perde chave nem configuração")
  --- roda `script` com /etc e /run numa pasta temporária e programas de mentira
  local function sandbox(etc, script, extra)
    local bin = H.fake_bin(vim.tbl_extend("force", {
      sudo = 'exec env "$@"',
      sshd = ([[case "$1" in
-T) echo "port 2222" ;;
-t) if [ -e '%s/recusa' ] && grep -rqs --include='*.conf' --include=sshd_config 'PasswordAuthentication no' '%s/ssh'; then echo 'linha ruim' >&2; exit 1; fi ;;
esac]]):format(etc, etc),
      systemctl = 'echo "$*" >> \'' .. etc .. "/systemctl.log'",
      install = 'for a; do d="$a"; done; mkdir -p "$d"',
      docker = 'case "$1" in ps) cat "' .. etc .. '/rodando" 2>/dev/null ;; esac; exit 0',
      ["fail2ban-client"] = "exit 0",
      ["apt-get"] = "exit 0",
      curl = "exit 0", -- nunca baixa o instalador do Docker de verdade
      chown = "exit 0",
      visudo = "exit 0",
      useradd = "exit 0",
      usermod = "exit 0",
      getent = ('[ "$1" = passwd ] && echo "neo:x:1000:1000::%s/casa-neo:/bin/bash"; exit 0'):format(etc),
    }, extra or {}))
    script = script:gsub("/etc/", etc .. "/"):gsub("/run/sshd", etc .. "/run-sshd")
    local res = vim
      .system({ "bash", "-c", script }, {
        text = true,
        env = { PATH = bin .. ":" .. vim.env.PATH, HOME = etc .. "/casa-atual" },
      })
      :wait(20000)
    return res.code, (res.stdout or "") .. (res.stderr or "")
  end
  local function new_etc()
    local etc = tmp .. "/etc-" .. uv.hrtime()
    for _, d in ipairs({ "ssh/sshd_config.d", "sudoers.d", "docker", "fail2ban", "casa-atual" }) do
      vim.fn.mkdir(etc .. "/" .. d, "p")
    end
    return etc
  end

  H.caso("chaves", function()
    local etc = new_etc()
    write(etc .. "/casa-atual/.ssh/authorized_keys", "ssh-ed25519 AAAA eu\nssh-ed25519 BBBB nova")
    write(etc .. "/casa-neo/.ssh/authorized_keys", "ssh-ed25519 CCCC colega\nssh-ed25519 AAAA eu")
    local script = Preparar.user_script({ root = true }, "neo")
    local code, out = sandbox(etc, script)
    sandbox(etc, script)
    ok(
      code == 0
        and read(etc .. "/casa-neo/.ssh/authorized_keys")
          == "ssh-ed25519 CCCC colega\nssh-ed25519 AAAA eu\nssh-ed25519 BBBB nova\n",
      "passo 1: soma as chaves (sem repetir nem grudar), mesmo rodando duas vezes",
      out .. "\n" .. tostring(read(etc .. "/casa-neo/.ssh/authorized_keys"))
    )
  end)

  H.caso("ssh na 443", function()
    local etc = new_etc()
    write(etc .. "/ssh/sshd_config", "Include /etc/ssh/sshd_config.d/*.conf\n")
    local D = etc .. "/ssh/sshd_config.d/01-porta-443.conf"
    -- sshd que recusa a porta 443, como faria com um erro de verdade no arquivo
    local extra = {
      sshd = ('[ "$1" = -t ] && grep -qs 443 "%s" && { echo ruim >&2; exit 1; }; exit 0'):format(D),
      ss = "echo 'LISTEN 0 128 *:443 *:*'",
    }
    local script = Preparar.ssh443_script({ firewall = "ufw" })
    local code, out = sandbox(etc, script, extra)
    ok(code ~= 0 and not read(D), "passo 6: o sshd recusou a 443, o arquivo ruim não fica gravado", out)
    ok(not (read(etc .. "/systemctl.log") or ""):find("reload"), "passo 6: e nada é recarregado")
    write(D, "Port 2200\n")
    code = sandbox(etc, script, extra)
    ok(code ~= 0 and read(D) == "Port 2200\n", "passo 6: volta o arquivo que já existia", read(D))
    extra.sshd = "exit 0"
    code, out = sandbox(etc, script, extra)
    ok(code == 0 and (read(D) or ""):find("Port 443"), "passo 6: aceito, a porta fica gravada", out)
  end)

  H.caso("endurecer", function()
    local with_include = "Include /etc/ssh/sshd_config.d/*.conf\nPort 2222\n"
    local etc = new_etc()
    write(etc .. "/ssh/sshd_config", (with_include:gsub("/etc/", etc .. "/")))
    write(etc .. "/recusa", "")
    local code = sandbox(etc, Preparar.harden_script)
    ok(
      code ~= 0
        and not read(etc .. "/ssh/sshd_config.d/00-endurecer.conf")
        and not (read(etc .. "/systemctl.log") or ""):find("reload"),
      "passo 2: sshd -t recusou → o arquivo ruim não fica e o SSH não recarrega",
      code
    )
    uv.fs_unlink(etc .. "/recusa")
    code = sandbox(etc, Preparar.harden_script)
    ok(
      code == 0 and (read(etc .. "/ssh/sshd_config.d/00-endurecer.conf") or ""):find("PermitRootLogin no"),
      "passo 2: aprovado → grava e recarrega",
      code
    )

    -- sem a linha Include: mexe no próprio sshd_config
    etc = new_etc()
    write(etc .. "/ssh/sshd_config", "Port 2222\n")
    write(etc .. "/recusa", "")
    code = sandbox(etc, Preparar.harden_script)
    ok(code ~= 0 and read(etc .. "/ssh/sshd_config") == "Port 2222\n", "sem Include, recusado: volta o original", code)
    uv.fs_unlink(etc .. "/recusa")
    uv.fs_unlink(etc .. "/ssh/sshd_config.bak-neovim")
    sandbox(etc, Preparar.harden_script)
    sandbox(etc, Preparar.harden_script)
    ok(
      read(etc .. "/ssh/sshd_config.bak-neovim") == "Port 2222\n"
        and select(2, read(etc .. "/ssh/sshd_config"):gsub("PermitRootLogin no", "")) == 1,
      "sem Include, duas vezes: a cópia boa continua sendo a do original",
      read(etc .. "/ssh/sshd_config.bak-neovim")
    )
  end)

  H.caso("daemon.json e jail.local", function()
    local etc = new_etc()
    write(etc .. "/docker/daemon.json", '{"data-root":"/dados"}')
    write(etc .. "/fail2ban/jail.local", "[sshd]\nenabled = true\nmaxretry = 3\n")
    local code, out = sandbox(etc, Preparar.docker_script({ pm = "apt" }))
    ok(
      code == 0
        and read(etc .. "/docker/daemon.json") == '{"data-root":"/dados"}'
        and not (read(etc .. "/systemctl.log") or ""):find("restart docker"),
      "daemon.json que já existe não muda, e o Docker não reinicia",
      out
    )
    code, out = sandbox(etc, Preparar.fail2ban_script({ pm = "apt" }, 22))
    ok(
      code == 0 and read(etc .. "/fail2ban/jail.local") == "[sshd]\nenabled = true\nmaxretry = 3\n",
      "jail.local que já existe não muda",
      out
    )
    etc = new_etc()
    write(etc .. "/rodando", "abc\n")
    sandbox(etc, Preparar.docker_script({ pm = "apt" }))
    local log = read(etc .. "/systemctl.log") or ""
    ok(
      (read(etc .. "/docker/daemon.json") or ""):find("max%-size") and not log:find("restart docker"),
      "com containers rodando e sem o seu sim, grava o limite mas não reinicia o Docker",
      log
    )
    sandbox(etc, Preparar.fail2ban_script({ pm = "apt" }, 22))
    ok((read(etc .. "/fail2ban/jail.local") or ""):find("port = 2222"), "sem jail.local, cria com a porta real do SSH")
    write(etc .. "/fail2ban/jail.local", (read(etc .. "/fail2ban/jail.local"):gsub("port = 2222", "port = 22")))
    sandbox(etc, Preparar.fail2ban_script({ pm = "apt" }, 22))
    ok(
      read(etc .. "/fail2ban/jail.local"):find("port = 2222"),
      "o jail.local criado por aqui continua sendo atualizado"
    )
  end)

  H.caso("firewall lista o que fecha", function()
    local listening = O.parse_ss(table.concat({
      'tcp LISTEN 0 128 0.0.0.0:2222 0.0.0.0:* users:(("sshd",pid=1,fd=3))',
      'tcp LISTEN 0 128 0.0.0.0:8080 0.0.0.0:* users:(("java",pid=2,fd=3))',
      'tcp LISTEN 0 128 127.0.0.1:5432 0.0.0.0:* users:(("postgres",pid=3,fd=3))',
      "udp UNCONN 0 0 0.0.0.0:51820 0.0.0.0:*",
      'tcp LISTEN 0 128 0.0.0.0:9000 0.0.0.0:* users:(("docker-proxy",pid=4,fd=3))',
      'tcp LISTEN 0 128 0.0.0.0:80 0.0.0.0:* users:(("nginx",pid=5,fd=3))',
    }, "\n"))
    local closing = Preparar.closing_ports(listening, { 22, 80, 443 })
    ok(
      #closing == 2 and closing[1].port == 8080 and closing[2].port == 51820 and closing[2].proto == "udp",
      "acha o que fecharia: nem SSH, nem local, nem Docker, nem as liberadas",
      vim.inspect(closing)
    )
    local text = ""
    local r = H.user({ "3. Firewall", "Só SSH", "51820/udp", "Continuar" }, function()
      H.with(Preparar, {
        facts = function(_, cb)
          cb({ firewall = "ufw", listening = listening, containers = 0 })
        end,
      }, function()
        Preparar.prepare({ name = "vps", host = "1.2.3.4" })
      end)
      text = table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n")
      pcall(vim.cmd, "close!")
    end)
    ok(
      text:find("FECHAM para fora: 80/tcp · nginx, 8080/tcp · java", 1, true)
        and text:find("ufw allow 51820/udp", 1, true)
        and not text:find("ufw allow 8080", 1, true),
      "a prévia diz o que fecha; a porta marcada é liberada",
      vim.inspect(r.prompts) .. text:sub(1, 500)
    )
  end)
end

section("Modo systemd: compila neste PC e envia só o que o servidor usa")
if unix then
  H.caso("java", function()
    H.fake_server(function(home)
      local dir = tmp .. "/java-" .. uv.hrtime()
      write(dir .. "/pom.xml", "<project/>")
      write(dir .. "/src/A.java", "class A{}")
      write(
        dir .. "/mvnw",
        "#!/bin/sh\nmkdir -p target/classes; echo novo > target/app-2.jar; echo x > target/classes/A.class; echo f > target/app-2-sources.jar\n"
      )
      vim.fn.setfperm(dir .. "/mvnw", "rwxr-xr-x")
      write(home .. "/apps/loja/target/app-1.jar", "velho")
      local d =
        { name = "loja", server = "vps", dir = dir, mode = "systemd", port = 8080, exec = "java -jar target/*.jar" }
      local built, res
      H.user({}, function()
        Publicar.build_here(d, function(x)
          built = x
        end)
        wait(function()
          return built ~= nil
        end, 8000)
      end)
      ok(vim.deep_equal(built, { "target/app-2.jar" }), "Maven: compila aqui e acha o .jar", vim.inspect(built))
      for _, no_rsync in ipairs({ false, true }) do
        res = nil
        H.user({ "Continuar" }, function()
          H.with(O, {
            has = function(b)
              return not (no_rsync and b == "rsync") and vim.fn.executable(b) == 1
            end,
          }, function()
            Publicar.upload(d, { name = "vps", host = "1.2.3.4" }, function(...)
              res = { ... }
            end, { compilado = built })
            wait(function()
              return res ~= nil
            end, 15000)
          end)
        end)
        local app = home .. "/apps/loja/"
        ok(
          res[1]
            and read(app .. "target/app-2.jar")
            and not uv.fs_stat(app .. "target/classes")
            and not read(app .. "target/app-2-sources.jar"),
          "vai o .jar, e o resto do target/ não " .. (no_rsync and "(tar)" or "(rsync)"),
          vim.inspect(res) .. table.concat(vim.fn.glob(app .. "**", true, true), " ")
        )
        vim.fn.delete(app .. "target/app-2.jar")
      end
      local s = Publicar.systemd_script(d, built)
      ok(
        s:find("java -jar target/app-2.jar", 1, true),
        "o serviço usa o .jar novo, não o que sobrou da versão anterior",
        s
      )
    end)
  end)
  H.caso("node", function()
    local dir = tmp .. "/node-" .. uv.hrtime()
    write(dir .. "/package.json", '{"scripts":{"build":"x","start":"node dist/a.js"}}')
    write(dir .. "/dist/a.js", "1")
    local bin = H.fake_bin({ npm = "exit 0" })
    local path = vim.env.PATH
    vim.env.PATH = bin .. ":" .. path
    local d, built = { name = "web", server = "vps", dir = dir, mode = "systemd", port = 3000, exec = "npm start" }, nil
    H.user({}, function()
      Publicar.build_here(d, function(x)
        built = x
      end)
      wait(function()
        return built ~= nil
      end, 5000)
    end)
    vim.env.PATH = path
    ok(vim.deep_equal(built, { "dist" }), "Node: compila aqui e envia o dist/", vim.inspect(built))
    local s = Publicar.systemd_script(d, built)
    ok(
      s:find("npm ci", 1, true) and s:find("npm ci", 1, true) < s:find("systemctl restart", 1, true),
      "Node: instala as dependências no servidor antes de reiniciar",
      s
    )
    ok(vim.system({ "bash", "-n" }, { stdin = s }):wait().code == 0, "script sem erro de sintaxe")
  end)
  H.caso("rsync só neste PC", function()
    if vim.fn.executable("rsync") == 0 then
      return
    end
    H.fake_server(function(home)
      write(home .. "/sem-rsync", "")
      write(home .. "/apps/api/app.js", "velho")
      local dir, res = tmp .. "/sem-rsync-" .. uv.hrtime(), nil
      write(dir .. "/app.js", "novo")
      H.user({ "Continuar" }, function()
        Publicar.upload(
          { name = "api", server = "vps", dir = dir, mode = "docker", port = 3000 },
          { name = "vps", host = "1.2.3.4" },
          function(...)
            res = { ... }
          end
        )
        wait(function()
          return res ~= nil
        end, 15000)
      end)
      ok(res[1] and read(home .. "/apps/api/app.js") == "novo", "servidor sem rsync: envia por tar", vim.inspect(res))
    end)
  end)
  H.caso("build no git", function()
    local dir = tmp .. "/git-build"
    write(dir .. "/build/regras.js", "código")
    write(dir .. "/build/gerado.bin", "gigabytes")
    write(dir .. "/dist/x.js", "gerado")
    vim.system({ "sh", "-c", "git init -q && git add build/regras.js" }, { cwd = dir }):wait()
    ok(
      vim.deep_equal(Publicar.project_files(dir), { "build/regras.js" }),
      "pasta build/: vai o que está no git, o compilado não",
      vim.inspect(Publicar.project_files(dir))
    )
  end)
end

section("Assistente: bancos do compose e Go com cmd/")
H.caso("adivinha", function()
  local dir = tmp .. "/adivinha2"
  write(
    dir .. "/compose.yaml",
    'services:\n  db:\n    image: "postgres:17-alpine"\n  m:\n    image: mariadb:11\n  tela:\n    image: mongo-express\n'
  )
  ok(
    vim.deep_equal(Publicar.guess_dbs(dir), { "postgres", "mysql" }),
    "imagem entre aspas e mariadb",
    vim.inspect(Publicar.guess_dbs(dir))
  )
  local go = tmp .. "/go-cmd"
  write(go .. "/go.mod", "module x")
  write(go .. "/cmd/worker/main.go", "package main")
  write(go .. "/cmd/api/main.go", "// comentário\npackage main\n")
  local pkg = Publicar.go_package and Publicar.go_package(go, "api")
  ok(pkg == "./cmd/api", "Go: compila cmd/<nome da app>", pkg)
  write(go .. "/main.go", "package main")
  ok(Publicar.go_package and Publicar.go_package(go, "api") == ".", "Go com main.go na raiz: como antes")
end)

section("“No ar” desconfia da página de bloqueio da rede")
H.caso("mesma resposta", function()
  local S = Publicar.same_answer or function() end
  ok(S(200, "<title>Bloqueado</title>", 200, "<title>Loja</title>") == false, "outro título: avisa")
  ok(S(200, "bloqueado", 404, "") == false, "outro código HTTP: avisa")
  ok(S(404, "nada", 404, "nada mesmo") == true, "API sem página em / (404 dos dois lados): certa")
  ok(S(200, "x", 301, "") == nil and S(200, "x", nil, nil) == nil, "não dá para comparar: não avisa")
end)

section("Stack: só systemd, porta antiga, token e nomes do SQL")
if unix then
  local function run(script, bin, home)
    vim.fn.mkdir(home, "p")
    local res = vim
      .system({ "bash", "-c", script }, {
        text = true,
        env = { HOME = home, PATH = bin .. ":" .. vim.env.PATH, SSH_CONNECTION = "1.1.1.1 5 2.2.2.2 2222" },
      })
      :wait(20000)
    return res.code, (res.stdout or "") .. (res.stderr or "")
  end
  H.caso("só systemd", function()
    -- docker compose de verdade recusa "up" com a lista vazia
    local bin = H.fake_bin({
      docker = 'case "$*" in *" up "*|*config*) echo "no service selected" >&2; exit 1 ;; esac; exit 0',
      curl = "exit 0",
      sudo = 'exec env "$@"',
    })
    local app = { name = "bot", mode = "systemd", port = 4000, publish = { mode = "privado" } }
    local code, out = run(Stack.stack_script({ server = "vps" }, { app }, { check = app }), bin, tmp .. "/so-systemd")
    ok(code == 0 and out:find("OK: bot respondeu"), "app só em systemd: o deploy termina bem", out)
  end)
  H.caso("fecha a porta antiga", function()
    local log = tmp .. "/firewall.log"
    local bin = H.fake_bin({
      docker = 'case "$*" in *config*) echo web ;; esac; exit 0',
      curl = "exit 0",
      sudo = 'exec env "$@"',
    })
    local function calls(apps)
      local s = Stack.stack_script({ server = "vps", proxy = "caddy" }, apps, {})
      s = s:gsub("command %-v ufw >/dev/null && grep %-qs '%^ENABLED=yes' /etc/ufw/ufw.conf", "true")
        :gsub("sudo ufw", "echo ufw")
        :gsub("set %-e", "set -e; exec >>'" .. log .. "' 2>&1", 1)
      uv.fs_unlink(log)
      run(s, bin, tmp .. "/porta-antiga")
      return read(log) or ""
    end
    local web = {
      name = "web",
      mode = "docker",
      port = 8080,
      bancos = {},
      fechar = 18081,
      publish = { mode = "sslip", domain = "a.b.c" },
    }
    ok(
      calls({ web }):find("ufw delete allow 18081/tcp", 1, true),
      "de IP:porta para domínio: fecha a porta antiga",
      calls({ web })
    )
    local other = { name = "x", mode = "docker", port = 9, bancos = {}, publish = { mode = "ip", public_port = 18081 } }
    ok(not calls({ web, other }):find("delete allow", 1, true), "outra app usa a porta: fica aberta")
    web.fechar = 2222
    ok(not calls({ web }):find("delete allow", 1, true), "a porta do SSH nunca fecha")
    web.fechar = 443
    ok(not calls({ web }):find("delete allow", 1, true), "80 e 443 nunca fecham")
  end)
  H.caso("nomes do SQL", function()
    local Bancos = require("custom.servidores.publicar.bancos_do_servidor")
    -- como roda lá: sh -c '<criar>' com um mysql/cqlsh que só mostra o que recebeu
    local bin = H.fake_bin({
      mysql = 'for a; do s="$a"; done; echo "$s"',
      cqlsh = 'for a; do s="$a"; done; echo "$s"',
      order = "echo EXECUTOU",
    })
    local function got(id)
      return select(
        2,
        run("sh -c " .. "'" .. Bancos.por_id[id].criar("order"):gsub("'", [['\'']]) .. "'", bin, tmp .. "/sql")
      )
    end
    ok(
      got("mysql"):find("CREATE DATABASE IF NOT EXISTS `order`; GRANT ALL PRIVILEGES ON `order`.*", 1, true),
      "MySQL: nome entre crases, sem o shell executar",
      got("mysql")
    )
    ok(
      got("cassandra"):find('KEYSPACE IF NOT EXISTS "order" WITH', 1, true),
      "Cassandra: nome entre aspas",
      got("cassandra")
    )
  end)
end
H.caso("token do túnel", function()
  H.with_data({ servers = { { name = "vps", host = "1.2.3.4" } } }, function(Dd)
    local Comum = require("custom.servidores.publicar.dados_de_publicacao")
    local scripts = {}
    local function apply(answers)
      return H.user(answers, function()
        H.with(require("custom.servidores.executar_com_previa"), {
          explain = function() end,
          confirm_run = function(_, _, s)
            scripts[#scripts + 1] = s -- a pessoa fechou a prévia com q
          end,
        }, function()
          H.with(Stack, {
            compare = function(_, st, _, _, cb)
              cb(st, {})
            end,
          }, function()
            Stack.stack_menu(Dd.load().servers[1])
          end)
        end)
      end)
    end
    apply({ "Cloudflare", "TOKEN-1" })
    ok(scripts[1] and scripts[1]:find("CF_TUNNEL_TOKEN=TOKEN-1", 1, true), "o token vai no script")
    apply({ "▶ Aplicar" })
    ok(scripts[2] and scripts[2]:find("CF_TUNNEL_TOKEN=TOKEN-1", 1, true), "cancelou a prévia: o token não se perde")
    if Stack.cf_token then
      Stack.cf_token = {} -- outro Neovim, ou este reaberto
    end
    apply({ "▶ Aplicar", "TOKEN-2" })
    ok(
      scripts[3] and scripts[3]:find("CF_TUNNEL_TOKEN=TOKEN-2", 1, true),
      "reabriu o Neovim sem ter aplicado: pede o token de novo"
    )
    if Stack.applied then
      Stack.applied("vps", true)
    end
    ok(not Comum.stack_of("vps").cf_pendente, "aplicado: não pede mais")
    if Stack.cf_token then
      Stack.cf_token = {}
    end
  end)
end)

section("Preparar: root sem sudo, Fedora e Amazon Linux, SSH na 443 com proxy")
H.caso("sistemas", function()
  local function firewall_of(id, like)
    local f
    H.with(require("custom.servidores.ssh"), {
      run = function(_, _, cb)
        cb(true, ("id=%s\nlike=%s\nhas_dnf=1\nuid=0\n"):format(id, like), "")
      end,
    }, function()
      Preparar.facts({}, function(x)
        f = x
      end)
    end)
    return f
  end
  local fed, amz = firewall_of("fedora", ""), firewall_of("amzn", "fedora")
  ok(not Preparar.fail2ban_script(fed, 22):find("epel", 1, true), "Fedora: sem EPEL")
  ok(
    Preparar.docker_script(fed):find("linux/fedora/docker-ce.repo", 1, true),
    "Fedora: repositório do Docker para Fedora"
  )
  ok(
    amz.firewall == "firewalld" and not Preparar.firewall_script(amz, { 22 }):find("apt%-get"),
    "Amazon Linux: firewalld, sem apt-get"
  )
  ok(
    not Preparar.docker_script(amz):find("linux/centos", 1, true)
      and Preparar.docker_script(amz):find("docker-compose-linux", 1, true),
    "Amazon Linux: Docker do repositório dela + Compose"
  )
  if unix then
    -- PATH sem sudo: os scripts têm de rodar como root mesmo assim
    local bin = H.fake_bin({
      dnf = 'echo "dnf $*"',
      ["firewall-cmd"] = "exit 0",
      systemctl = "exit 0",
      sshd = "exit 0",
      ["apt-get"] = 'echo "apt $DEBIAN_FRONTEND"',
      ["fail2ban-client"] = "exit 0",
      install = "exit 0",
      tee = "cat >/dev/null",
    })
    for _, tool in ipairs({
      "bash",
      "sh",
      "env",
      "awk",
      "sort",
      "grep",
      "seq",
      "tr",
      "cat",
      "sleep",
      "mkdir",
      "echo",
      "printf",
    }) do
      local real = vim.fn.exepath(tool)
      if real ~= "" and not uv.fs_stat(bin .. "/" .. tool) then
        uv.fs_symlink(real, bin .. "/" .. tool)
      end
    end
    for name, s in pairs({
      firewall = Preparar.firewall_script(fed, { 22 }),
      fail2ban = Preparar.fail2ban_script({ pm = "apt" }, 22),
    }) do
      local res = vim
        .system(
          { bin .. "/bash", "-c", (s:gsub("/etc/", tmp .. "/etc-sem-sudo/")) },
          { text = true, clear_env = true, env = { PATH = bin } }
        )
        :wait(20000)
      ok(
        res.code == 0 and not (res.stderr or ""):find("sudo", 1, true),
        "root sem sudo instalado: " .. name,
        (res.stdout or "") .. (res.stderr or "")
      )
    end
    ok(vim.system({ "bash", "-n" }, { stdin = Preparar.harden_script }):wait().code == 0, "endurecer: sintaxe")
  end
  H.with_data({
    servers = {},
    stacks = { { server = "vps", proxy = "caddy" } },
    deploys = { { name = "a", server = "vps", port = 1, publish = { mode = "dominio", domain = "a.b" } } },
  }, function()
    ok(
      Preparar.proxy_wants_443 and Preparar.proxy_wants_443("vps") and not Preparar.proxy_wants_443("outro"),
      "SSH na 443: recusa se o proxy deste servidor usa HTTPS"
    )
  end)
end)
