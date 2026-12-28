-- Este PC numa rede restrita (escola, empresa, Wi-Fi público): só DNS e as
-- portas 80/443 saem. O que funciona, e as mensagens do que não funciona
-- precisam dizer o motivo e a alternativa.
-- Só roda com: bash tests/vps.sh escola   (ESCOLA_BLOQUEIO=reject para o outro tipo)
local H = ...
local ok, section, wait, user = H.ok, H.section, H.wait, H.user
local env = vim.env.NVIM_TESTE_ESCOLA
section("Rede restrita tipo escola (" .. (vim.env.ESCOLA_BLOQUEIO or "drop") .. ")")
if not env then
  io.stdout:write("  (pulado: rode bash tests/vps.sh escola)\n")
  return
end
local host, key, known = env:match("^([^:]+):([^:]+):(.+)$")
local Dados = require("custom.servidores.dados_salvos")
local Ssh = require("custom.servidores.ssh")
local Tuneis = require("custom.servidores.tuneis_ssh")
Dados.config.ssh_options = { "-o", "UserKnownHostsFile=" .. known, "-o", "ConnectTimeout=6" }

local function run(server, sh)
  local res
  Ssh.run(server, sh, function(...)
    res = { ... }
  end)
  wait(function()
    return res ~= nil
  end, 40000)
  return unpack(res or { false, "", "sem resposta" })
end

local web = vim
  .system({ "curl", "-s", "-o", "/dev/null", "-m", "10", "-w", "%{http_code}", "https://github.com" }, { text = true })
  :wait()
ok(web.stdout ~= "000", "sites (443) funcionam nesta rede", web.stdout)

local srv22 = { name = "escola", host = host, port = 22, user = "deploy", key = key }
local srv443 = vim.tbl_extend("force", srv22, { port = 443 })

local good, _, err = run(srv22, "true")
ok(
  not good and err:find("rede") and err:find("443"),
  "SSH na porta 22 bloqueado: explica que é a rede (não o servidor) e sugere a 443",
  err
)
local good443, out = run(srv443, "whoami")
ok(good443 and vim.trim(out) == "deploy", "SSH pela porta 443 funciona na rede restrita", out)

-- túnel SSH pela 443
local probe = vim.uv.new_tcp()
probe:bind("127.0.0.1", 0)
local lp = probe:getsockname().port
probe:close()
H.with_data({ servers = { srv443 } }, function()
  local t = { name = "t", server = "escola", ["local"] = lp, remote = 22 }
  local started
  user({}, function()
    Tuneis.tunnel_start(t, function()
      started = true
    end)
    wait(function()
      return started
    end, 20000)
  end)
  local opened
  require("custom.servidores.monitor").check("127.0.0.1:" .. lp, function(o)
    opened = o
  end)
  wait(function()
    return opened ~= nil
  end)
  ok(opened == true, "túnel SSH pela porta 443 abre", tostring(opened))
  user({}, function()
    Tuneis.tunnel_stop(t)
  end)
end)

-- link da internet (Cloudflare): usa a porta 7844, que redes assim bloqueiam
if H.cloudflared() then
  local Cloudflare = require("custom.servidores.compartilhar.link_cloudflare")
  local url, why
  local proc = Cloudflare.quick_tunnel(8080, function(u, e)
    url, why = u, e or ""
  end)
  wait(function()
    return why ~= nil or url ~= nil
  end, 60000)
  pcall(proc.kill, proc, 15)
  ok(
    not url and why and why:find("7844") and why:find("rede"),
    "link da internet bloqueado: explica que a rede fecha a porta 7844 e o que fazer",
    tostring(url) .. " · " .. tostring(why)
  )
else
  ok(false, "cloudflared disponível", "download falhou (443 deveria passar)")
end
