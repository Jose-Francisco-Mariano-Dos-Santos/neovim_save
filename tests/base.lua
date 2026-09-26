-- Base: módulos carregam e diferenças entre sistemas (lua/custom/base/os.lua)
local H = ...
local ok, section, wait, tmp, root, O, uv = H.ok, H.section, H.wait, H.tmp, H.root, H.O, vim.uv
local Sistema = require("custom.servidores.este_pc.sistema")

---------------------------------------------------------------
section("Todos os módulos carregam")
-- inclui as subpastas: lua/custom/servidores/tuneis.lua → custom.servidores.tuneis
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
local runtime = { ["custom.web.liveserver"] = { port = true, root = true, server = true } }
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
ok(#broken == 0, #files .. " arquivos: toda referência a lua/custom existe", "\n    " .. table.concat(broken, "\n    "))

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
