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
