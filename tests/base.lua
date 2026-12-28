-- Base: módulos carregam e diferenças entre sistemas (lua/custom/base/sistema_operacional.lua)
local H = ...
local ok, section, wait, tmp, root, O, uv = H.ok, H.section, H.wait, H.tmp, H.root, H.O, vim.uv
local Sistema = require("custom.servidores.este_pc.servidor_ssh")

---------------------------------------------------------------
section("Todos os módulos carregam")
-- inclui as subpastas: lua/custom/servidores/tuneis_ssh.lua → custom.servidores.tuneis_ssh
local base = vim.fs.normalize(root .. "/lua") .. "/"
local mods = vim.fn.glob(base .. "custom/**/*.lua", false, true)
ok(#mods > 20, "módulos encontrados em lua/custom/", #mods)
for _, f in ipairs(mods) do
  local m = vim.fs.normalize(f):sub(#base + 1):gsub("%.lua$", ""):gsub("/init$", ""):gsub("/", ".")
  local good, err = pcall(require, m)
  ok(good, m, err)
end

---------------------------------------------------------------
section("Referências entre arquivos (nada aponta para módulo/função que não existe)")
-- Pega nome antigo esquecido depois de mover/dividir arquivos:
--   require("custom.x")            o arquivo existe?
--   require("custom.x").f          f existe em custom.x?
--   call("custom.x", "f")          idem (atalhos e comandos: qualquer f("custom.x", "nome"))
--   local X = require("custom.x") … X.f   idem
-- Campos que só existem enquanto algo roda (ex.: porta do Live Server) ficam em `runtime`.
local runtime = { ["custom.web.live_server"] = { port = true, root = true, server = true } }
local broken = {}
local function field_ok(mod, name)
  if (runtime[mod] or {})[name] then
    return true
  end
  local good, m = pcall(require, mod)
  return good and type(m) == "table" and m[name] ~= nil
end
local files = vim.fn.glob(root .. "/lua/**/*.lua", false, true)
for _, f in ipairs(files) do
  local rel = f:sub(#root + 2)
  -- sem comentários (exemplos de uso neles não contam)
  local src = table.concat(vim.fn.readfile(f), "\n"):gsub("%-%-[^\n]*", "")
  for mod in src:gmatch('require%("(custom[%w_.]*)"%)') do
    if not package.searchpath(mod, package.path) and not pcall(require, mod) then
      broken[#broken + 1] = rel .. ": módulo " .. mod
    end
  end
  for mod, name in src:gmatch('require%("(custom[%w_.]*)"%)%.([%a_][%w_]*)') do
    if not field_ok(mod, name) then
      broken[#broken + 1] = rel .. ": " .. mod .. "." .. name
    end
  end
  for mod, name in src:gmatch('[%w_]+%("(custom[%w_.]*)", "([%w_]+)"') do
    if not field_ok(mod, name) then
      broken[#broken + 1] = rel .. ": " .. mod .. "." .. name
    end
  end
  for alias, mod in src:gmatch('local ([%a_][%w_]*) = require%("(custom[%w_.]*)"%)%f[^.]') do
    for name in src:gmatch("[^%w_.]" .. alias .. "%.([%a_][%w_]*)") do
      if not field_ok(mod, name) then
        broken[#broken + 1] = ("%s: %s.%s (%s)"):format(rel, alias, name, mod)
      end
    end
  end
end
broken = vim.fn.uniq(vim.fn.sort(broken))
ok(
  #broken == 0,
  #files .. " arquivos: toda referência a lua/custom existe",
  "\n    " .. table.concat(broken, "\n    ")
)

---------------------------------------------------------------
section("Leitura de portas (saídas gravadas dos três sistemas)")
local ss = O.parse_ss([[
tcp   LISTEN 0 4096   127.0.0.53%lo:53    0.0.0.0:*  users:(("systemd-resolve",pid=500,fd=14))
tcp   LISTEN 0 511          0.0.0.0:3000  0.0.0.0:*  users:(("node",pid=900,fd=20))
tcp   LISTEN 0 511             [::]:3000     [::]:*  users:(("node",pid=900,fd=21))
udp   UNCONN 0 0            0.0.0.0:5353  0.0.0.0:*
]])
ok(#ss == 3 and ss[2].port == 3000 and ss[2].exp == "todas" and ss[2].proc == "node", "ss (Linux)", vim.inspect(ss))
local lsof = O.parse_lsof([[
COMMAND          PID USER  FD   TYPE DEVICE SIZE/OFF NODE NAME
node           12345 ana   23u  IPv6 0x1      0t0  TCP [::1]:3000 (LISTEN)
Google\x20Chrome 777 ana   40u  IPv4 0x2      0t0  TCP 192.168.0.5:9222 (LISTEN)
rapportd         612 ana    9u  IPv4 0x3      0t0  TCP *:49152 (LISTEN)
]])
ok(
  #lsof == 3 and lsof[1].exp == "local" and lsof[2].proc == "Google Chrome" and lsof[3].exp == "todas",
  "lsof (macOS)",
  vim.inspect(lsof)
)
local ns = O.parse_netstat(
  [[
  Proto  Endereço local         Endereço externo       Estado         PID
  TCP    0.0.0.0:3000           0.0.0.0:0              OUVINDO         8420
  TCP    127.0.0.1:5432         0.0.0.0:0              OUVINDO         4321
  TCP    192.168.0.20:49702     142.250.79.14:443      ESTABELECIDO    9000
  TCP    [::1]:5173             [::]:0                 OUVINDO         8420
  UDP    0.0.0.0:5353           *:*                                    2345
]],
  '"node.exe","8420","Console","1","80 K"\n"postgres.exe","4321","Services","0","20 K"\n'
)
ok(
  #ns == 3 and ns[1].proc == "node" and ns[3].proc == "postgres" and ns[3].exp == "local",
  "netstat (Windows, em português)",
  vim.inspect(ns)
)
ok(O.parse_etime("2-03:04:05") == 183845 and O.parse_etime("05:07") == 307, "tempo de processo (ps etime)")

---------------------------------------------------------------
section("Sistema real: " .. O.name)
local h1, h2 = O.random_hex(6), O.random_hex(6)
ok(#h1 == 12 and h1 ~= h2 and h1:match("^%x+$"), "código aleatório", h1 .. " " .. h2)
ok(type(O.interfaces()) == "table", "interfaces de rede", vim.inspect(O.lan_ip()))

-- abre uma porta e confere se o leitor do sistema a encontra
local srv = uv.new_tcp()
srv:bind("127.0.0.1", 0)
srv:listen(8, function() end)
local port = srv:getsockname().port
local found, list
O.listening_ports(function(l)
  list = l
  for _, e in ipairs(l) do
    if e.port == port and e.proto == "tcp" then
      found = e
    end
  end
end)
wait(function()
  return list ~= nil
end)
ok(
  found ~= nil and found.exp == "local",
  ("portas abertas: acha a porta %d"):format(port),
  found and vim.inspect(found) or (#(list or {}) .. " portas lidas")
)
srv:close()

local ages
O.process_ages({ uv.os_getpid() }, function(a)
  ages = a
end)
wait(function()
  return ages ~= nil
end, 30000)
ok(ages and type(ages[uv.os_getpid()]) == "number", "idade do processo", vim.inspect(ages))

local sh_out
O.run("echo ola", function(good, out)
  sh_out = good and vim.trim(out) or "erro"
end)
wait(function()
  return sh_out ~= nil
end)
ok(sh_out == "ola", "shell local (" .. O.shell("")[1] .. ")", sh_out)

local script = O.is_win and "Write-Output ola-script" or "echo ola-script"
local res = vim.system(O.script_cmd(script, false), { text = true }):wait(60000)
ok(
  vim.trim(res.stdout or "") == "ola-script",
  "script local (" .. O.script_cmd(script, false)[1] .. ")",
  (res.stdout or "") .. (res.stderr or "")
)

local ssh_state
Sistema.ssh_server_status(function(s)
  ssh_state = s
end)
wait(function()
  return ssh_state ~= nil
end)
ok(ssh_state and type(ssh_state.on) == "boolean", "status do SSH deste PC", vim.inspect(ssh_state))
local en = Sistema.ssh_enable_script("ssh-ed25519 AAAA teste@x", "ana", "192.168.0.10")
local fw = O.firewall_allow_lan(5173)
ok(type(en) == "string" and #en > 50 and (fw == nil or type(fw) == "string"), "scripts de SSH/firewall deste sistema")

---------------------------------------------------------------
section("Arquivos repetidos viram hardlink (Mason: eslint/css/json/html-lsp)")
do
  local R = require("custom.base.arquivos_repetidos")
  local d = tmp .. "/repetidos"
  local ref, outra = d .. "/ref", d .. "/outra"
  for _, p in ipairs({ ref .. "/sub", outra .. "/sub" }) do
    vim.fn.mkdir(p, "p")
  end
  local grande = ("x"):rep(3 * 1024 * 1024 + 7) -- maior que um pedaço da comparação
  local function put(path, text)
    local f = assert(io.open(path, "wb"))
    f:write(text)
    f:close()
  end
  for _, base in ipairs({ ref, outra }) do
    put(base .. "/igual.js", "module.exports = 1\n")
    put(base .. "/sub/grande.bin", grande)
  end
  put(ref .. "/diferente.js", "a")
  put(outra .. "/diferente.js", "b")
  put(ref .. "/so-na-ref.js", "x")
  put(outra .. "/so-aqui.js", "y")
  put(ref .. "/fim-diferente.bin", grande .. "1")
  put(outra .. "/fim-diferente.bin", grande .. "2")
  local files, bytes = R.run({ ref, outra, d .. "/nao-existe" })
  local function ino(p)
    return vim.uv.fs_stat(p).ino
  end
  ok(files == 2 and bytes == #grande + 19, "junta só os iguais (2 arquivos)", files .. " / " .. bytes)
  ok(
    ino(ref .. "/igual.js") == ino(outra .. "/igual.js")
      and ino(ref .. "/sub/grande.bin") == ino(outra .. "/sub/grande.bin"),
    "os iguais viram o mesmo arquivo no disco"
  )
  ok(
    ino(ref .. "/diferente.js") ~= ino(outra .. "/diferente.js")
      and ino(ref .. "/fim-diferente.bin") ~= ino(outra .. "/fim-diferente.bin"),
    "conteúdo diferente (mesmo tamanho) fica separado"
  )
  ok(
    io.open(outra .. "/sub/grande.bin", "rb"):read("*a") == grande
      and io.open(outra .. "/so-aqui.js", "rb"):read("*a") == "y",
    "nenhum conteúdo muda"
  )
  ok(#vim.fn.glob(d .. "/**/*.repetido-tmp", false, true) == 0, "não sobra arquivo temporário")
  ok(select(1, R.run({ ref, outra })) == 0, "rodar de novo não faz nada")
  -- o mesmo pelo processo separado que o Mason dispara
  put(outra .. "/novo.js", "z")
  put(ref .. "/novo.js", "z")
  local res = vim
    .system({ vim.v.progpath, "-l", root .. "/lua/custom/base/arquivos_repetidos.lua", ref, outra }, { text = true })
    :wait()
  ok(
    res.code == 0 and res.stdout:find("arquivos=1 bytes=1", 1, true),
    "nvim -l arquivos_repetidos.lua ref pasta (o que roda depois do Mason)",
    res.stdout .. res.stderr
  )
  ok(
    vim.tbl_contains(R.mason_groups[1], "css-lsp") and #R.mason_groups[1] == 4,
    "grupo do Mason: eslint, css, json e html-lsp"
  )
end

section("Rede local, portas e processos: diz a verdade em qualquer PC")
H.caso("rede e portas", function()
  local uv = vim.uv
  local function with_net(ifs, fn)
    local out = {}
    for name, a in pairs(ifs) do
      out[name] = { { family = "inet", ip = a[1], netmask = a[2] or "255.255.255.0", internal = false } }
    end
    return H.with(uv, {
      interface_addresses = function()
        return out
      end,
    }, fn)
  end
  with_net(
    {
      CloudflareWARP = { "172.16.0.2" },
      nordlynx = { "10.5.0.2" },
      podman0 = { "10.88.0.1" },
      wlan0 = { "192.168.0.7" },
    },
    function()
      ok(O.lan_ip() == "192.168.0.7", "WARP, NordVPN e Podman ligados: usa o IP do Wi-Fi", O.lan_ip())
    end
  )
  with_net({ tailscale0 = { "100.64.1.2" }, podman0 = { "10.88.0.1" } }, function()
    local ip, name, vpn = O.lan_ip()
    ok(
      ip == "100.64.1.2" and name == "tailscale0" and vpn == true,
      "só o Tailscale: o IP dele, dito como VPN",
      vim.inspect({ ip, name, vpn })
    )
  end)
  if O.lan_range then
    with_net({ eth0 = { "10.20.37.9", "255.255.248.0" } }, function()
      ok(
        O.lan_range("10.20.37.9") == "10.20.32.0/21",
        "firewall: a faixa de verdade da rede",
        O.lan_range("10.20.37.9")
      )
    end)
    with_net({ eth0 = { "200.10.20.30", "255.255.0.0" } }, function()
      ok(O.lan_range("200.10.20.30") == "200.10.20.0/24", "IP público: não abre para a faixa inteira")
    end)
  else
    ok(false, "firewall: a faixa de verdade da rede")
  end
  local both = O.parse_ss(
    'tcp LISTEN 0 5 0.0.0.0:80 0.0.0.0:* users:(("a",pid=8080,fd=3))\ntcp LISTEN 0 5 0.0.0.0:808 0.0.0.0:* users:(("b",pid=0,fd=3))\ntcp LISTEN 0 5 0.0.0.0:8080 0.0.0.0:* users:(("b",pid=80,fd=3))'
  )
  ok(#both == 3, "80 (PID 8080) e 8080 (PID 80) são duas portas", #both)
  if not O.is_win then
    local path, list, err = vim.env.PATH, nil, nil
    vim.env.PATH = H.fake_bin({})
    pcall(O.listening_ports, function(l, e)
      list, err = l, e
    end)
    wait(function()
      return list ~= nil
    end, 5000)
    vim.env.PATH = path
    ok(err and err:find("falta o programa"), "sem o ss: avisa que não deu para verificar", vim.inspect({ list, err }))
    local cmds = {}
    H.with(vim, {
      system = function(cmd)
        cmds[#cmds + 1] = table.concat(cmd, " ")
      end,
    }, function()
      O.process_ages({ 1 }, function() end)
      O.process_names({ 1 }, function() end)
    end)
    ok(
      not table.concat(cmds, "\n"):find("=,", 1, true),
      "ps: uma coluna por -o (no macOS a vírgula vira título)",
      table.concat(cmds, "\n")
    )
    local ages
    O.process_ages({ uv.os_getpid() }, function(a)
      ages = a
    end)
    wait(function()
      return ages ~= nil
    end, 5000)
    ok(ages and ages[uv.os_getpid()], "idade de um processo")
    if uv.getuid() ~= 0 then
      local good, why = (O.terminate or function() end)(1)
      ok(good == false and why:find("permiss"), "encerrar processo de outro usuário: diz que não conseguiu", why)
    end
  end
end)

section("Base: disco cheio não estraga arquivo")
H.caso("gravar", function()
  local Segura = require("custom.base.acao_segura")
  local file, link = tmp .. "/gravar-teste", tmp .. "/gravar-link"
  vim.fn.writefile({ "antigo" }, file)
  uv.fs_symlink(file, link)
  local good, err
  H.with(uv, {
    fs_write = function()
      return 3 -- só parte coube
    end,
  }, function()
    good, err = Segura.gravar(file, "novo\n")
  end)
  ok(not good and vim.fn.readfile(file)[1] == "antigo", "disco cheio: o arquivo de antes continua", err)
  ok(#vim.fn.glob(file .. ".*", true, true) == 0, "não deixa arquivo temporário")
  ok(Segura.gravar(link, "novo\n") and vim.fn.readfile(file)[1] == "novo", "link simbólico: grava no arquivo de verdade")
  ok(uv.fs_lstat(link).type == "link", "e o link continua sendo link")
end)

section("Base: encerrar processo não atinge o Neovim, a sessão nem outro programa")
if O.is_linux then
  local good, why = O.terminate(uv.os_getpid(), "nvim")
  ok(good == false and why:find("este Neovim"), "o próprio Neovim: recusa", why)
  local p = vim.system({ "sleep", "30" })
  wait(function()
    return vim.fn.readfile("/proc/" .. p.pid .. "/comm")[1] == "sleep"
  end, 2000)
  good, why = O.terminate(p.pid, "node")
  ok(good == false and why:find("outro programa") and uv.kill(p.pid, 0) == 0, "o número mudou de dono: recusa", why)
  local bin = tmp .. "/sessao"
  vim.fn.mkdir(bin, "p")
  uv.fs_symlink(vim.fn.exepath("sleep"), bin .. "/gnome-shell")
  local g = vim.system({ bin .. "/gnome-shell", "30" })
  wait(function()
    return vim.fn.readfile("/proc/" .. g.pid .. "/comm")[1] == "gnome-shell"
  end, 2000)
  good, why = O.terminate(g.pid, "gnome-shell")
  ok(good == false and why:find("sessão") and uv.kill(g.pid, 0) == 0, "programa da sessão gráfica: recusa", why)
  g:kill(9)
  ok(O.terminate(p.pid, "sleep") == true, "o programa certo: encerra")
end
