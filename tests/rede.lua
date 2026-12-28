-- Rede / independência de conexão (lua/custom/rede/)
local H = ...
local ok, section = H.ok, H.section

section("Rede: todos os módulos carregam e têm open()")
for _, name in ipairs({ "conexao_atual", "proxy", "vpn", "tor", "hotspot", "chisel", "publicar_de_qualquer_rede" }) do
  local good, mod = pcall(require, "custom.rede." .. name)
  ok(good and type(mod.open) == "function", "custom.rede." .. name .. " carrega com open()", good and nil or mod)
end

section("Rede: índice (sections) aponta para funções válidas")
local R = require("custom.rede")
ok(#R.sections >= 11, "índice tem as 11 seções (7 novas + 4 movidas)", #R.sections)
local all_fn = true
for _, s in ipairs(R.sections) do
  if type(s[3]) ~= "function" then
    all_fn = false
  end
end
ok(all_fn, "toda seção tem uma ação (função)")

section("Rede · saída: detecção local (sem internet)")
local Saida = require("custom.rede.conexao_atual")
ok(type(Saida.vpn_interfaces()) == "table", "vpn_interfaces() devolve lista")
ok(type(Saida.status()) == "string", "status() devolve texto para a lualine")
-- com uma variável de proxy no ambiente, env_proxy() precisa achar
local saved = vim.env.ALL_PROXY
vim.env.ALL_PROXY = "socks5://127.0.0.1:9999"
ok(Saida.env_proxy() == "socks5://127.0.0.1:9999", "env_proxy() lê a variável de ambiente")
vim.env.ALL_PROXY = saved

section("Rede · proxy: salvar e reler perfis")
local Proxy = require("custom.rede.proxy")
-- pasta de estado temporária: os testes nunca leem o rede_proxy.json de verdade
local data = H.with(vim.fn, {
  stdpath = function()
    return H.tmp
  end,
}, function()
  return Proxy.load()
end)
ok(type(data.profiles) == "table", "load() traz a lista de perfis")
ok(type(data.no_proxy) == "string" and data.no_proxy:find("127.0.0.1"), "no_proxy padrão inclui 127.0.0.1")

section("Rede · chisel: binário e estado")
local Chisel = require("custom.rede.chisel")
ok(type(Chisel.bin) == "function", "bin() existe (procura o chisel)")
ok(type(Chisel.active) == "table", "tabela de túneis ativos existe")

section("Rede · saída: o que conta como VPN ligada (Linux, macOS, Windows)")
for _, name in ipairs({ "wg0", "wg-casa", "tun0", "tap1", "utun4", "ppp0", "tailscale0", "nordlynx", "proton0" }) do
  ok(Saida.is_vpn_name(name), name .. " é VPN")
end
for _, name in ipairs({ "Tailscale", "WireGuard Tunnel", "OpenVPN TAP-Windows6" }) do
  ok(Saida.is_vpn_name(name), name .. " é VPN (nome de placa do Windows)")
end
for _, name in ipairs({ "eth0", "wlp2s0", "en0", "lo", "docker0", "Wi-Fi", "Ethernet", "tunnel-do-jogo", "tape", "wgx" }) do
  ok(not Saida.is_vpn_name(name), name .. " não é VPN")
end
-- macOS: utun0..3 do sistema existem sempre, só com IPv6
local v6 = { family = "inet6", ip = "fe80::1", internal = false }
local mac = Saida.vpn_from({
  utun0 = { v6 },
  utun1 = { v6 },
  en0 = { { family = "inet", ip = "192.168.0.10", internal = false } },
})
ok(#mac == 0, "macOS: utun só com IPv6 (do sistema) não conta como VPN", vim.inspect(mac))
local on = Saida.vpn_from({
  utun0 = { v6 },
  utun4 = { v6, { family = "inet", ip = "100.64.0.2", internal = false } },
  Tailscale = { { family = "ipv4", ip = "100.64.0.3", internal = false } },
})
ok(
  #on == 2 and on[1].name == "Tailscale" and on[2].ip == "100.64.0.2",
  "interface de VPN com IPv4 conta",
  vim.inspect(on)
)

section("Rede · VPN: configs do WireGuard (saídas gravadas)")
local Vpn = require("custom.rede.vpn")
ok(
  vim.deep_equal(Vpn.parse_conf_list("/etc/wireguard/casa.conf\nwg0.conf\r\nnota.txt\n"), { "casa", "wg0" }),
  "lista de arquivos → nomes das configs (caminho inteiro ou só o nome)"
)
ok(
  vim.deep_equal(
    Vpn.parse_wg_links(
      "5: wg0: <POINTOPOINT,NOARP,UP,LOWER_UP> mtu 1420 qdisc noqueue\n7: wg-casa@NONE: <POINTOPOINT> mtu 1420\n"
    ),
    { "wg0", "wg-casa" }
  ),
  "ip -o link show type wireguard → interfaces"
)
local nm = Vpn.parse_nm_wireguard(
  "escola\\:2:wireguard:wg1\nIFCE_Open:802-11-wireless:wlp2s0\nfora:wireguard:\nlo:loopback:lo\n"
)
ok(
  #nm == 2 and nm[1].name == "escola:2" and nm[1].on and nm[2].name == "fora" and not nm[2].on,
  "nmcli: só as conexões WireGuard, com ':' no nome e ligada/desligada",
  vim.inspect(nm)
)
local merged = Vpn.merge_wg({ "casa", "wg0" }, { "wg0", "solta" }, nm)
local by = {}
for _, t in ipairs(merged) do
  by[t.name] = t
end
ok(#merged == 5, "junta pasta + ativas + NetworkManager sem repetir", #merged)
ok(by.wg0.on and not by.casa.on, "config da pasta aparece ligada quando a interface está de pé")
ok(by.solta.on, "interface ativa aparece mesmo sem dar para ler a pasta (/etc/wireguard é só do root)")
-- conexão "casa" do NetworkManager na interface "wg-casa": uma linha só, do nmcli
local nm2 = Vpn.parse_nm_wireguard("casa:wireguard:wg-casa\n")
local merged2 = Vpn.merge_wg({}, { "wg-casa" }, nm2)
ok(
  #merged2 == 1 and merged2[1].name == "casa" and merged2[1].on and merged2[1].via == "nmcli",
  "interface de uma conexão do NetworkManager não vira 2ª linha do wg-quick",
  vim.inspect(merged2)
)
ok(Vpn.wg_command(by.wg0, "down") == "sudo wg-quick down 'wg0'" or H.O.is_win, "config da pasta: sudo wg-quick")
ok(
  Vpn.wg_command(by.fora, "up"):match("^nmcli connection up ") ~= nil,
  "conexão do NetworkManager liga pelo nmcli (sem sudo)"
)
local dirs = Vpn.wg_dirs()
if H.O.is_win then
  ok(#dirs == 0, "Windows: sem pasta de configs (é o aplicativo WireGuard)")
elseif H.O.is_mac then
  ok(dirs[1]:match("/etc/wireguard$") ~= nil and #dirs == 2, "macOS: pastas do Homebrew", vim.inspect(dirs))
else
  ok(dirs[1] == "/etc/wireguard", "Linux: /etc/wireguard")
end

local ts = Vpn.parse_tailscale('{"BackendState":"NeedsLogin","Self":{"TailscaleIPs":null}}')
ok(ts.up == false and ts.ip == nil, "tailscale deslogado (TailscaleIPs: null) não quebra a tela", vim.inspect(ts))
ts = Vpn.parse_tailscale('{"BackendState":"Running","Self":{"TailscaleIPs":["100.64.0.2","fd7a::2"]}}')
ok(ts.up and ts.ip == "100.64.0.2", "tailscale ligado: estado e IP")
ok(Vpn.parse_tailscale("não é json").up == false, "tailscale: saída inesperada vira 'desligado'")

section("Rede: o que muda por sistema")
local route, dns = H.O.default_route_cmd(), H.O.dns_cmd()
ok(
  type(route) == "table" and vim.fn.executable(route[1]) == 1,
  "rota padrão: o comando existe neste sistema",
  route[1]
)
ok(type(dns) == "table" and vim.fn.executable(dns[1]) == 1, "DNS: o comando existe neste sistema", dns[1])
local Tor = require("custom.rede.tor")
if H.O.is_win then
  ok(#Tor.modes() == 0, "Windows: a tela do Tor não oferece systemd/sudo/pkill")
  ok(Chisel._install_script() == nil, "Windows: chisel sem instalador próprio (a tela explica o que baixar)")
else
  ok(type(Tor.modes()) == "table", "Tor: modos calculados sem erro")
  local script = Chisel._install_script()
  ok(type(script) == "string" and script:find("chisel", 1, true) ~= nil, "chisel: instalador vem de uma fonte só")
end

section("Rede · Tor: identidade nova reinicia (SIGHUP só relê a config)")
local Tor = require("custom.rede.tor")
local cmd_user = Tor.command("user", "newnym")
ok(cmd_user:find("restart", 1, true) ~= nil, "newnym (user) = systemctl --user restart", cmd_user)
ok(Tor.command("system", "newnym"):find("restart", 1, true) ~= nil, "newnym (system) = sudo systemctl restart")
ok(select(2, Tor.command("system", "newnym")) == true, "modo system sempre pede janela elevada (admin)")
ok(Tor.command("user", "start"):find("start tor", 1, true) ~= nil, "start continua start")

section("Rede · Tor no terminal: encerra só o Tor aberto por esta tela")
if H.O.is_linux then
  H.caso("tor do terminal", function()
    -- "tor" de mentira; pkill/killall só anotam (nunca chegam ao Tor de verdade deste PC)
    local log = H.tmp .. "/matou-todos"
    local all = ("echo \"$0 $*\" >> '%s'"):format(log)
    local bin = H.fake_bin({ tor = "while :; do sleep 0.2; done", pkill = all, killall = all })
    local env = { PATH = bin .. ":" .. vim.env.PATH }
    local procs = {}
    local function start(script)
      local p = { fim = false }
      p.obj = vim.system({ "bash", "-c", script }, { env = env, text = true }, function(r)
        p.fim, p.out = true, r.stdout
      end)
      procs[#procs + 1] = p
      vim.wait(700, function()
        return p.fim
      end, 20)
      return p
    end
    local function run(script)
      return vim.system({ "bash", "-c", script }, { env = env, text = true }):wait(30000)
    end
    local fine, err = pcall(function()
      local outro = start("exec tor -f outro-torrc") -- o da Central ou do .onion
      local r = run((Tor.command("fg", "stop")))
      ok(r.code ~= 0 and not outro.fim, "sem Tor desta tela: desligar não encerra o dos outros", r.stdout)
      local nosso = start((Tor.command("fg", "start")))
      ok(not nosso.fim, "ligar: fica rodando no terminal")
      ok(start((Tor.command("fg", "start"))).fim, "ligar de novo: diz que já está ligado")
      local novo = start((Tor.command("fg", "newnym")))
      vim.wait(3000, function()
        return nosso.fim
      end, 20)
      ok(nosso.fim and not novo.fim and not outro.fim, "identidade nova: troca só o desta tela")
      vim.wait(300)
      r = run((Tor.command("fg", "stop")))
      vim.wait(2000, function()
        return novo.fim
      end, 20)
      ok(r.code == 0 and novo.fim and not outro.fim, "desligar: encerra o desta tela e só ele", r.stdout)
      ok(vim.fn.filereadable(log) == 0, "nenhum pkill/killall por nome")
    end)
    for _, p in ipairs(procs) do
      pcall(p.obj.kill, p.obj, 9)
    end
    if not fine then
      error(err, 0)
    end
  end)
end

section("Rede · VPN: importar não troca uma configuração de mesmo nome sem perguntar")
if not H.O.is_win then
  H.caso("importar WireGuard", function()
    local dir, novo = H.tmp .. "/wireguard", H.tmp .. "/casa.conf"
    vim.fn.mkdir(dir, "p")
    local env = { PATH = H.fake_bin({ sudo = 'exec env "$@"' }) .. ":" .. vim.env.PATH }
    local dest = dir .. "/casa.conf"
    local function import(answer)
      return vim
        .system({ "bash", "-c", Vpn.wg_import_script(novo, dir) }, { env = env, stdin = answer, text = true })
        :wait(9000)
    end
    vim.fn.writefile({ "PrivateKey = NOVA" }, novo)
    local r = import("")
    ok(r.code == 0 and vim.fn.readfile(dest)[1]:find("NOVA"), "nome livre: importa direto", r.stderr)
    ok(vim.fn.getfperm(dest) == "rw-------", "a configuração (com a chave) só é lida pelo dono")
    vim.fn.writefile({ "PrivateKey = ANTIGA" }, dest)
    r = import("n\n")
    ok(
      r.code == 3 and vim.fn.readfile(dest)[1]:find("ANTIGA"),
      "mesmo nome: pergunta, e “não” deixa como está",
      r.stdout
    )
    ok(import("").code == 3 and vim.fn.readfile(dest)[1]:find("ANTIGA"), "sem resposta: não troca")
    r = import("s\n")
    local copies = vim.fn.glob(dir .. "/casa.conf.antes-*", false, true)
    ok(
      r.code == 0
        and vim.fn.readfile(dest)[1]:find("NOVA")
        and #copies == 1
        and vim.fn.readfile(copies[1])[1]:find("ANTIGA"),
      "trocar: guarda a antiga",
      r.stdout .. r.stderr
    )
    ok(
      import("").code == 0 and #vim.fn.glob(dir .. "/casa.conf.antes-*", false, true) == 1,
      "arquivo igual: nem pergunta"
    )
  end)
end

section("Busca e substituir: trecho literal para pré-filtrar (<leader>sr)")
-- a função de verdade (não uma cópia): lua/custom/projetos/buscar_e_substituir.lua
local seed = require("custom.projetos.buscar_e_substituir").literal_seed
ok(seed("minhaFuncao") == "minhaFuncao", "palavra inteira é o trecho literal")
ok(seed("\\<set_env\\>") == "set_env", "ignora \\< \\> e pega o miolo")
ok(seed("a.b") == nil, "sem trecho literal de 3+ letras → lê todos os arquivos")
ok(seed("foo\\.barra") == "barra", "ponto escapado só separa os trechos")
ok(seed("\\d\\+total") == nil and seed("total\\d") == "total", "classe \\d separa; \\+ desliga o pré-filtro")
-- o pré-filtro nunca pode esconder uma linha que a regex casa: para cada busca,
-- a linha casa (vim.regex) e, havendo trecho, a linha TEM de conter o trecho
for _, case in ipairs({
  { "foo\\|barbaz", "foo = 1", "alternativa \\|" },
  { "\\vfoo|barbaz", "foo = 1", "alternativa em \\v" },
  { "colour*", "colou", "quantificador *" },
  { "colou\\=r", "color", "quantificador \\=" },
  { "abc\\{0,1}def", "abdef", "quantificador \\{}" },
  { "\\cfoobar", "FooBar", "\\c (sem diferenciar maiúsculas)" },
  { "x[abcdef]", "xa", "classe [...]" },
  { "\\(foobar\\)\\?x", "x", "grupo opcional" },
  { "\\<set_env\\>", "call set_env()", "limite de palavra" },
  { "nome\\.campo", "nome.campo = 1", "ponto literal" },
}) do
  local re = vim.regex(case[1])
  local s = seed(case[1])
  ok(
    re:match_str(case[2]) ~= nil and (s == nil or case[2]:find(s, 1, true) ~= nil),
    "pré-filtro não esconde resultado: " .. case[3],
    ("busca %s · trecho %s"):format(case[1], tostring(s))
  )
end

section("Rede · saída: só diz VPN/Tor quando a internet sai por eles")
do
  local function has(list, text)
    return table.concat(list or {}, "\n"):find(text, 1, true) ~= nil
  end
  local ifaces = {
    tailscale0 = { { family = "inet", ip = "100.64.0.2", internal = false } },
    wlan0 = { { family = "inet", ip = "192.168.0.9", internal = false } },
  }
  H.caso("resumo da saída", function()
    ok(Saida.vpn_in_use(ifaces, "192.168.0.9") == nil, "Tailscale só com a malha: não é a saída")
    ok(Saida.vpn_in_use(ifaces, "100.64.0.2") == "tailscale0", "Tailscale com nó de saída: é a saída")
    local tor = { port = 9150, name = "Tor da Central ou do Tor Browser", tor = true }
    local s = { vpns = Saida.vpn_from(ifaces), locals = { tor }, r = { tor9150 = '{"IsTor":true,"IP":"9.9.9.9"}' } }
    local via, warn, idle = Saida.summary(s)
    ok(via:find("^direto") and #warn == 0, "Tor e VPN ligados sem uso: a saída é direta", via)
    ok(
      has(idle, "9150") and has(idle, "9.9.9.9") and has(idle, "tailscale0"),
      "e diz o que está ligado",
      vim.inspect(idle)
    )
    s.proxy, s.r.via_proxy = "socks5h://127.0.0.1:9150", ""
    via, warn, idle = Saida.summary(s)
    ok(via:find("Tor", 1, true) and has(warn, "não responde"), "proxy fora do ar: avisa", via)
    ok(not has(idle, "9150"), "o proxy em uso não aparece como parado")
    ok(Saida.proxy_name("socks5h://127.0.0.1:40000"):find("WARP"), "40000 é o WARP, não o Tor")
    ok(Saida.proxy_name("http://127.0.0.1:10809") == "Xray", "10809 é o Xray")
    ok(Saida.tor_ip('{"IsTor":false,"IP":"1.1.1.1"}') == nil, "resposta fora do Tor não conta")
  end)
  H.caso("país do IP direto", function()
    local t = Saida.tasks({ { port = 9150, tor = true }, { port = 40000 } })
    ok(vim.tbl_contains(t.pais, "--noproxy"), "país: consulta sem o proxy", table.concat(t.pais, " "))
    ok(t.tor9150 and not t.tor40000, "só as portas do Tor são testadas como Tor")
  end)
  H.caso("portas locais", function()
    local srv = vim.uv.new_tcp()
    srv:bind("127.0.0.1", 0)
    srv:listen(5, function() end)
    local port, old = srv:getsockname().port, Saida.LOCAL
    Saida.LOCAL = { { port = port, name = "X" }, { port = 1, name = "fechada" } }
    local got
    Saida.local_proxies(function(l)
      got = l
    end)
    H.wait(function()
      return got ~= nil
    end, 3000)
    Saida.LOCAL = old
    srv:close()
    ok(got and #got == 1 and got[1].name == "X", "acha só a porta aberta", vim.inspect(got))
  end)
end

section("Rede · proxy: o que veio do sistema volta, DNS pelo proxy, ssh -D")
H.caso("proxy", function()
  local names =
    { "HTTP_PROXY", "http_proxy", "HTTPS_PROXY", "https_proxy", "ALL_PROXY", "all_proxy", "NO_PROXY", "no_proxy" }
  local before = {}
  for _, k in ipairs(names) do
    before[k] = vim.env[k]
    vim.env[k] = nil
  end
  local path = vim.env.PATH
  -- ssh falso: "lento" abre a porta do -D depois de 2 s; "fora" falha; anota os PIDs
  local log = H.tmp .. "/ssh-d.pids"
  local bin = H.fake_bin({
    curl = "echo 1.2.3.4",
    ssh = ([=[
echo $$ >> '%s'
for a in "$@"; do [ "$p" = "-D" ] && porta=$a; p=$a; done
case "$*" in *fora*) sleep 2; echo "Connection refused" >&2; exit 255;; esac
exec python3 -c 'import socket,sys,time
time.sleep(2)
s=socket.socket(); s.setsockopt(socket.SOL_SOCKET,socket.SO_REUSEADDR,1); s.bind(("127.0.0.1",int(sys.argv[1]))); s.listen(5); time.sleep(40)' "$porta"]=]):format(
      log
    ),
  })
  local function free()
    local t = vim.uv.new_tcp()
    t:bind("127.0.0.1", 0)
    local p = t:getsockname().port
    t:close()
    return p
  end
  local fine, err = pcall(H.with, vim.fn, {
    stdpath = function()
      return H.tmp
    end,
  }, function()
    vim.env.HTTPS_PROXY, vim.env.NO_PROXY = "http://escola:3128", "intranet"
    vim.env.PATH = bin .. ":" .. path
    local r = H.user({}, function()
      Proxy.enable("socks5://127.0.0.1:9050")
      ok(vim.env.ALL_PROXY == "socks5h://127.0.0.1:9050", "variável em socks5h (DNS pelo proxy)", vim.env.ALL_PROXY)
      Proxy.disable()
    end)
    ok(r.said("ssh"), "avisa que o ssh (deploy) não passa pelo proxy", r.all())
    ok(
      vim.env.HTTPS_PROXY == "http://escola:3128" and vim.env.NO_PROXY == "intranet" and vim.env.ALL_PROXY == nil,
      "desligar devolve o proxy do sistema",
      vim.env.HTTPS_PROXY
    )
    if H.O.is_win then
      return
    end
    local one, two, early = free(), free(), nil
    H.user({}, function(rr)
      Proxy.start_ssh_socks("eu@lento", one)
      vim.wait(1700)
      early = Proxy.active
      H.wait(function()
        return Proxy.active ~= nil
      end, 6000)
      ok(
        early == nil and Proxy.active == "socks5://127.0.0.1:" .. one,
        "ssh -D: ativo só com a porta aberta",
        rr.all()
      )
      Proxy.start_ssh_socks("eu@lento", two)
      H.wait(function()
        return Proxy.active == "socks5://127.0.0.1:" .. two
      end, 8000)
      local pids = vim.fn.readfile(log)
      ok(
        #pids == 2 and vim.uv.kill(tonumber(pids[1]), 0) ~= 0,
        "um segundo ssh -D encerra o primeiro",
        vim.inspect(pids)
      )
      Proxy.disable()
      Proxy.start_ssh_socks("eu@fora", one)
      H.wait(function()
        return rr.said("não abriu")
      end, 6000)
      ok(
        rr.said("Connection refused") and Proxy.active == nil,
        "servidor recusou: diz o motivo e não fica ativo",
        rr.all()
      )
    end)
  end)
  pcall(H.user, {}, function()
    if Proxy.active or Proxy.socks_proc then
      Proxy.disable()
    end
  end)
  vim.env.PATH = path
  for _, k in ipairs(names) do
    vim.env[k] = before[k]
  end
  if not fine then
    error(err, 0)
  end
end)

section("Rede · chisel: ativo só quando o servidor aceita")
if not H.O.is_win then
  H.caso("chisel", function()
    local dir = H.fake_bin({
      chisel = [=[case "$*" in
*bom*) sleep 2; echo "2026/01/01 10:00:00 client: Connected (Latency 1ms)" >&2; sleep 30;;
*) echo "2026/01/01 10:00:00 client: Connection error: dial tcp: refused" >&2; sleep 30;; esac]=],
    })
    H.with(Chisel, {
      bin = function()
        return dir .. "/chisel"
      end,
    }, function()
      local up, why
      local wait_s = Chisel.WAIT
      Chisel.WAIT = 3
      H.user({}, function(r)
        Chisel.client_reverse("http://bom:1", 80, 3000, function()
          up = true
        end)
        vim.wait(1700)
        ok(not up, "ainda conectando: não diz que está ativo", r.all())
        H.wait(function()
          return up
        end, 3000)
        ok(up and r.said("ativo"), "servidor aceitou: ativo", r.all())
        Chisel.stop("http://bom:1", 80, 3000)
        up = nil
        Chisel.client_reverse(
          "http://ruim:1",
          80,
          3000,
          function()
            up = true
          end,
          nil,
          function(w)
            why = w
          end
        )
        H.wait(function()
          return why ~= nil
        end, 5000)
        ok(not up and why and r.said("refused"), "não conectou: desiste e diz o motivo", r.all())
        ok(next(Chisel.active) == nil, "e não deixa o chisel rodando")
        Chisel.stop("http://ruim:1", 80, 3000)
      end)
      Chisel.WAIT = wait_s
    end)
  end)
end

section("Rede · hotspot: nomes com dois-pontos, saída temporária, placa em uso")
H.caso("hotspot", function()
  local Hot = require("custom.rede.hotspot")
  local devs =
    Hot.parse_devices("wlan0:wifi:connected:Casa\\: 5G\nAA\\:BB:bt:disconnected:\nlo:loopback:connected:lo\n")
  ok(#devs == 2 and devs[1].conn == "Casa: 5G" and devs[2].dev == "AA:BB", "nome com ':'", vim.inspect(devs))
  local cmd = Hot.use_command(devs[1])
  ok(
    cmd:find("device modify", 1, true) and not cmd:find("connection modify", 1, true),
    "prioridade não fica gravada",
    cmd
  )
  ok(Hot.hotspot_card(devs).drops == "Casa: 5G", "única placa em uso: diz qual conexão cai")
  local free = { devs[1], { dev = "wlan1", type = "wifi", state = "disconnected", conn = "" } }
  ok(Hot.hotspot_card(free).dev == "wlan1" and not Hot.hotspot_card(free).drops, "placa livre: usa ela")
  if H.O.is_linux then
    local path, Exec = vim.env.PATH, require("custom.servidores.executar_com_previa")
    vim.env.PATH = H.fake_bin({
      nmcli = 'case "$*" in *mode*) echo ap;; *) echo "wlan0:wifi:connected:Casa";; esac',
    }) .. ":" .. path
    local ran
    pcall(H.with, Exec, {
      confirm_run = function(_, _, c)
        ran = c
      end,
    }, function()
      local r = H.user({ "Não" }, function(rr)
        Hot.create()
        H.wait(function()
          return #rr.prompts > 0
        end, 3000)
      end)
      ok(
        (r.prompts[1] or ""):find("derruba", 1, true) and not ran,
        "criar com a placa em uso: pergunta antes",
        r.prompts[1]
      )
      Hot.stop()
      H.wait(function()
        return ran
      end, 3000)
      ok((ran or ""):find("connection down id 'Casa'", 1, true), "x desliga o hotspot", ran)
    end)
    vim.env.PATH = path
  end
end)

section("Rede · ação segura: se der errado, o comando não vale")
if not H.O.is_win then
  local Segura = require("custom.base.acao_segura")
  -- programas falsos: `on` = mudança valendo · `cai` = sem internet depois · `sem` = sem internet sempre
  local d = H.tmp .. "/segura"
  vim.fn.mkdir(d, "p")
  local real = vim.env.PATH
  local path = H.fake_bin({
    curl = ("[ -e %s/sem ] && exit 7; [ -e %s/on ] && [ -e %s/cai ] && exit 7; exit 0"):format(d, d, d),
    sleep = "exit 0",
    sudo = 'exec "$@"',
    ["systemd-run"] = ('[ -e %s/sem-agenda ] && exit 1; echo "agendou on=$(ls %s/on 2>/dev/null)" >> %s/log; touch %s/timer'):format(
      d,
      d,
      d,
      d
    ),
    systemctl = ('case "$*" in *is-active*) [ -e %s/timer ];; *stop*) rm -f %s/timer;; esac'):format(d, d),
  }) .. ":" .. real
  local function run(marks, extra, input, env)
    vim.fn.delete(d, "rf")
    vim.fn.mkdir(d, "p")
    for _, m in ipairs(marks) do
      vim.fn.writefile({}, d .. "/" .. m)
    end
    local script = Segura.script(
      vim.tbl_extend("force", { fazer = "touch " .. d .. "/on", desfazer = "rm -f " .. d .. "/on" }, extra or {})
    )
    local e = vim.tbl_extend("force", { PATH = path, SSH_CONNECTION = "" }, env or {})
    local r = vim.system({ "bash", "-c", script }, { text = true, env = e, stdin = input or "" }):wait(15000)
    return r.code, vim.uv.fs_stat(d .. "/on") ~= nil, vim.uv.fs_stat(d .. "/timer") ~= nil, r.stdout .. r.stderr
  end
  local code, on, timer, out = run({})
  ok(code == 0 and on and not timer, "deu certo: fica valendo e a volta agendada sai", out)
  if H.O.is_linux then
    ok(vim.fn.readfile(d .. "/log")[1] == "agendou on=", "a volta é agendada antes de mudar qualquer coisa")
    code, on = run({ "sem-agenda" })
    ok(code == 3 and not on, "sem volta agendada: o comando nem roda")
    code, on, timer, out = run({}, { fazer = "touch " .. d .. "/on; rm -f " .. d .. "/timer" })
    ok(code == 4 and not on, "passou do prazo: não diz que deu certo", out)
  end
  code, on, timer, out = run({ "cai" })
  ok(code == 4 and not on and not timer, "a internet caiu: desfaz na hora", out)
  code, on = run({}, { fazer = "touch " .. d .. "/on; false" })
  ok(code == 4 and not on, "o comando falhou no meio: desfaz")
  code, on = run({ "sem" })
  ok(code == 0 and on, "já estava sem internet (trocando para o celular): não atrapalha")
  code, on = run({ "cai" }, { confirmar = true }, "\n")
  ok(code == 4 and not on, "queda esperada sem confirmar: desfaz")
  code, on = run({ "cai" }, { confirmar = true }, "ok\n")
  ok(code == 0 and on, "queda esperada e confirmada: fica")
  code, on = run({}, nil, "", { SSH_CONNECTION = "1 2 3 4" })
  ok(code == 4 and not on, "por SSH sem confirmar: desfaz")
  code, on = run({}, { sudo = true })
  ok(code == 0 and on, "com sudo: mesmo caminho")
  code, on = run({ "on" }, { ja = "[ -e " .. d .. "/on ]", fazer = "false" })
  ok(code == 3 and on, "já estava ligado: não roda, e não derruba o que funcionava")
  local r = H.user({}, function()
    Segura.terminou("Teste")(3)
    Segura.terminou("Teste")(4)
  end)
  local said = vim.inspect(r)
  ok(
    said:find("nada mudou", 1, true) and said:find("desfeito", 1, true),
    "o aviso separa “não rodou” de “desfeito”",
    said
  )

  -- quem usa
  local Hot, Vpn = require("custom.rede.hotspot"), require("custom.rede.vpn")
  local casa = { dev = "wlan0", type = "wifi", state = "connected", conn = "Casa" }
  ok(Hot.undo_use(casa) == "nmcli device reapply 'wlan0'", "saída: a volta retoma o que está salvo")
  ok(
    Hot.wifi_script("Celular", { casa }):find("desfazer() { nmcli connection up id 'Casa'", 1, true),
    "outro Wi-Fi: a volta é a rede de antes"
  )
  local up = Vpn.wg_script({ name = "wg0", via = "wg-quick" }, "up")
  ok(
    up:find("desfazer() { sudo wg-quick down 'wg0'", 1, true)
      and (up:find("sudo systemd-run", 1, true) ~= nil) == H.O.is_linux, -- o macOS não tem systemd
    "VPN: ligar é protegido",
    up
  )
  ok(up:find("ip link show dev 'wg0'", 1, true), "VPN: confere antes se já está ligada")
  ok(Vpn.wg_script({ name = "wg0", via = "wg-quick" }, "down") == "sudo wg-quick down 'wg0'", "VPN: desligar é direto")
  vim.env.PATH = H.fake_bin({ nmcli = 'case "$*" in *Nada*) exit 10;; *) echo "AA\\:BB\\:CC\\:DD\\:EE\\:FF";; esac' })
    .. ":"
    .. real
  local mac, none = nil, "?"
  require("custom.rede.conexao_atual").mac_script("Casa", function(s)
    mac = s
  end)
  require("custom.rede.conexao_atual").mac_script("Nada", function(s)
    none = s
  end)
  H.wait(function()
    return mac and none ~= "?"
  end, 3000)
  vim.env.PATH = real
  ok(
    (mac or ""):find("cloned-mac-address 'AA:BB:CC:DD:EE:FF'", 1, true),
    "MAC aleatório: a volta devolve o MAC de antes",
    mac
  )
  ok(none == nil, "MAC de uma conexão que não existe: nada roda")
end
