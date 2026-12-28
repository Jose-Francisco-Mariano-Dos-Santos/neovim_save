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
  r = user({ "novo", "1.2.3.4 extra" , "1.2.3.5", "root", "22", "" }, function()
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
  ok(Dd.server_by_name("vps").port == 2200 and r.said("Porta inválida"), "corrigir servidor: porta errada pergunta de novo", r.all())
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
