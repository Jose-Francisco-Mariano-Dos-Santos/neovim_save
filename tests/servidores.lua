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

section("Painel: app e SSH dizem a verdade")
H.caso("painel", function()
  local P = require("custom.servidores.painel_geral")
  ok(
    P.is_app_container("stack-api-1", "api")
      and P.is_app_container("api", "api")
      and not P.is_app_container("stack-minha-api-1", "api")
      and P.is_app_container("stack-minha-api-1", "minha-api"),
    "a app api não aparece rodando por causa da minha-api"
  )
  local s = { name = "vps", host = "1.2.3.4" }
  ok(P.ssh_problem(s, "Permission denied (publickey).", true) == "nokey", "sem chave: diz sem chave")
  local st, why = P.ssh_problem(s, "Host key verification failed.", true)
  ok(st == "error" and why:find("chave do servidor mudou"), "chave do servidor mudou: não vira “sem chave”", why)
  st, why = P.ssh_problem(s, "Unable to negotiate: no matching host key type\n(falha no SSH)", true)
  ok(st == "error" and why:find("no matching host key"), "erro sem tradução: mostra a mensagem do ssh", why)
  ok(P.ssh_problem(s, "Permission denied", false) == "off", "porta fechada: fora do ar")
end)

section("Copiar chave: não gruda na anterior")
if not O.is_win then
  H.caso("copiar chave", function()
    local home = tmp .. "/casa-chave"
    vim.fn.mkdir(home .. "/.ssh", "p")
    local f = assert(io.open(home .. "/.ssh/authorized_keys", "wb"))
    f:write("ssh-ed25519 AAAA eu") -- sem quebra de linha no fim
    f:close()
    local script = Remotos.copy_key_script or "mkdir -p ~/.ssh && cat >> ~/.ssh/authorized_keys"
    vim.system({ "sh", "-c", script }, { stdin = "ssh-ed25519 BBBB novo\n", env = { HOME = home } }):wait(5000)
    ok(
      vim.deep_equal(
        vim.fn.readfile(home .. "/.ssh/authorized_keys"),
        { "ssh-ed25519 AAAA eu", "ssh-ed25519 BBBB novo" }
      ),
      "arquivo sem quebra de linha no fim: as duas chaves valem",
      table.concat(vim.fn.readfile(home .. "/.ssh/authorized_keys"), "|")
    )
  end)
end
H.caso("copiar chave (Windows)", function()
  H.with(O, { is_win = true }, function()
    local s =
      require("custom.servidores.este_pc.servidor_ssh").ssh_enable_script("ssh-ed25519 AAAA eu", "eu", "1.2.3.4")
    ok(
      not s:find("Add-Content -Path $ak -Value", 1, true) and s:find('EndsWith("`n")', 1, true),
      "Windows: confere a quebra de linha antes de somar a chave",
      s
    )
  end)
end)

section("Serviços: o que caiu ou foi parado por aqui não some")
H.caso("serviços", function()
  local Servicos = require("custom.servidores.servicos")
  local cmds = {}
  local out = "ssh.service loaded active running OpenBSD\n● backup.service loaded failed failed Cópia da noite\n"
  local shown
  local function open(answers)
    return user(answers, function()
      local real = vim.ui.select
      vim.ui.select = function(items, o, cb)
        if type(items[1]) == "table" and items[1].unit then
          shown = vim.tbl_map(o.format_item, items)
        end
        return real(items, o, cb)
      end
      H.with(Ssh, {
        run = function(_, cmd, cb)
          cmds[#cmds + 1] = cmd
          cb(
            true,
            cmd:find("loja.service", 1, true)
                and out .. "@@parados\nId=loja.service\nDescription=Loja\nLoadState=loaded\n"
              or out,
            ""
          )
        end,
        term = function() end,
      }, function()
        Servicos.services({ name = "vps", host = "1.2.3.4" })
      end)
    end)
  end
  open({ ESC })
  ok(
    cmds[1]:find("failed") and table.concat(shown, "\n"):find("falhou.*backup"),
    "o serviço que falhou aparece, e primeiro",
    table.concat(shown, "\n")
  )
  out = out .. "loja.service loaded active running Loja\n"
  open({ "loja", "Parar", "Sim" })
  out = out:gsub("loja.service.*", "")
  open({ ESC })
  ok(
    table.concat(shown, "\n"):find("parado.*loja"),
    "o que você parou por aqui continua na lista",
    table.concat(shown, "\n")
  )
end)

section("Túnel: espera ficar de pé; dois servidores com o mesmo banco")
if not O.is_win then
  H.caso("túnel", function()
    local python = vim.fn.executable("python3") == 1
    -- ssh de mentira: demora 2,5 s para "entrar" e só então escuta na porta local
    local bin = H.fake_bin({
      ssh = [[case "$*" in *recusa*) echo "Permission denied" >&2; exit 255 ;; esac
sleep 2.5
for a; do case "$a" in *:127.0.0.1:*) p=${a%%:*} ;; esac; done
exec python3 -c "import socket,time,sys
s=socket.socket(); s.setsockopt(socket.SOL_SOCKET,socket.SO_REUSEADDR,1); s.bind(('127.0.0.1',int(sys.argv[1]))); s.listen(9); time.sleep(20)" "$p"]],
    })
    local path = vim.env.PATH
    vim.env.PATH = bin .. ":" .. path
    H.with_data({ servers = { { name = "a", host = "1.2.3.4" }, { name = "b", host = "recusa" } } }, function()
      local probe = uv.new_tcp()
      probe:bind("127.0.0.1", 0)
      local port = probe:getsockname().port
      probe:close()
      local open, t = nil, { server = "a", ["local"] = port, remote = 5432 }
      if python then
        user({}, function()
          Tuneis.tunnel_start(t, function()
            Monitor.check("127.0.0.1:" .. port, function(up)
              open = up
            end)
          end)
          wait(function()
            return open ~= nil
          end, 10000)
        end)
        ok(open == true, "só segue com o túnel de pé (a conexão demorou mais de 2 s)", tostring(open))
        ok(Tuneis.free_port(port) ~= port, "outro servidor com o mesmo banco: usa outra porta local")
        user({}, function()
          Tuneis.tunnel_stop(t)
        end)
      end
      local res
      user({}, function()
        Tuneis.tunnel_start({ server = "b", ["local"] = port + 1, remote = 5432 }, function(up)
          res = tostring(up)
        end)
        wait(function()
          return res ~= nil
        end, 5000)
      end)
      ok(res == "false", "o túnel não subiu: não segue como se estivesse aberto", res)
    end)
    vim.env.PATH = path
  end)
end

section("Checagens: localhost, nomes repetidos e PC sem curl")
H.caso("checagens", function()
  local function check(target)
    local res
    Monitor.check(target, function(...)
      res = { ... }
    end)
    wait(function()
      return res ~= nil
    end, 8000)
    return res or {}
  end
  local srv = uv.new_tcp()
  srv:bind("127.0.0.1", 0) -- só IPv4: o localhost costuma resolver primeiro para ::1
  srv:listen(8, function() end)
  local port = srv:getsockname().port
  H.with(uv, {
    getaddrinfo = function(_, p, _, cb)
      cb(nil, { { addr = "::1", port = tonumber(p) }, { addr = "127.0.0.1", port = tonumber(p) } })
    end,
  }, function()
    local r = check("localhost:" .. port)
    ok(r[1] == true, "localhost: tenta o IPv4 depois do IPv6", r[2])
  end)
  H.with(O, {
    has = function(b)
      return b ~= "curl" and vim.fn.executable(b) == 1
    end,
  }, function()
    local path = vim.env.PATH
    vim.env.PATH = H.fake_bin({})
    local good, r = pcall(check, "http://127.0.0.1:" .. port .. "/x")
    vim.env.PATH = path
    ok(
      good and r[1] == true and tostring(r[2]):find("sem curl"),
      "URL sem curl: confere a porta e diz isso",
      vim.inspect(r)
    )
  end)
  H.with_data({ servers = {} }, function(Dd)
    for _, target in ipairs({ "https://site.com/api", "https://site.com/loja" }) do
      H.with(vim.ui, {
        input = function(o, cb)
          cb(o.prompt:find("Alvo") and target or o.default)
        end,
      }, function()
        H.with(vim, { notify = function() end }, function()
          Monitor.add_check()
        end)
      end)
    end
    local c = Dd.load().checks
    ok(c[1].name ~= c[2].name, "dois alvos no mesmo host: nomes diferentes", c[1].name .. " / " .. c[2].name)
    -- cadastros antigos já têm nomes iguais: os resultados não se misturam
    Dd.save({ checks = { { name = "x", target = "127.0.0.1:" .. port }, { name = "x", target = "127.0.0.1:1" } } })
    local done
    Monitor.results = {}
    Monitor.check_all(function()
      done = true
    end, true)
    wait(function()
      return done
    end, 8000)
    ok(
      vim.tbl_count(Monitor.results) == 2,
      "nomes iguais já salvos: cada um com o seu resultado",
      vim.inspect(Monitor.results)
    )
    Monitor.results = {}
  end)
  srv:close()
end)

section("<leader>ko: rede que cai e servidor que não é Linux")
H.caso("ko", function()
  local base = table.concat(Ssh.ssh_base({ host = "1.2.3.4" }, { batch = true }), " ")
  ok(
    base:find("ServerAliveInterval=15", 1, true) and base:find("ServerAliveCountMax=3", 1, true),
    "conexão morta é percebida em ~45 s",
    base
  )
  if not O.is_win then
    -- "macOS": sem /proc, free, nproc nem ip; sysctl e vm_stat no lugar
    local bin = H.fake_bin({
      free = "exit 127",
      nproc = "exit 127",
      ip = "exit 127",
      sysctl = "echo 8",
      uptime = '[ "$1" = -p ] && exit 1; echo "up 3 days"',
    })
    local res = vim
      .system(
        { "bash", "-c", Remotos.status_script or "exit 9" },
        { text = true, env = { PATH = bin .. ":" .. vim.env.PATH } }
      )
      :wait(10000)
    ok(
      res.stdout:find("up 3 days") and res.stdout:find("núcleos: 8"),
      "Status funciona sem os programas do Linux",
      res.stdout .. res.stderr
    )
  end
end)

section("Oracle: duas VPS com o mesmo nome")
H.with_data({ servers = { { name = "vps-oracle", host = "1.1.1.1" } } }, function()
  local Oracle = require("custom.servidores.publicar.oracle_cloud")
  ok(
    not Oracle.check_vps_name("vps-oracle") and Oracle.check_vps_name("vps-oracle-2"),
    "nome que já existe é recusado (as portas abririam no servidor antigo)"
  )
end)

section("~/.ssh/config: Match e Include")
H.caso("ssh config", function()
  local home = H.tmp .. "/casa-ssh"
  vim.fn.mkdir(home .. "/.ssh/extra", "p")
  local function put(name, lines)
    vim.fn.writefile(lines, home .. "/.ssh/" .. name)
  end
  put("config", {
    "Host vps",
    "  HostName 1.2.3.4",
    'Match host 9.9.9.9 exec "true"',
    "  User errado",
    "  Port 9999",
    "Include extra/*.conf",
    "Include config",
  })
  put("extra/a.conf", { "Host casa", "  HostName 5.6.7.8", "  User eu", "Include extra/a.conf ~/.ssh/config" })
  local real = vim.fn.expand
  local list = H.with(vim.fn, {
    expand = function(p, ...)
      if type(p) == "string" and p:sub(1, 1) == "~" then
        return home .. p:sub(2)
      end
      return real(p, ...)
    end,
  }, function()
    return Dados.servers({ servers = {}, hidden = {} })
  end)
  local by = {}
  for _, s in ipairs(list) do
    by[s.name] = s
  end
  ok(
    by.vps and by.vps.user == nil and by.vps.port == nil,
    "o que está no Match não vai para o Host de cima",
    vim.inspect(by.vps)
  )
  ok(
    by.casa and by.casa.host == "5.6.7.8" and by.casa.user == "eu",
    "lê os hosts dos arquivos incluídos",
    vim.inspect(list)
  )
  ok(#list == 2, "arquivo que inclui a si mesmo: não trava nem repete", #list)
end)

section("SSH em rede bloqueada: motivo, salto e túnel")
H.caso("rede bloqueada", function()
  local s = { name = "vps", host = "203.0.113.5", user = "eu" }
  for _, e in ipairs({ "Connection reset by peer", "kex_exchange_identification: Connection closed by remote host" }) do
    local hint = Ssh.ssh_error_hint(s, e, true)
    ok(hint:find("bloqueia SSH", 1, true), e .. ": explica", hint)
  end
  local term = table.concat(Ssh.ssh_base(s, { tty = true }), " ")
  local every, count = term:match("ServerAliveInterval=(%d+)"), term:match("ServerAliveCountMax=(%d+)")
  ok(every and every * count >= 240, "terminal não congela quando a rede cai, e tolera uns 5 min", term)

  if O.is_win then
    return
  end
  local path, Monitor = vim.env.PATH, require("custom.servidores.monitor")
  -- ssh falso: -G responde o caminho; sem ele, entra ou falha conforme o arquivo "cai"
  local dir = H.tmp .. "/ssh-salto"
  vim.fn.mkdir(dir, "p")
  vim.env.PATH = H.fake_bin({
    ssh = ([=[case "$*" in
*-G*) sleep 0.3; echo "hostname 203.0.113.5"; echo "port 22"; [ -e '%s/salto' ] && echo "proxyjump porteiro"; exit 0;;
*) [ -e '%s/cai' ] && { echo "Connection closed by UNKNOWN port 65535" >&2; exit 255; }; exit 0;; esac]=]):format(
      dir,
      dir
    ),
    socat = "exit 0",
    tunel = "exit 0 # servidores_cmd",
  }) .. ":" .. path
  local tested, went
  local function try(answers)
    tested, went = nil, nil
    return H.user(answers, function(r)
      H.with(Monitor, {
        check = function(t, cb)
          tested = tested or t -- depois vêm a 443 e a 80, da explicação
          vim.schedule(function()
            cb(false, "tempo esgotado")
          end)
        end,
      }, function()
        local t0 = uv.hrtime()
        Ssh.ensure_reachable(s, function()
          went = true
        end)
        r.ms = (uv.hrtime() - t0) / 1e6
        wait(function()
          return went or #r.prompts > 0
        end, 8000)
      end)
    end)
  end
  local fine, err = pcall(function()
    vim.fn.writefile({}, dir .. "/salto")
    local r = try({})
    ok(went and not tested, "com ProxyJump: testa pelo próprio ssh, não pela porta", r.all())
    ok(r.ms < 200, "e sem travar a tela", r.ms)
    vim.fn.writefile({}, dir .. "/cai")
    r = try({ H.ESC })
    ok(
      not went and (r.prompts[1] or ""):find("porteiro", 1, true),
      "salto fora do ar: diz por onde passa",
      r.prompts[1]
    )
    vim.fn.delete(dir .. "/salto")
    local ran
    H.with(require("custom.servidores.executar_com_previa"), {
      confirm_run = function(_, _, cmd)
        ran = cmd
      end,
    }, function()
      r = try({ "Passar este servidor pelo túnel da Central (Tor)" })
      wait(function()
        return ran
      end, 2000)
    end)
    ok(tested == "203.0.113.5:22", "sem salto: testa a porta como antes", tested)
    ok(
      (ran or ""):find("servidores add '203.0.113.5'", 1, true),
      "bloqueado: oferece o túnel da Central",
      ran or r.all()
    )
  end)
  vim.env.PATH = path
  Ssh.proxied = {}
  if not fine then
    error(err, 0)
  end
end)

section("Serviços: reiniciar ou parar não derruba a sessão nem o SSH")
H.caso("serviços essenciais", function()
  local Servicos = require("custom.servidores.servicos")
  local function act(unit, action, answer, server)
    local ran = {}
    local r = user({ unit, action, answer }, function()
      H.with(Ssh, {
        run = function(_, _, cb)
          cb(true, unit .. ".service loaded active running X\n", "")
        end,
        term = function(_, cmd)
          ran[#ran + 1] = cmd
        end,
      }, function()
        Servicos.services(server)
      end)
    end)
    return ran, r
  end
  local vps = { name = "vps", host = "1.2.3.4" }
  local ran, r = act("docker", "Reiniciar", "Não", vps)
  ok(
    #ran == 0 and (r.prompts[3] or ""):find("containers"),
    "reiniciar o docker: pergunta antes",
    vim.inspect(r.prompts)
  )
  ran = act("NetworkManager", "Reiniciar", "Não", vps)
  ok(#ran == 0, "reiniciar a rede: pergunta antes")
  ran = act("cron", "Reiniciar", nil, vps)
  ok(#ran == 1, "reiniciar um serviço comum: direto")
  for _, unit in ipairs({ "lightdm", "gdm3", "dbus", "systemd-logind", "getty@tty1", "user@1000" }) do
    local _, blocked = Servicos.risk(unit, nil, "restart")
    ok(blocked, "neste PC, " .. unit .. " nunca roda por aqui")
  end
  local _, remote = Servicos.risk("dbus", vps, "restart")
  ok(not remote, "no servidor, avisa em vez de proibir")
  ok(
    Servicos.restart_command("ssh", vps):find("^sudo sshd %-t && sudo systemctl restart ssh"),
    "reiniciar o ssh: só com a configuração válida"
  )
  for name, want in pairs({ RpcSs = true, ["com.apple.WindowServer"] = true, Dhcp = false, Spooler = false }) do
    local _, no = Servicos.risk_other(name)
    ok(
      (no or false) == want,
      "Windows/macOS: " .. name .. (want and " nunca roda por aqui" or " pode, perguntando antes")
    )
  end
  ok(Servicos.risk_other("Dhcp"):find("rede"), "Windows: avisa quando é a rede")
end)
