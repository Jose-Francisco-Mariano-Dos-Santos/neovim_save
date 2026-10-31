-- Rede / independência de conexão (lua/custom/rede/)
local H = ...
local ok, section = H.ok, H.section

section("Rede: todos os módulos carregam e têm open()")
for _, name in ipairs({ "saida", "proxy", "vpn", "tor", "hotspot", "chisel", "publicar_livre" }) do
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
local Saida = require("custom.rede.saida")
ok(type(Saida.vpn_interfaces()) == "table", "vpn_interfaces() devolve lista")
ok(type(Saida.status()) == "string", "status() devolve texto para a lualine")
-- com uma variável de proxy no ambiente, env_proxy() precisa achar
local saved = vim.env.ALL_PROXY
vim.env.ALL_PROXY = "socks5://127.0.0.1:9999"
ok(Saida.env_proxy() == "socks5://127.0.0.1:9999", "env_proxy() lê a variável de ambiente")
vim.env.ALL_PROXY = saved

section("Rede · proxy: salvar e reler perfis")
local Proxy = require("custom.rede.proxy")
local data = Proxy.load()
ok(type(data.profiles) == "table", "load() traz a lista de perfis")
ok(type(data.no_proxy) == "string" and data.no_proxy:find("127.0.0.1"), "no_proxy padrão inclui 127.0.0.1")

section("Rede · chisel: binário e estado")
local Chisel = require("custom.rede.chisel")
ok(type(Chisel.bin) == "function", "bin() existe (procura o chisel)")
ok(type(Chisel.active) == "table", "tabela de túneis ativos existe")
