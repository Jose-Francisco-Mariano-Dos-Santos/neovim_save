-- Servidores: cadastro, remoção, mensagens do SSH
local H = ...
local ok, section, wait, tmp, root, O, uv = H.ok, H.section, H.wait, H.tmp, H.root, H.O, vim.uv
local Publicar = require("custom.servidores.publicar")
---------------------------------------------------------------
section("Cadastro e remoção de servidores")
local Dados = require("custom.servidores.dados_salvos")
local Remotos = require("custom.servidores.gerenciar_servidores")
local Ssh = require("custom.servidores.ssh")
local hs = { host = "10.99.1.5", port = 22 }
ok(
  Ssh.ssh_error_hint(hs, "Connection refused"):find("nada escuta")
    and Ssh.ssh_error_hint(hs, "Permission denied (publickey)"):find("chave")
    and not Ssh.ssh_error_hint(hs, "Connection timed out"):find("chave"),
  "mensagem do SSH diz o motivo (fora do ar ≠ falta de chave)"
)
local function ph(t)
  local h, p, u = Dados.parse_host(t)
  return ("%s|%s|%s"):format(h, p or "", u or "")
end
ok(ph("192.168.0.9:5500") == "192.168.0.9|5500|", "host com :porta é separado", ph("192.168.0.9:5500"))
ok(
  ph("http://ana@1.2.3.4:2222/x") == "1.2.3.4|2222|ana",
  "tira http://, usuário e caminho",
  ph("http://ana@1.2.3.4:2222/x")
)
ok(ph("[2001:db8::1]:22") == "2001:db8::1|22|" and ph("vps.site.com") == "vps.site.com||", "IPv6 e nome sem porta")
ok(
  Dados.is_private("192.168.0.9")
    and Dados.is_private("172.20.1.1")
    and not Dados.is_private("172.32.0.1")
    and not Dados.is_private("8.8.8.8"),
  "IP de rede local"
)
ok(Dados.is_this_pc("127.0.0.1") and not Dados.is_this_pc("203.0.113.9"), "reconhece este PC")
local saved_file = Dados.config.file
Dados.config.file = tmp .. "/servers.json"
Dados.save({
  servers = { { name = "plok", host = "192.168.0.9:5500", port = 22 }, { name = "vps", host = "1.2.3.4" } },
  deploys = {
    { name = "web", server = "plok", mode = "docker", port = 5500, publish = { mode = "ip", public_port = 5500 } },
    { name = "api", server = "vps", mode = "docker", port = 3000, publish = { mode = "ip", public_port = 8080 } },
    { name = "bot", server = "vps", mode = "systemd", port = 4000, publish = { mode = "ip", public_port = 8080 } },
  },
  tunnels = { { name = "t", server = "plok", ["local"] = 15500, remote = 5500 } },
})
ok(Dados.server_by_name("plok").host == "192.168.0.9", "cadastro antigo IP:porta é lido só com o IP")
local rs = Publicar.remove_script(Dados.load().deploys[1], false)
ok(
  rs:find("compose") and rs:find("rm %-sf") and rs:find("ufw delete allow") and not rs:find("rm %-rf"),
  "desligar app docker: container + porta, sem apagar arquivos"
)
local rs2 = Publicar.remove_script(Dados.load().deploys[3], true)
ok(
  rs2:find("systemctl disable %-%-now") and rs2:find("rm %-rf") and not rs2:find("ufw delete"),
  "desligar app systemd: porta usada por outra app fica aberta"
)
local confirm, notify_fn = vim.fn.confirm, vim.notify
vim.fn.confirm = function()
  return 1
end
vim.notify = function() end
Remotos.remove_server(Dados.server_by_name("plok"))
local after = Dados.load()
ok(
  #after.servers == 1 and #after.deploys == 2 and #after.tunnels == 0,
  "remover servidor leva junto as apps e túneis dele",
  vim.inspect(after)
)
Remotos.remove_server({ name = "alias-x", from_ssh_config = true })
ok(vim.deep_equal(Dados.load().hidden, { "alias-x" }), "host do ~/.ssh/config só é ocultado")
vim.fn.confirm, vim.notify = confirm, notify_fn
Dados.config.file = saved_file

---------------------------------------------------------------
section("Cenários: cadastrar servidor (erros simples de quem digita)")
local ESC, user = H.ESC, H.user
H.with_data({ servers = { { name = "vps", host = "1.2.3.4" } } }, function(Dd)
  local function count()
    return #Dd.load().servers
  end
  local r = user({ ESC }, function()
    Remotos.add_server()
  end)
  ok(count() == 1 and r.left == 0, "Esc no nome: cancela sem salvar")
  r = user({ "vps" }, function()
    Remotos.add_server()
  end)
  ok(count() == 1 and r.said("Já existe"), "nome repetido é recusado com aviso", r.all())
  r = user({ "novo", "1.2.3.4", "root", "22", ESC }, function()
    Remotos.add_server()
  end)
  ok(count() == 1, "Esc na última pergunta (chave) cancela: não salva pela metade", r.all())
  r = user({ "novo", "1.2.3.4 extra", "1.2.3.5", "root", "22", "" }, function()
    Remotos.add_server()
  end)
  ok(
    Dd.server_by_name("novo") and Dd.server_by_name("novo").host == "1.2.3.5" and r.said("inválido"),
    "endereço com espaço: explica e pergunta de novo",
    r.all()
  )
  r = user({ "outro", "ana@5.6.7.8:2222", "ana", "abc", "70000", "2222", "" }, function()
    Remotos.add_server()
  end)
  local o = Dd.server_by_name("outro")
  ok(
    o and o.port == 2222 and o.user == "ana" and r.said("Porta inválida"),
    "porta SSH com letras/fora do limite: explica e pergunta de novo (não vira 22 sozinha)",
    vim.inspect(o) .. " · " .. r.all()
  )
  ok(r.prompts[3]:find("Usuário") and r.prompts[4]:find("Porta"), "ordem das perguntas", vim.inspect(r.prompts))
  r = user({ "1.2.3.4", "abc", "2200", "root" }, function()
    Ssh.edit_server(Dd.server_by_name("vps"))
  end)
  ok(
    Dd.server_by_name("vps").port == 2200 and r.said("Porta inválida"),
    "corrigir servidor: porta errada pergunta de novo",
    r.all()
  )
end)

section("Cenários: túneis e monitor")
local Tuneis = require("custom.servidores.tuneis_ssh")
local Monitor = require("custom.servidores.monitor")
H.with_data({ servers = { { name = "vps", host = "127.0.0.1" } } }, function(Dd)
  local r = user({ "http", "5432", ESC }, function()
    Tuneis.tunnel_new(Dd.server_by_name("vps"))
  end)
  ok(r.said("Porta inválida") and r.left == 0, "túnel: porta remota com texto explica e pergunta de novo", r.all())
  r = user({ "meusite.com/health", "https://meusite.com/health", "site" }, function()
    Monitor.add_check()
  end)
  local c = Dd.load().checks
  ok(
    #c == 1 and c[1].target == "https://meusite.com/health" and r.said("inválido"),
    "checagem sem http:// nem porta: explica e pergunta de novo",
    vim.inspect(c) .. " · " .. r.all()
  )
  -- monitor de verdade: uma porta aberta e uma fechada → barra "󰒍 1 fora"
  local srv = uv.new_tcp()
  srv:bind("127.0.0.1", 0)
  srv:listen(8, function() end)
  local open_port = srv:getsockname().port
  local tmp_sock = uv.new_tcp()
  tmp_sock:bind("127.0.0.1", 0)
  local closed_port = tmp_sock:getsockname().port
  tmp_sock:close()
  Dd.save({
    checks = {
      { name = "aberta", target = "127.0.0.1:" .. open_port },
      { name = "fechada", target = "127.0.0.1:" .. closed_port },
    },
  })
  user({}, function()
    Monitor.monitor_toggle()
  end)
  wait(function()
    return Monitor.status() ~= ""
  end, 8000)
  ok(Monitor.status() == "󰒍 1 fora", "barra de status: 1 fora", Monitor.status())
  user({}, function()
    Monitor.monitor_toggle()
  end)
  ok(Monitor.status() == "" and not Monitor.monitor_running(), "monitor desligado some da barra")
  srv:close()
  Monitor.results = {}
end)

---------------------------------------------------------------
section("servers.json: erro no arquivo não apaga nada")
H.caso("servers.json", function()
  local function slurp(p)
    local f = io.open(p, "rb")
    local t = f and f:read("*a")
    if f then
      f:close()
    end
    return t
  end
  local saved = Dados.config.file
  Dados.config.file = tmp .. "/quebrado.json"
  local file = Dados.config.file
  Dados.save({ servers = { { name = "vps", host = "1.2.3.4" } } })
  Dados.save({ servers = { { name = "vps", host = "1.2.3.4" }, { name = "b", host = "5.6.7.8" } } })
  ok(
    (slurp(file .. ".bak") or ""):find("1.2.3.4", 1, true) and not slurp(file .. ".bak"):find("5.6.7.8", 1, true),
    "guarda a versão anterior em .bak"
  )
  if not O.is_win then
    ok(
      vim.fn.getfperm(file .. ".bak") == "rw-------" and vim.fn.getfperm(file) == "rw-------",
      "o arquivo e a cópia só podem ser lidos por você",
      vim.fn.getfperm(file .. ".bak")
    )
  end
  local bad = '{\n  "servers": [\n    { "name": "vps" "host": "1.2.3.4" }\n  ]\n}\n'
  local f = assert(io.open(file, "wb"))
  f:write(bad)
  f:close()
  local n, saved_ok = 0, nil
  local r = user({}, function(rr)
    for _ = 1, 5 do
      n = n + #Dados.load().servers + #Dados.load().checks
    end
    wait(function()
      return #rr.msgs > 0
    end, 3000)
    n = n + #rr.msgs * 100 -- quantos avisos as leituras deram
    saved_ok = pcall(Dados.save, { servers = {} })
  end)
  ok(n == 100, "leitura com erro: as telas seguem com listas vazias e o aviso sai uma vez só", n .. " " .. r.all())
  ok(r.said("linha 3"), "o aviso diz a linha", r.all())
  ok(saved_ok == false and slurp(file) == bad, "salvar com o arquivo quebrado para e não apaga nada", slurp(file))
  local left = vim.fn.glob(tmp .. "/quebrado.json.*.tmp", false, true)
  ok(#left == 0, "nenhum arquivo temporário fica para trás")
  if not O.is_win then
    local link = tmp .. "/atalho.json"
    uv.fs_unlink(file)
    uv.fs_symlink(file, link)
    f = assert(io.open(file, "w"))
    f:write("{}")
    f:close()
    Dados.config.file = link
    Dados.save({ servers = { { name = "x" } } })
    ok(uv.fs_lstat(link).type == "link" and slurp(file):find('"x"', 1, true), "link simbólico continua sendo link")
  end
  Dados.config.file = saved
end)

section("Exportar sem IPs: também sem domínio, e-mail e IPv6")
H.caso("exportar", function()
  local dest = tmp .. "/exportado.json"
  H.with_data({
    servers = {
      { name = "vps", host = "vps.empresa.com.br", user = "root", port = 22 },
      { name = "casa", host = "2001:db8::10", user = "eu", port = 22 },
    },
    checks = {
      { name = "API", target = "https://api.empresa.com.br/health" },
      { name = "v6", target = "[2001:db8::10]:443" },
    },
    tunnels = { { name = "pg", server = "vps", ["local"] = 1, remote_host = "db.interno.net", remote = 5432 } },
    deploys = {
      { name = "api", server = "vps", port = 3000, publish = { mode = "dominio", domain = "api.empresa.com.br" } },
      { name = "web", server = "vps", port = 3001, publish = { mode = "sslip", domain = "web.1-2-3-4.sslip.io" } },
    },
    stacks = { { server = "vps", proxy = "caddy", email = "dono@empresa.com.br" } },
    hidden = { "git.empresa.com.br" },
  }, function(Dd)
    user({ "Sem IPs", dest }, function()
      Dados.export()
    end)
    local text = table.concat(vim.fn.readfile(dest), "\n")
    ok(
      not text:find("empresa")
        and not text:find("interno")
        and not text:find("2001:db8")
        and not text:find("1%-2%-3%-4"),
      "nada identifica os servidores",
      text
    )
    local e = vim.json.decode(text)
    ok(
      e.deploys[1].server == "vps"
        and e.servers[1].host == "IP"
        and e.checks[1].target:find("^https://DOMINIO%d/health$")
        and e.checks[1].target:find(e.deploys[1].publish.domain, 1, true),
      "nomes, portas e ligações entre os itens continuam",
      text
    )
    ok(Dd.load().servers[1].host == "vps.empresa.com.br", "exportar não muda os seus dados")
    user({ "Completo", dest }, function()
      Dados.export()
    end)
    ok(table.concat(vim.fn.readfile(dest)):find("dono@empresa.com.br", 1, true), "o completo continua completo")
  end)
end)

section("Menu do servidor: não tranca você para fora")
if not O.is_win and vim.fn.executable("bash") == 1 then
  local Servicos = require("custom.servidores.servicos")
  H.caso("parar", function()
    local ran = {}
    local function stop(answer, unit)
      ran = {}
      return user({ unit, "Parar", answer }, function()
        H.with(Ssh, {
          run = function(_, _, cb)
            cb(true, "ssh.service loaded active running OpenBSD\ncron.service loaded active running Cron\n", "")
          end,
          term = function(_, cmd)
            ran[#ran + 1] = cmd
          end,
        }, function()
          Servicos.services({ name = "vps", host = "1.2.3.4" })
        end)
      end)
    end
    local r = stop("Não", "ssh")
    ok(
      #ran == 0 and (r.prompts[3] or ""):find("perde o acesso", 1, true),
      "parar o ssh: avisa que você perde o acesso",
      vim.inspect(r.prompts)
    )
    r = stop("Sim", "cron")
    ok(#ran == 1 and #r.prompts == 3, "parar outro serviço: confirma e para", vim.inspect(ran))
  end)
  local rules =
    "Status: active\n\n[ 1] 2222/tcp                   ALLOW IN    Anywhere\n[ 2] 8080/tcp                   ALLOW IN    Anywhere\n[ 3] OpenSSH (v6)               ALLOW IN    Anywhere (v6)\n[ 4] 2200:2300/tcp              ALLOW IN    Anywhere\n[12] 25/tcp                     DENY IN     Anywhere\n"
  local function ufw(script, input)
    local log = tmp .. "/ufw-" .. uv.hrtime()
    local bin = H.fake_bin({
      sudo = 'exec env "$@"',
      install = "exit 0",
      sshd = 'echo "port 2222"',
      ufw = ("if [ \"$1\" = status ]; then cat <<'EOF'\n%s\nEOF\nelse echo \"$*\" >> '%s'; fi"):format(rules, log),
    })
    local res = vim
      .system({ "bash", "-c", script }, { text = true, stdin = input, env = { PATH = bin .. ":" .. vim.env.PATH } })
      :wait(10000)
    local f = io.open(log)
    local calls = f and f:read("*a") or ""
    if f then
      f:close()
    end
    return calls, res.stdout .. res.stderr
  end
  H.caso("ativar firewall", function()
    local calls, out = ufw(Servicos.firewall_on_script(22), "")
    ok(
      calls:find("allow 22/tcp", 1, true) and calls:find("allow 2222/tcp", 1, true) and calls:find("enable%s*$"),
      "ativar firewall: libera a porta cadastrada e a que o sshd usa de verdade",
      calls .. out
    )
  end)
  H.caso("remover regra", function()
    local s = Servicos.firewall_delete_script(22)
    for _, n in ipairs({ "1", "3", "4" }) do
      local calls, out = ufw(s, n .. "\nnão\n")
      ok(
        calls == "" and out:find("trancado para fora", 1, true),
        "remover a regra do SSH (" .. n .. "): avisa e não remove",
        calls .. out
      )
    end
    local yes = ufw(s, "1\nSIM\n")
    local other = ufw(s, "2\n")
    local none, out = ufw(s, "9\n")
    ok(yes == "delete 1\n" and other == "delete 2\n", "com SIM remove; a de outra porta não pergunta", yes .. other)
    ok(none == "" and out:find("não há regra 9", 1, true), "número que não existe: não remove nada", out)
  end)
end
