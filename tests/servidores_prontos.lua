-- Servidores prontos (templates/servidor/): cria cada um pelo motor de
-- templates, sobe com docker compose (--wait: espera o healthcheck), testa
-- /health e uma gravação no banco, e apaga tudo (down -v).
--   bash tests/servidores-prontos.sh [nome]
local H = dofile(vim.env.CFG .. "/tests/helpers.lua")
local ok, section = H.ok, H.section
local T = require("custom.projetos.templates")
local uteis = require("custom.projetos.uteis")

-- { template, porta, rota que grava, corpo JSON (nil = só GET) }
local SERVIDORES = {
  { "python-api-postgres", 8000, "/api/notas", '{"texto":"oi do teste"}' },
  { "go-api-postgres", 8080, "/api/notas", '{"texto":"oi do teste"}' },
  { "node-api-postgres-redis", 3000, "/api/notas", '{"texto":"oi do teste"}' },
  { "spring-api-postgres", 8080, "/api/notas", '{"texto":"oi do teste"}' },
  { "laravel-mysql", 8080, "/up" },
  { "site-estatico-caddy", 8080, "/" },
}

local function sh(cmd, cwd, ms)
  local r = vim.system({ "bash", "-c", cmd }, { text = true, cwd = cwd }):wait(ms or 1200000)
  return r.code, (r.stdout or "") .. (r.stderr or "")
end

local function tail(s, n)
  local ls = vim.split(vim.trim(s), "\n")
  return table.concat(vim.list_slice(ls, math.max(1, #ls - (n or 15))), "\n      ")
end

for _, s in ipairs(SERVIDORES) do
  local name, port, route, body = s[1], s[2], s[3], s[4]
  if vim.env.SO_UM == nil or vim.env.SO_UM == "" or vim.env.SO_UM == name then
    section(name)
    local base = H.tmp .. "/" .. name
    local cmds = {}
    -- os "!comando" do .tree rodam aqui, em ordem, depois dos arquivos
    uteis.run_async = function(cmd, cwd)
      cmds[#cmds + 1] = { cmd, cwd }
    end
    vim.fn.input = function()
      return "demo"
    end
    local tree = io.open(vim.env.CFG .. "/templates/servidor/" .. name .. ".tree"):read("*a")
    T.process_structure(tree, base)
    local dir = base .. "/demo"
    ok(
      vim.uv.fs_stat(dir .. "/compose.yaml") and vim.uv.fs_stat(dir .. "/Dockerfile"),
      "projeto criado (Dockerfile + compose.yaml)"
    )
    local env = io.open(dir .. "/.env") and io.open(dir .. "/.env"):read("*a") or ""
    if tree:find("{{_senha_}}", 1, true) then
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
    if cmd_ok then
      local project = "teste-" .. name
      local c1, o1 = sh("docker compose -p " .. project .. " up -d --build --wait --wait-timeout 300", dir)
      ok(c1 == 0, "docker compose up: build e healthcheck ok", tail(o1, 25))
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
          local _, list = sh(("curl -s -m 10 %s%s"):format(url, route))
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
