-- Visto de OUTRO aparelho: o celular (Termux) acessa o que este PC abre.
-- Os comandos rodam SÓ no container isolado "testes" do celular
-- (tests/termux-container.sh). Só roda com:
--   NVIM_TESTE_CELULAR="u0_a423@192.168.15.2:8022:$HOME/.ssh/nvim_teste_termux:$HOME/.ssh/known_hosts_termux" \
--     nvim --headless -u NONE -l tests/run.lua celular
local H = ...
local ok, section, wait, user, tmp = H.ok, H.section, H.wait, H.user, H.tmp
local env = vim.env.NVIM_TESTE_CELULAR
section("Visto do celular (container isolado no Termux)")
if not env then
  io.stdout:write("  (pulado: veja o começo de tests/celular.lua)\n")
  return
end
local phone = H.phone

local c0, who = phone("id -un; . /etc/os-release; echo $ID; ls /sdcard >/dev/null 2>&1 && echo SDCARD-VISIVEL || true")
ok(c0 == 0 and who:find("debian") and not who:find("SDCARD"), "entra só no container isolado do celular", who)
if c0 ~= 0 then
  return
end

-- pasta de teste
local base = tmp .. "/cel"
vim.fn.mkdir(base .. "/pub", "p")
vim.fn.writefile({ "ola celular" }, base .. "/pub/a.txt")
vim.fn.writefile({ "SEGREDO" }, base .. "/pub/.env")
vim.fn.writefile({ "FORA" }, base .. "/fora.txt")
local Share = require("custom.servidores.compartilhar")
local Registro = require("custom.servidores.seguranca.acessos_abertos")

local function shared(audience)
  for _, it in pairs(Registro.items) do
    if it.id:find("^pasta:") and it.audience == audience then
      return it
    end
  end
end

--- código HTTP (e corpo) pedido pelo celular
local function get(url)
  local _, out = phone(("curl -s --path-as-is -m 15 -w '\\n%%{http_code}' %q"):format(url))
  local body, code = out:match("^(.-)\n?(%d%d%d)$")
  return code or "000", body or out
end

---------------------------------------------------------------
section("Compartilhar pasta na rede local, aberta pelo celular")
do
  user({ base .. "/pub", "Rede local", "15 minutos" }, function()
    Share.folder()
  end)
  local e = shared("rede local")
  ok(e and e.url:find("^http://192%.168%."), "link da rede local usa o IP do Wi-Fi", e and e.url)
  if e then
    local code, body = get(e.url .. "a.txt")
    ok(code == "200" and body:find("ola celular"), "celular baixa o arquivo pela rede local", code .. " " .. body)
    local c_env = get(e.url .. ".env")
    local c_up = get(e.url .. "../fora.txt")
    local c_code = get(e.url:gsub("/%x+/$", "/errado/") .. "a.txt")
    ok(
      c_env == "404" and c_up == "404" and c_code == "404",
      "do celular: .env, ../ e código errado dão 404",
      c_env .. " " .. c_up .. " " .. c_code
    )
    user({}, function()
      Registro.close(e.id)
    end)
    local c_after = get(e.url .. "a.txt")
    ok(c_after == "000", "fechado: o celular não alcança mais", c_after)
  end
end

---------------------------------------------------------------
section("Receber a chave SSH do celular por curl (recusando no fim)")
do
  local ak = vim.fn.expand("~/.ssh/authorized_keys")
  local before = vim.fn.filereadable(ak) == 1 and vim.fn.sha256(table.concat(vim.fn.readfile(ak), "\n")) or ""
  local url, called
  local r = user({ 2 }, function(rr) -- 2 = Cancelar na confirmação
    require("custom.servidores.este_pc.receber_chave").receive_key(function()
      called = true
    end)
    for _, l in ipairs(vim.api.nvim_buf_get_lines(0, 0, -1, false)) do
      url = url or l:match("(http://%S+)")
    end
    local code, out = phone(
      "rm -f /tmp/k /tmp/k.pub; ssh-keygen -q -t ed25519 -N '' -C celular-teste -f /tmp/k && ssh-keygen -lf /tmp/k.pub | awk '{print $2}' && curl -s -m 15 -T /tmp/k.pub "
        .. (url or "http://sem-url")
    )
    rr.phone = out
    rr.phone_code = code
    wait(function()
      return #rr.prompts >= 1
    end, 10000)
  end)
  local fp = (r.phone or ""):match("(SHA256:%S+)")
  ok(url and url:find("^http://192%.168%."), "endereço para o celular na rede local", url)
  ok(
    fp and (r.phone or ""):find("Chave recebida: " .. fp, 1, true),
    "celular recebe a confirmação com a mesma impressão digital",
    r.phone
  )
  ok(
    r.prompts[1] and fp and r.prompts[1]:find(fp, 1, true) and r.prompts[1]:find("192.168.15", 1, true),
    "o PC pergunta mostrando a impressão digital e de onde veio",
    r.prompts[1]
  )
  local after = vim.fn.filereadable(ak) == 1 and vim.fn.sha256(table.concat(vim.fn.readfile(ak), "\n")) or ""
  ok(not called and before == after, "recusada: o authorized_keys do PC não mudou")
  local again = get(url or "http://x")
  ok(again == "000", "depois de receber, o endereço fecha", again)
end

---------------------------------------------------------------
section("Link da internet (Cloudflare) aberto pelo celular")
if not H.cloudflared() then
  ok(false, "cloudflared disponível", "sem internet para baixar")
else
  local r = user({ base .. "/pub", "Internet", "15 minutos" }, function(rr)
    Share.folder()
    wait(function()
      return rr.said("no ar") or rr.said("Não consegui")
    end, 40000)
  end)
  local e = shared("internet")
  ok(e and e.url:find("trycloudflare%.com"), "link da internet criado", r.all())
  if e then
    local code, body
    -- nome novo: o DNS do celular pode levar alguns segundos
    for _ = 1, 12 do
      code, body = get(e.url .. "a.txt")
      if code == "200" then
        break
      end
      vim.wait(3000)
    end
    ok(code == "200" and body:find("ola celular"), "celular abre o link pela internet", code .. " " .. tostring(body))
    user({}, function()
      Registro.close(e.id)
    end)
    local closed
    for _ = 1, 8 do
      closed = get(e.url .. "a.txt")
      if closed ~= "200" then
        break
      end
      vim.wait(2000)
    end
    ok(closed ~= "200", "fechado: o link para de abrir no celular", closed)
  end
end

---------------------------------------------------------------
section("Live Server na rede local, aberto pelo celular")
do
  local L = require("custom.web.live_server")
  local site = tmp .. "/cel-site"
  vim.fn.mkdir(site, "p")
  vim.fn.writefile({ "<html><body>site do live server</body></html>" }, site .. "/index.html")
  vim.fn.writefile({ "SEGREDO" }, site .. "/.env")
  user({}, function()
    L.start(site, true)
  end)
  local c_before = get(("http://%s:%d/"):format(H.O.lan_ip(), L.port))
  ok(c_before == "000", "sem ativar: o celular não alcança (só este PC)", c_before)
  user({ "15 minutos" }, function()
    L.lan_toggle()
  end)
  local code, body = get(L.lan and L.lan.url or "http://x")
  ok(
    code == "200" and body:find("site do live server") and body:find("EventSource"),
    "na rede: o celular abre o site (com o recarregar automático)",
    code
  )
  local c_env = get((L.lan and L.lan.url or "http://x/") .. ".env")
  ok(c_env == "404", "na rede: o celular não vê o .env", c_env)
  local url = L.lan and L.lan.url
  user({}, function()
    L.stop()
  end)
  ok(get(url or "http://x") == "000", "Live Server parado: some da rede")
end
