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
local fg_new = Tor.command("fg", "newnym")
ok(
  fg_new:find("pkill", 1, true) ~= nil and fg_new:match("; tor$") ~= nil,
  "newnym (primeiro plano) derruba E sobe de novo (antes só desligava o Tor)",
  fg_new
)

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
