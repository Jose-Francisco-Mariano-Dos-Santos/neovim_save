-- Bancos da stack de ponta a ponta, contra o servidor de mentira (container
-- com sshd e Docker): publica o template python-api de cada banco pelo mesmo
-- caminho do <leader>kw e confere que a app gravou no banco PRÓPRIO dela.
-- Só roda com: bash tests/vps.sh bancos [banco]   (fora disso é pulado)
local H = ...
local ok, section, wait = H.ok, H.section, H.wait
local env = vim.env.NVIM_TESTE_BANCOS
section("Bancos da stack (servidor de teste)")
if not env then
  io.stdout:write("  (pulado: rode bash tests/vps.sh bancos)\n")
  return
end
local host, port, key, known = env:match("^([^:]+):(%d+):([^:]+):(.+)$")
local Dados = require("custom.servidores.dados_salvos")
local Ssh = require("custom.servidores.ssh")
local Publicar = require("custom.servidores.publicar")
local Stack = require("custom.servidores.publicar.containers_do_servidor")
local Bancos = require("custom.servidores.publicar.bancos_do_servidor")
local T = require("custom.projetos.templates")
local uteis = require("custom.projetos.executar_e_compactar")
Dados.config.ssh_options = { "-o", "UserKnownHostsFile=" .. known }
local srv = { name = "teste", host = host, port = tonumber(port), user = "deploy", key = key }

local function run(sh, ms)
  local res
  Ssh.run(srv, sh, function(...)
    res = { ... }
  end)
  wait(function()
    return res ~= nil
  end, ms or 60000)
  return unpack(res or { false, "", "sem resposta (tempo esgotado)" })
end

local function tail(s, n)
  local ls = vim.split(vim.trim(s), "\n")
  return table.concat(vim.list_slice(ls, math.max(1, #ls - (n or 25))), "\n      ")
end

-- ordem do "# @escolha banco" do python-api · consulta que conta as notas no banco da app
local DC = "cd ~/stack && docker compose exec -T "
local CASOS = {
  { "postgres", 1, DC .. [[postgres psql -U app -d %s -tAc 'SELECT count(*) FROM notas']] },
  { "mysql", 2, DC .. [[mysql sh -c 'mysql -N -uapp -p"$MYSQL_PASSWORD" %s -e "SELECT count(*) FROM notas"']] },
  {
    "mongodb",
    3,
    DC
      .. [[mongodb sh -c 'mongosh --quiet -u app -p "$MONGO_INITDB_ROOT_PASSWORD" --authenticationDatabase admin %s --eval "db.notas.countDocuments()"']],
  },
  { "cassandra", 4, DC .. [[cassandra sh -c 'cqlsh -u app -p "$APP_PASSWORD" -e "SELECT count(*) FROM %s.notas"']] },
  {
    "oracle",
    5,
    DC
      .. [[oracle sh -c 'echo "select count(*) from notas;" | sqlplus -s -L %s/"$APP_USER_PASSWORD"@//localhost:1521/FREEPDB1']],
  },
  {
    "sqlserver",
    6,
    DC
      .. [[sqlserver sh -c '/opt/mssql-tools18/bin/sqlcmd -S localhost -U app -P "$MSSQL_SA_PASSWORD" -C -d %s -h -1 -Q "SET NOCOUNT ON; SELECT count(*) FROM notas"']],
  },
}
local tem_avx = (io.open("/proc/cpuinfo"):read("*a")):find("%f[%w]avx%f[%W]") ~= nil

for _, caso in ipairs(CASOS) do
  local id, n, conta = caso[1], caso[2], caso[3]
  if (vim.env.SO_BANCO or "") == "" or vim.env.SO_BANCO == id then
    section("Stack + python-api · " .. Bancos.por_id[id].nome)
    local base = H.tmp .. "/stack-" .. id
    uteis.run_async = function() end
    vim.fn.input = function()
      return "notas"
    end
    vim.fn.confirm = function()
      return n
    end
    T.process_structure(io.open(H.root .. "/templates/servidor/python-api.tree"):read("*a"), base)
    local d =
      { name = "notas-" .. id, server = "teste", dir = base .. "/notas", mode = "docker", port = 8000, bancos = { id } }
    local banco = Bancos.nome_do_banco(d)
    local st = { server = "teste", [id] = true }
    H.with_data({ servers = { srv }, stacks = { st }, deploys = { d } }, function()
      local sent, send_err
      Publicar.upload(d, srv, function(okk, e)
        sent, send_err = okk, e
      end)
      wait(function()
        return sent ~= nil
      end, 60000)
      ok(sent == true, "código enviado para ~/apps/" .. d.name, tostring(send_err))
      local script = Stack.stack_script(st, { d }, { build = d.name, check = d })
      local good, out, err = run(script, 1800000)
      if id == "mongodb" and not tem_avx then
        ok(
          not good and (out .. err):find("precisa de CPU com AVX", 1, true),
          "servidor sem AVX: o Aplicar para e explica (o MongoDB 8 não roda nesta máquina)",
          tail(out .. err)
        )
        return
      end
      ok(
        good and out:find("OK: " .. d.name .. " respondeu", 1, true),
        "deploy: banco no ar, banco da app criado e app respondendo",
        tail(out .. "\n" .. err, 40)
      )
      if not good then
        return
      end
      local _, health = run("curl -s -m 10 -o /dev/null -w '%{http_code}' http://127.0.0.1:8000/health")
      ok(health == "200", "/health da app responde 200 (o banco conecta com as variáveis da stack)", health)
      local _, criada = run(
        [[curl -s -m 10 -w ' %{http_code}' -X POST -H 'Content-Type: application/json' -d '{"texto":"oi da stack"}' http://127.0.0.1:8000/api/notas]]
      )
      ok(criada:find("201$") and criada:find("oi da stack"), "POST grava (201)", criada)
      local c_ok, total, c_err = run(conta:format(banco))
      ok(
        c_ok and total:find("%f[%d]1%f[%D]"),
        ("a nota está no banco próprio da app (%s), lida de dentro do %s"):format(banco, Bancos.por_id[id].nome),
        tail(total .. c_err, 10)
      )
      local again, out2, err2 = run(Stack.stack_script(st, { d }, { check = d }), 900000)
      ok(
        again and out2:find("banco " .. banco .. " pronto", 1, true),
        "aplicar de novo não quebra (criar o banco pode repetir)",
        tail(out2 .. err2)
      )
      local _, portas = run("cd ~/stack && docker compose ps --format '{{.Ports}}'")
      ok(
        not portas:find("0.0.0.0:", 1, true) and not portas:find(":::", 1, true),
        "nenhuma porta exposta fora do servidor",
        portas
      )
    end)
    run("cd ~/stack && docker compose down -v --rmi local >/dev/null 2>&1; rm -rf ~/stack ~/apps", 300000)
  end
end
