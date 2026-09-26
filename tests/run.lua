-- Testes da config (sem plugins): nvim --headless -u NONE -l tests/run.lua
-- Rodam no CI em Linux, macOS e Windows (.github/workflows/portabilidade.yml)
-- usando o sistema de verdade de cada máquina (portas, shell, curl...).
local root = vim.fs.dirname(vim.fs.dirname(vim.fs.normalize(debug.getinfo(1, "S").source:sub(2))))
vim.opt.rtp:prepend(root)
local uv = vim.uv
local O = require("custom.os")

local pass, fail = 0, 0
local function ok(cond, name, detail)
  if cond then
    pass = pass + 1
    io.stdout:write("  ok    " .. name .. "\n")
  else
    fail = fail + 1
    io.stdout:write("  FALHA " .. name .. (detail and (" — " .. tostring(detail)) or "") .. "\n")
  end
end
local function section(name)
  io.stdout:write("\n== " .. name .. "\n")
end
local function wait(fn, ms)
  return vim.wait(ms or 15000, fn, 20)
end
local tmp = vim.fs.normalize(vim.fn.tempname())
vim.fn.mkdir(tmp, "p")

io.stdout:write(("Sistema: %s · Neovim %s\n"):format(O.name, tostring(vim.version())))

---------------------------------------------------------------
section("Todos os módulos carregam")
for _, f in ipairs(vim.fn.glob(root .. "/lua/custom/*.lua", false, true)) do
  local m = "custom." .. vim.fn.fnamemodify(f, ":t:r")
  local good, err = pcall(require, m)
  ok(good, m, err)
end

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
O.ssh_server_status(function(s)
  ssh_state = s
end)
wait(function()
  return ssh_state ~= nil
end)
ok(ssh_state and type(ssh_state.on) == "boolean", "status do SSH deste PC", vim.inspect(ssh_state))
local en = O.ssh_enable_script("ssh-ed25519 AAAA teste@x", "ana", "192.168.0.10")
local fw = O.firewall_allow_lan(5173)
ok(type(en) == "string" and #en > 50 and (fw == nil or type(fw) == "string"), "scripts de SSH/firewall deste sistema")

---------------------------------------------------------------
section("Chave SSH: conferida antes de gravar")
-- chave ed25519 de teste (32 bytes 0x01..0x20)
local blob = "\0\0\0\11ssh-ed25519\0\0\0\32"
for i = 1, 32 do
  blob = blob .. string.char(i)
end
local b64 = vim.base64.encode(blob)
local good = "ssh-ed25519 " .. b64 .. " u0_a1@localhost"
local k = O.parse_pubkey(good)
local expect_fp = "SHA256:" .. vim.base64.encode(vim.text.hexdecode(vim.fn.sha256(blob))):gsub("=+$", "")
ok(
  k and k.line == good and k.comment == "u0_a1@localhost" and k.fingerprint == expect_fp,
  "chave válida",
  vim.inspect(k)
)
local wrapped = O.parse_pubkey("ssh-ed25519 " .. b64:sub(1, 30) .. "\n" .. b64:sub(31) .. " u0_a1@localhost\n")
ok(wrapped and wrapped.line == good, "chave quebrada em duas linhas (colagem) é juntada")
local typo = good:gsub("C", "#", 1)
ok(O.parse_pubkey(typo) == nil, "caractere trocado (C → #) é recusado")
ok(O.parse_pubkey("ssh-ed25519 " .. b64:sub(1, -6) .. " x") == nil, "chave cortada é recusada")
ok(O.parse_pubkey("-----BEGIN OPENSSH PRIVATE KEY-----\nabc") == nil, "chave privada é recusada")
local other = "ssh-rsa " .. vim.base64.encode("\0\0\0\7ssh-rsa\0\0\0\1\3\0\0\0\1\5") .. " ana@pc"
local old_same = "ssh-ed25519 " .. vim.base64.encode(blob:sub(1, -2) .. "\255") .. " u0_a1@localhost"
local lines, removed, present = O.authorized_keys_update({
  "# minhas chaves",
  typo,
  other,
  old_same,
  "",
}, k)
ok(
  vim.deep_equal(lines, { "# minhas chaves", other, "", good }) and #removed == 2 and not present,
  "authorized_keys: tira a ilegível e a antiga do mesmo aparelho, mantém o resto",
  vim.inspect(lines)
)
local again, removed2, present2 = O.authorized_keys_update(lines, k)
ok(vim.deep_equal(again, lines) and #removed2 == 0 and present2, "chave já autorizada não é duplicada")

---------------------------------------------------------------
section("Compartilhar pasta: só leitura e sem escapar da pasta")
local C = require("custom.compartilhar")
local base = tmp .. "/share"
vim.fn.mkdir(base .. "/pub/sub", "p")
vim.fn.mkdir(base .. "/fora", "p")
vim.fn.mkdir(base .. "/pub/.git", "p")
vim.fn.writefile({ "publico" }, base .. "/pub/a.txt")
vim.fn.writefile({ "sub" }, base .. "/pub/sub/b.txt")
vim.fn.writefile({ "SEGREDO" }, base .. "/pub/.env")
vim.fn.writefile({ "x" }, base .. "/pub/.git/config")
vim.fn.writefile({ "FORA" }, base .. "/fora/segredo.txt")
local links = pcall(uv.fs_symlink, base .. "/fora", base .. "/pub/link_fora", { dir = true })
-- link com nome comum apontando para um oculto DENTRO da pasta
local link_oculto = pcall(uv.fs_symlink, base .. "/pub/.env", base .. "/pub/leia.txt")
local real = uv.fs_realpath(base .. "/pub")
local s = C._serve_dir(real, "127.0.0.1", "abc123", "pub")
local url = "http://127.0.0.1:" .. s.port
local cases = {
  { "/abc123/a.txt", "200" },
  { "/abc123/", "200" },
  { "/abc123/sub/b.txt", "200" },
  { "/abc123", "301" },
  { "/a.txt", "404" },
  { "/errado/a.txt", "404" },
  { "/abc123/.env", "404" },
  { "/abc123/.git/config", "404" },
  { "/abc123/../fora/segredo.txt", "404" },
  { "/abc123/%2e%2e/fora/segredo.txt", "404" },
  { "/abc123/sub/%2E%2E/%2E%2E/fora/segredo.txt", "404" },
  { "/abc123/..%5c..%5cfora%5csegredo.txt", "404" },
  { "/abc123/C:%5cWindows%5cwin.ini", "404" },
}
if links then
  cases[#cases + 1] = { "/abc123/link_fora/segredo.txt", "404" }
end
if link_oculto and uv.fs_realpath(base .. "/pub/leia.txt") then
  cases[#cases + 1] = { "/abc123/leia.txt", "404" }
end
local pending = #cases
for _, c in ipairs(cases) do
  vim.system(
    { "curl", "-s", "--path-as-is", "-o", O.is_win and "NUL" or "/dev/null", "-w", "%{http_code}", url .. c[1] },
    { text = true },
    function(r)
      c.got = r.stdout
      pending = pending - 1
    end
  )
end
wait(function()
  return pending == 0
end, 30000)
for _, c in ipairs(cases) do
  ok(c.got == c[2], ("GET %s → %s"):format(c[1], c[2]), "obtido " .. tostring(c.got))
end
s.close()
ok(C._inside("/a/b", "/a/b/c") and not C._inside("/a/b", "/a/bc"), "contido na pasta (prefixo parecido não passa)")
if not O.is_win then
  -- cloudflared falso: primeiro a mensagem de erro (com api.trycloudflare.com), depois o link
  local fake = tmp .. "/fakebin"
  vim.fn.mkdir(fake, "p")
  vim.fn.writefile({
    "#!/bin/sh",
    'echo "$@" > "$(dirname "$0")/args"',
    [[echo 'ERR failed to request quick Tunnel: Post "https://api.trycloudflare.com/tunnel": EOF' >&2]],
    "sleep 1",
    "echo '|  https://abc-def-ghi.trycloudflare.com  |' >&2",
    "sleep 5",
  }, fake .. "/cloudflared")
  vim.fn.setfperm(fake .. "/cloudflared", "rwxr-xr-x")
  local old_path = vim.env.PATH
  vim.env.PATH = fake .. ":" .. old_path
  local got_url
  local proc = C._quick_tunnel(4321, function(u)
    got_url = u or false
  end, "localhost")
  wait(function()
    return got_url ~= nil
  end, 10000)
  pcall(proc.kill, proc, 15)
  vim.env.PATH = old_path
  local args = table.concat(vim.fn.readfile(fake .. "/args"), " ")
  ok(
    got_url == "https://abc-def-ghi.trycloudflare.com" and args:find("http://localhost:4321", 1, true),
    "link da internet: ignora api.trycloudflare.com das mensagens de erro",
    tostring(got_url) .. " · " .. args
  )
end

---------------------------------------------------------------
section("Templates e deploy (geração)")
local T = require("custom.templates")
vim.fn.input = function()
  return "demo"
end
require("custom.uteis").run_async = function() end
local f = io.open(root .. "/templates/cpp/projeto-cmake.tree")
local created = T.process_structure(f:read("*a"), tmp .. "/tpl")
f:close()
ok(
  created and #created >= 3 and uv.fs_stat(tmp .. "/tpl/demo/CMakeLists.txt"),
  "template de projeto (.tree)",
  created and #created
)
local D = require("custom.deploy")
local files = D.stack_files(
  { server = "vps", proxy = "caddy", email = "", postgres = true, redis = true, cloudflared = false },
  {
    { name = "api", mode = "docker", port = 3000, publish = { mode = "sslip", domain = "api.1-2-3-4.sslip.io" } },
  }
)
ok(
  files["compose.yaml"]:find("postgres:") and files["Caddyfile"]:find("reverse_proxy 127.0.0.1:3000"),
  "stack de containers (compose + Caddy)"
)
vim.fn.mkdir(tmp .. "/site", "p")
vim.fn.writefile({ "<h1>oi</h1>" }, tmp .. "/site/index.html")
ok(D._project_kind(tmp .. "/site") == "static", "site só com index.html é reconhecido (Dockerfile estático)")
-- sem .git/Dockerfile, o projeto é a pasta do index.html aberto, não a pasta onde o Neovim abriu
vim.fn.mkdir(tmp .. "/site/css", "p")
vim.fn.writefile({ "h1{}" }, tmp .. "/site/css/a.css")
vim.cmd.edit(vim.fn.fnameescape(tmp .. "/site/css/a.css"))
ok(
  vim.fs.normalize(D._project_root()) == vim.fs.normalize(tmp .. "/site"),
  "projeto = pasta do index.html",
  D._project_root()
)
vim.cmd("bwipeout!")
ok(D.app_name("/x/Área de Trabalho") == "area-de-trabalho" and D.app_name("/x/Web") == "web", "nome da app sem acento")
ok(
  D.valid_port("8080") == 8080
    and not D.valid_port("abc")
    and not D.valid_port("70000")
    and not D.valid_port("80", 1024),
  "porta validada"
)
local ipf = D.stack_files(
  { server = "s" },
  { { name = "web", mode = "docker", port = 8080, publish = { mode = "ip", public_port = 18081 } } }
)
ok(ipf["compose.yaml"]:find('"0.0.0.0:18081:8080"', 1, true), "publicar por IP:porta mapeia a porta pública")
ok(
  require("custom.servers")
    .ssh_error_hint({ user = "root", host = "1.2.3.4" }, "Permission denied (publickey)")
    :find("PermitRootLogin"),
  "dica quando o servidor recusa root"
)
local us = D._user_script({ root = true }, "deploy")
ok(
  us:find("getent group sudo", 1, true) and us:find('^sudo%(%) { "%$@"; }'),
  "criar usuário como root mantém 'getent group sudo'",
  us
)
local sd = D._systemd_script({ name = "api", port = 3000, exec = "node app.js --port $PORT --x 50%" })
ok(
  sd:find("--port \\$PORT", 1, true) and sd:find("50%%", 1, true),
  "comando systemd chega intacto ($ escapado, % dobrado)",
  sd
)
local apps2 = {
  { name = "api", mode = "docker", port = 3000, publish = { mode = "sslip", domain = "api.1-2-3-4.sslip.io" } },
  { name = "web", mode = "docker", port = 8080, publish = { mode = "ip", public_port = 18081 } },
}
local ds = D.stack_script({ server = "vps", proxy = "caddy", email = "" }, apps2, { build = "api", check = apps2[1] })
ok(
  ds:find("$DC build api", 1, true)
    and ds:find("$DC up -d --remove-orphans $SVCS", 1, true)
    and not ds:find("up -d --remove-orphans --build", 1, true),
  "deploy constrói a app e sobe o stack inteiro (o proxy sobe já no 1º deploy)",
  ds
)
ok(
  ds:find("until no_ar 3000", 1, true) and ds:find("exit 1", 1, true) and ds:find("--resolve 'api.1-2-3-4.sslip.io:80:127.0.0.1'", 1, true),
  "deploy confere se a app e o proxy respondem"
)
ok(
  D.local_port(apps2[2]) == 18081 and D.local_port(apps2[1]) == 3000,
  "porta conferida no servidor (IP:porta = a pública)"
)
ok(
  ds:find('iptables -C INPUT -p tcp --dport "$1" -m conntrack --ctstate NEW -j ACCEPT', 1, true),
  "iptables confere a mesma regra que insere (não duplica)"
)
if vim.fn.executable("bash") == 1 and not O.is_win then
  local sdeploy = D._systemd_script({ name = "api", port = 3000, exec = "npm start" })
    .. "\n"
    .. D.stack_script({ server = "vps", proxy = "nginx", email = "a@b.c" }, apps2, { check = apps2[2] })
  local r = vim.system({ "bash", "-n" }, { stdin = ds .. "\n" .. sdeploy }):wait()
  ok(r.code == 0, "scripts de deploy sem erro de sintaxe (bash -n)", r.stderr)
end
ok(
  D.public_hint(apps2[2], { host = "192.168.0.9" }):find("rede local")
    and D.public_hint(apps2[2], { host = "1.2.3.4" }):find("Security List")
    and D.public_hint(apps2[1], { host = "1.2.3.4" }, 60):find("certificado"),
  "dica quando o endereço público não responde"
)
-- conferência "no ar" deste PC contra um servidor HTTP de verdade (local)
local srv_http = uv.new_tcp()
srv_http:bind("127.0.0.1", 0)
srv_http:listen(8, function()
  local c = uv.new_tcp()
  srv_http:accept(c)
  c:read_start(function(_, data)
    if data then
      c:write("HTTP/1.0 200 OK\r\nContent-Length: 2\r\n\r\nok", function()
        c:close()
      end)
    end
  end)
end)
local hport = srv_http:getsockname().port
local live
D.check_public(
  { name = "web", mode = "docker", port = hport, publish = { mode = "ip", public_port = hport } },
  { host = "127.0.0.1" },
  function(good)
    live = good
  end
)
wait(function()
  return live ~= nil
end, 20000)
srv_http:close()
ok(live == true, "deploy confere deste PC que o endereço público responde", tostring(live))

---------------------------------------------------------------
section("Chaves SSH autorizadas")
do
  local CH = require("custom.chaves")
  local good_line = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIKYli3ADvIELA6NOW2LubNEZlW5U+irqwA4fawWYKTsF u0_a423@localhost"
  local broken = "ssh-ed25519 AAAAC#NzaC1lZDI1NTE5AAAAKYli3ADvIELA6NOW2LubNEZlW5U+irqwA4fawWYKTsF u0_a423@localhost"
  local restricted = 'from="192.168.0.0/16" ' .. good_line
  local es = CH.parse(CH.split(broken .. "\r\n# comentário\n\n" .. restricted .. "\n"))
  ok(
    #es == 4 and es[1].kind == "broken" and es[2].kind == "other" and es[3].kind == "other" and es[4].kind == "key",
    "lê chave, linha quebrada, comentário e linha vazia",
    vim.inspect(vim.tbl_map(function(e)
      return e.kind
    end, es))
  )
  ok(
    es[4].options == 'from="192.168.0.0/16"'
      and es[4].key.fingerprint == "SHA256:uzbDorQhNRU29oE8UkBP3IEyBHlHDlCXIqCv0k2nHzk",
    "chave com restrição: impressão digital igual ao ssh-keygen",
    es[4].key and es[4].key.fingerprint
  )
  local renamed = CH.renamed(es[4], "celular")
  ok(
    renamed:match('^from="192.168.0.0/16" ssh%-ed25519 %S+ celular$') ~= nil,
    "renomear mantém a restrição",
    renamed
  )
  ok(CH.join({}) == "" and CH.join({ "a", "b" }) == "a\nb\n", "arquivo vazio fica vazio; senão termina com \\n")
  -- o script do servidor, rodado aqui num HOME temporário (Linux/macOS)
  if not O.is_win then
    local home = tmp .. "/home-srv"
    vim.fn.mkdir(home .. "/.ssh", "p")
    vim.fn.writefile({ "A", "B" }, home .. "/.ssh/authorized_keys")
    local function run(old, new)
      return vim.system({ "bash", "-c", CH.remote_script(old, new) }, { env = { HOME = home }, text = true }):wait()
    end
    local r1 = run("A\nB\n", "B\n")
    local r2 = run("OUTRO\n", "X\n")
    ok(
      r1.code == 0
        and r2.code == 3
        and vim.deep_equal(vim.fn.readfile(home .. "/.ssh/authorized_keys"), { "B" })
        and vim.deep_equal(vim.fn.readfile(home .. "/.ssh/authorized_keys.bak-nvim"), { "A", "B" }),
      "servidor: grava com cópia; se mudou por fora, não grava",
      (r1.stderr or "") .. (r2.stderr or "")
    )
  end
end

---------------------------------------------------------------
section("C++ e CMake (funções puras)")
local CM = require("custom.cmake")
ok(
  vim.deep_equal(CM.split_args([[a "b c" 'd e' f\ g ""]]), { "a", "b c", "d e", "f g", "" }),
  "argumentos com aspas (debug = shell)",
  vim.inspect(CM.split_args([[a "b c" 'd e' f\ g ""]]))
)
local CPP = require("custom.cpp")
ok(
  CPP.param_shape({ "int a", "const std::string& nome = x" }) == CPP.param_shape({ "int", "const std::string &s" }),
  "mesma assinatura com nomes diferentes"
)
ok(CPP.param_shape({ "int a" }) ~= CPP.param_shape({ "double a" }), "sobrecarga int × double é diferente")

---------------------------------------------------------------
section("Cadastro e remoção de servidores")
local S = require("custom.servers")
local hs = { host = "10.99.1.5", port = 22 }
ok(
  S.ssh_error_hint(hs, "Connection refused"):find("nada escuta")
    and S.ssh_error_hint(hs, "Permission denied (publickey)"):find("chave")
    and not S.ssh_error_hint(hs, "Connection timed out"):find("chave"),
  "mensagem do SSH diz o motivo (fora do ar ≠ falta de chave)"
)
local function ph(t)
  local h, p, u = S.parse_host(t)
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
  S.is_private("192.168.0.9")
    and S.is_private("172.20.1.1")
    and not S.is_private("172.32.0.1")
    and not S.is_private("8.8.8.8"),
  "IP de rede local"
)
ok(S.is_this_pc("127.0.0.1") and not S.is_this_pc("203.0.113.9"), "reconhece este PC")
local saved_file = S.config.file
S.config.file = tmp .. "/servers.json"
S.save({
  servers = { { name = "plok", host = "192.168.0.9:5500", port = 22 }, { name = "vps", host = "1.2.3.4" } },
  deploys = {
    { name = "web", server = "plok", mode = "docker", port = 5500, publish = { mode = "ip", public_port = 5500 } },
    { name = "api", server = "vps", mode = "docker", port = 3000, publish = { mode = "ip", public_port = 8080 } },
    { name = "bot", server = "vps", mode = "systemd", port = 4000, publish = { mode = "ip", public_port = 8080 } },
  },
  tunnels = { { name = "t", server = "plok", ["local"] = 15500, remote = 5500 } },
})
ok(S.server_by_name("plok").host == "192.168.0.9", "cadastro antigo IP:porta é lido só com o IP")
local rs = D.remove_script(S.load().deploys[1], false)
ok(
  rs:find("compose") and rs:find("rm %-sf") and rs:find("ufw delete allow") and not rs:find("rm %-rf"),
  "desligar app docker: container + porta, sem apagar arquivos"
)
local rs2 = D.remove_script(S.load().deploys[3], true)
ok(
  rs2:find("systemctl disable %-%-now") and rs2:find("rm %-rf") and not rs2:find("ufw delete"),
  "desligar app systemd: porta usada por outra app fica aberta"
)
local confirm, notify_fn = vim.fn.confirm, vim.notify
vim.fn.confirm = function()
  return 1
end
vim.notify = function() end
S.remove_server(S.server_by_name("plok"))
local after = S.load()
ok(
  #after.servers == 1 and #after.deploys == 2 and #after.tunnels == 0,
  "remover servidor leva junto as apps e túneis dele",
  vim.inspect(after)
)
S.remove_server({ name = "alias-x", from_ssh_config = true })
ok(vim.deep_equal(S.load().hidden, { "alias-x" }), "host do ~/.ssh/config só é ocultado")
vim.fn.confirm, vim.notify = confirm, notify_fn
S.config.file = saved_file

---------------------------------------------------------------
section("DevCheck")
local DC = require("custom.devcheck")
local st_ok, status = pcall(DC.status)
ok(st_ok and #status > 0, "verificação das ferramentas (" .. DC.os .. ")", status)
for _, os_name in ipairs({ "mac", "windows" }) do
  local saved = DC.os
  DC.os = os_name
  local pm = vim.tbl_filter(function(m)
    return m.os == os_name
  end, DC.managers)[1]
  local all = {}
  for _, g in ipairs(DC.groups) do
    vim.list_extend(all, g.tools)
  end
  local script = DC.install_script_other(all, pm)
  ok(script:find(os_name == "mac" and "brew install" or "winget install"), "script de instalação para " .. os_name)
  DC.os = saved
end

---------------------------------------------------------------
vim.fn.delete(tmp, "rf")
io.stdout:write(("\n%d ok, %d falha(s) · %s\n"):format(pass, fail, O.name))
os.exit(fail > 0 and 1 or 0)
