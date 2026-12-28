-- Servidores prontos (templates/servidor/): cria cada um pelo motor de
-- templates, sobe com docker compose (--wait: espera o healthcheck), testa
-- /health e uma gravação no banco, e apaga tudo (down -v).
--   bash tests/servidores-prontos.sh [nome]
local H = dofile(vim.env.CFG .. "/tests/helpers.lua")
local ok, section = H.ok, H.section
local T = require("custom.projetos.templates")
local uteis = require("custom.projetos.executar_e_compactar")

-- { template, porta, rota que grava, corpo JSON (nil = só GET), rota que lista (nil = a mesma),
--   bancos = opções do "# @escolha banco" do template, na ordem (nil = o template não pergunta) }
--   bash tests/servidores-prontos.sh python-api          todas as variantes
--   bash tests/servidores-prontos.sh python-api:mysql    só uma
local NOTA = '{"texto":"oi do teste"}'
local SEIS = { "postgres", "mysql", "mongodb", "cassandra", "oracle", "sqlserver" }
local SERVIDORES = {
  { "python-api", 8000, "/api/notas", NOTA, bancos = SEIS },
  -- sem Oracle: o go-ora (único driver Go sem cgo) não faz login no Oracle 26ai
  { "go-api", 8080, "/api/notas", NOTA, bancos = { "postgres", "mysql", "mongodb", "cassandra", "sqlserver" } },
  { "node-api-redis", 3000, "/api/notas", NOTA, bancos = SEIS },
  { "spring-api", 8080, "/api/notas", NOTA, bancos = SEIS },
  { "laravel", 8080, "/up", bancos = { "mysql", "postgres" } },
  { "site-estatico-caddy", 8080, "/" },
  { "next", 3000, "/api/notas", NOTA, bancos = { "postgres", "mysql", "mongodb" } },
  { "django", 8000, "/api/notas", NOTA, bancos = { "postgres", "mysql", "oracle" } },
  { "rust-api", 8080, "/api/notas", NOTA, bancos = { "postgres", "mysql", "mongodb" } },
  { "ia-api-modelo", 8000, "/api/prever", NOTA, "/api/previsoes" },
}

local function sh(cmd, cwd, ms)
  local r = vim.system({ "bash", "-c", cmd }, { text = true, cwd = cwd }):wait(ms or 1200000)
  return r.code, (r.stdout or "") .. (r.stderr or "")
end

local function tail(s, n)
  local ls = vim.split(vim.trim(s), "\n")
  return table.concat(vim.list_slice(ls, math.max(1, #ls - (n or 15))), "\n      ")
end

local so_um, so_banco = (vim.env.SO_UM or ""):match("^([^:]*):?(.*)$")
local casos = {}
for _, s in ipairs(SERVIDORES) do
  for n, banco in ipairs(s.bancos or { false }) do
    if (so_um == "" or so_um == s[1]) and (so_banco == "" or so_banco == banco) then
      casos[#casos + 1] = { s = s, banco = banco, n = n }
    end
  end
end

for _, caso in ipairs(casos) do
  local s, banco = caso.s, caso.banco
  local name, port, route, body, list_route = s[1], s[2], s[3], s[4], s[5] or s[3]
  do
    local rotulo = name .. (banco and (" · " .. banco) or "")
    section(rotulo)
    local base = H.tmp .. "/" .. name .. (banco or "")
    local cmds = {}
    -- os "!comando" do .tree rodam aqui, em ordem, depois dos arquivos
    uteis.run_async = function(cmd, cwd)
      cmds[#cmds + 1] = { cmd, cwd }
    end
    vim.fn.input = function()
      return "demo"
    end
    vim.fn.confirm = function()
      return caso.n -- a pergunta "Banco de dados" do template
    end
    local tree = io.open(vim.env.CFG .. "/templates/servidor/" .. name .. ".tree"):read("*a")
    T.process_structure(tree, base)
    local dir = base .. "/demo"
    ok(
      vim.uv.fs_stat(dir .. "/compose.yaml") and vim.uv.fs_stat(dir .. "/Dockerfile"),
      "projeto criado (Dockerfile + compose.yaml)"
    )
    local env = io.open(dir .. "/.env") and io.open(dir .. "/.env"):read("*a") or ""
    if tree:find("{{_senha_}}", 1, true) or banco then
      ok(not env:find("troque") and env:find("%x%x%x%x%x%x%x%x%x%x%x%x"), "o .env veio com senha aleatória", env)
    end
    local cmd_ok = true
    for _, c in ipairs(cmds) do
      local code, out = sh(c[1], c[2])
      cmd_ok = cmd_ok and code == 0
      if code ~= 0 then
        ok(false, "comando do template: " .. c[1], tail(out))
      end
    end
    -- MongoDB 5+ só roda em CPU com AVX. Sem AVX, o teste troca a imagem pelo 4.4
    -- (o último que roda) para ao menos provar o código da app; o aviso fica na saída.
    if banco == "mongodb" and not (io.open("/proc/cpuinfo"):read("*a")):find("%f[%w]avx%f[%W]") then
      local path = dir .. "/compose.yaml"
      local text = io.open(path):read("*a"):gsub("mongo:8", "mongo:4.4"):gsub("mongosh ", "mongo ")
      local f = assert(io.open(path, "w"))
      f:write(text)
      f:close()
      io.stdout:write("  aviso este PC não tem AVX: testado com mongo:4.4 no lugar do mongo:8\n")
    end
    if cmd_ok then
      local project = "teste-" .. name .. (banco and ("-" .. banco) or "")
      local c1, o1 = sh("docker compose -p " .. project .. " up -d --build --wait --wait-timeout 600", dir)
      ok(c1 == 0, "docker compose up: build e healthcheck ok", tail(o1, 25))
      if c1 ~= 0 then
        local _, logs = sh("docker compose -p " .. project .. " logs --no-color --tail 25 app 2>&1", dir)
        io.stdout:write("      logs da app:\n      " .. tail(logs, 25) .. "\n")
      end
      if c1 == 0 then
        local url = ("http://127.0.0.1:%d"):format(port)
        local _, health = sh(
          ("curl -s -m 10 -o /dev/null -w '%%{http_code}' %s%s"):format(
            url,
            name:find("laravel") and "/up" or (name:find("site") and "/" or "/health")
          )
        )
        ok(health == "200", "saúde responde 200", health)
        if body then
          local _, created = sh(
            ("curl -s -m 10 -w ' %%{http_code}' -X POST -H 'Content-Type: application/json' -d '%s' %s%s"):format(
              body,
              url,
              route
            )
          )
          ok(created:find("201$") and created:find("oi do teste"), "POST grava no banco (201)", created)
          local _, list = sh(("curl -s -m 10 %s%s"):format(url, list_route))
          ok(list:find("oi do teste"), "GET lê o que foi gravado", list)
        end
        local _, logs = sh("docker compose -p " .. project .. " logs --no-color app 2>&1 | tail -5", dir)
        if H.fail > 0 then
          io.stdout:write("      logs:\n      " .. tail(logs, 5) .. "\n")
        end
      end
      sh("docker compose -p " .. project .. " down -v --rmi local", dir)
    end
  end
end

io.stdout:write(("\n%d ok, %d falha(s)\n"):format(H.pass, H.fail))
os.exit(H.fail > 0 and 1 or 0)
