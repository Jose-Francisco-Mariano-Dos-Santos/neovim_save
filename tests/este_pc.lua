-- SSH deste PC: chave recebida e tela de chaves autorizadas
local H = ...
local ok, section, wait, tmp, root, O, uv = H.ok, H.section, H.wait, H.tmp, H.root, H.O, vim.uv
local Sistema = require("custom.servidores.este_pc.servidor_ssh")
---------------------------------------------------------------
section("Chave SSH: conferida antes de gravar")
-- chave ed25519 de teste (32 bytes 0x01..0x20)
local blob = "\0\0\0\11ssh-ed25519\0\0\0\32"
for i = 1, 32 do
  blob = blob .. string.char(i)
end
local b64 = vim.base64.encode(blob)
local good = "ssh-ed25519 " .. b64 .. " u0_a1@localhost"
local k = Sistema.parse_pubkey(good)
local expect_fp = "SHA256:" .. vim.base64.encode(vim.text.hexdecode(vim.fn.sha256(blob))):gsub("=+$", "")
ok(
  k and k.line == good and k.comment == "u0_a1@localhost" and k.fingerprint == expect_fp,
  "chave válida",
  vim.inspect(k)
)
local wrapped = Sistema.parse_pubkey("ssh-ed25519 " .. b64:sub(1, 30) .. "\n" .. b64:sub(31) .. " u0_a1@localhost\n")
ok(wrapped and wrapped.line == good, "chave quebrada em duas linhas (colagem) é juntada")
local typo = good:gsub("C", "#", 1)
ok(Sistema.parse_pubkey(typo) == nil, "caractere trocado (C → #) é recusado")
ok(Sistema.parse_pubkey("ssh-ed25519 " .. b64:sub(1, -6) .. " x") == nil, "chave cortada é recusada")
ok(Sistema.parse_pubkey("-----BEGIN OPENSSH PRIVATE KEY-----\nabc") == nil, "chave privada é recusada")
local other = "ssh-rsa " .. vim.base64.encode("\0\0\0\7ssh-rsa\0\0\0\1\3\0\0\0\1\5") .. " ana@pc"
local old_same = "ssh-ed25519 " .. vim.base64.encode(blob:sub(1, -2) .. "\255") .. " u0_a1@localhost"
local lines, removed, present = Sistema.authorized_keys_update({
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
local again, removed2, present2 = Sistema.authorized_keys_update(lines, k)
ok(vim.deep_equal(again, lines) and #removed2 == 0 and present2, "chave já autorizada não é duplicada")
---------------------------------------------------------------
section("Chaves SSH autorizadas")
do
  local CH = require("custom.servidores.este_pc.chaves_ssh")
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
section("Cenários: chave do outro aparelho")
local ESC, user = H.ESC, H.user
local EstePC = require("custom.servidores.este_pc")
local Receber = require("custom.servidores.este_pc.receber_chave")
do
  -- colar uma chave quebrada: explica e pergunta de novo; colar a boa: confirma
  local got
  local r = user({ "Colar", good:gsub("C", "#", 1), good, 1 }, function()
    EstePC.ask_key(function(key)
      got = key
    end)
  end)
  ok(
    r.said("Chave recusada") and got and got.fingerprint == expect_fp and r.prompts[3]:find("✗"),
    "colar chave quebrada: explica e pergunta de novo (com o motivo no título)",
    r.all() .. " · " .. vim.inspect(r.prompts)
  )
  r = user({ "Colar", ESC }, function()
    EstePC.ask_key(function()
      got = "chamou"
    end)
  end)
  ok(got ~= "chamou", "Esc ao colar: cancela")
end

-- receber por curl (servidor HTTP de verdade na rede local)
if O.lan_ip() and vim.fn.executable("curl") == 1 then
  local keyfile = tmp .. "/id_teste.pub"
  vim.fn.writefile({ good }, keyfile)
  local badfile = tmp .. "/quebrada.pub"
  vim.fn.writefile({ typo }, badfile)
  local got
  local r = user({ 1 }, function(rr)
    Receber.receive_key(function(key)
      got = key
    end)
    -- a URL aparece na janela
    local url
    for _, l in ipairs(vim.api.nvim_buf_get_lines(0, 0, -1, false)) do
      url = url or l:match("(http://%S+)")
    end
    -- assíncrono: o servidor HTTP é deste mesmo Neovim e precisa do loop livre para responder
    local function curl(args)
      local out
      vim.system(vim.list_extend({ "curl", "-s", "-w", "\n%{http_code}" }, args), { text = true }, function(res)
        out = res.stdout or ""
      end)
      wait(function()
        return out ~= nil
      end, 10000)
      return out
    end
    local wrong = url and curl({ "-T", keyfile, (url:gsub("/%x+$", "/errado")) })
    local get = url and curl({ url })
    local bad = url and curl({ "-T", badfile, url })
    wait(function()
      return rr.said("Chave recusada")
    end, 5000)
    local fine = url and curl({ "-T", keyfile, url })
    wait(function()
      return got ~= nil
    end, 5000)
    ok(url ~= nil, "janela mostra o comando curl com o endereço", url)
    ok(
      wrong and wrong:find("não encontrado") and wrong:find("404$") and get and get:find("404$"),
      "código errado ou GET: 404 não encontrado",
      (wrong or "") .. " · " .. (get or "")
    )
    ok(bad and bad:find("400$") and bad:find("recusada"), "chave quebrada: o curl diz por quê (400)", bad)
    ok(fine and fine:find("200$") and got and got.fingerprint == expect_fp, "chave boa: recebida e confirmada", fine)
  end)
  ok(r.said("Chave recusada"), "PC também avisa da chave quebrada", r.all())
else
  io.stdout:write("  (receber chave pulado: sem IP de rede local ou sem curl)\n")
end

if not O.is_win and vim.fn.executable("bash") == 1 then
  local script = Sistema.ssh_enable_script(good, "ana", "192.168.0.10")
  local r = vim.system({ "bash", "-n" }, { stdin = script }):wait()
  ok(r.code == 0, "script de ligar o SSH sem erro de sintaxe (bash -n)", r.stderr)
  r = vim.system({ "bash", "-n" }, { stdin = (Sistema.ssh_disable_script()) }):wait()
  ok(r.code == 0, "script de desligar o SSH sem erro de sintaxe (bash -n)", r.stderr)
end

-- ponte TLS (SSH de outra rede pelo tls@ do pinggy): openssl s_client → ponte → "sshd" falso
if not O.is_win and vim.fn.executable("python3") == 1 and vim.fn.executable("openssl") == 1 then
  local fake = uv.new_tcp()
  fake:bind("127.0.0.1", 0)
  fake:listen(4, function()
    local c = uv.new_tcp()
    fake:accept(c)
    c:write("SSH-2.0-falso\r\n", function()
      c:close()
    end)
  end)
  local fport = fake:getsockname().port
  local bport, bridge
  require("custom.servidores.este_pc.ponte_tls").start(function(p, b)
    bport, bridge = p or false, b
  end, fport)
  wait(function()
    return bport ~= nil
  end, 15000)
  local out = bport
      and vim
        .system({ "openssl", "s_client", "-quiet", "-connect", "127.0.0.1:" .. bport }, { text = true, stdin = "" })
        :wait(10000).stdout
    or tostring(bridge)
  ok(
    (out or ""):find("SSH-2.0-falso", 1, true),
    "ponte TLS: decifra o TLS e entrega ao sshd (sem isso: write:errno=104)",
    out
  )
  pcall(function()
    bridge:kill(15)
  end)
  fake:close()
end

H.section("Acesso de outra rede: serviço oculto Tor (.onion)")
local Onion = require("custom.servidores.este_pc.acesso_onion")
local rc = Onion.torrc("/estado/acesso_onion", 2222)
H.ok(rc:find("HiddenServiceDir /estado/acesso_onion/hs", 1, true) ~= nil, "torrc aponta a pasta do serviço oculto")
H.ok(rc:find("HiddenServicePort 22 127.0.0.1:2222", 1, true) ~= nil, "torrc liga a 22 do .onion ao sshd local")
H.ok(rc:find("SocksPort 0", 1, true) ~= nil, "SocksPort 0: não briga com o Tor do sistema (só serve o .onion)")
H.ok(Onion.ssh_command("eu", "abc.onion") == "torsocks ssh eu@abc.onion", "comando do outro lado usa torsocks")
H.ok(Onion.read_hostname() == nil or type(Onion.read_hostname()) == "string", "read_hostname não quebra sem arquivo")
H.ok(
  Onion.torrc("/x", 2222):find("Log notice stdout", 1, true) ~= nil,
  "torrc loga o progresso (para esperar o Tor ficar pronto)"
)
H.ok(
  Onion.bootstrap_percent("... Bootstrapped 45% (requesting_descriptors): ...") == 45,
  "lê a porcentagem do Bootstrapped"
)
H.ok(Onion.bootstrap_percent("linha sem progresso") == nil, "linha sem Bootstrapped → nil")
H.ok(
  Onion.ssh_command_browser("eu", "abc.onion"):find("9150", 1, true) ~= nil,
  "comando do Tor Browser usa a porta 9150"
)
H.ok(
  Onion.ssh_command_browser("eu", "abc.onion"):find("%%h %%p") ~= nil,
  "ProxyCommand mantém %h %p para o ssh substituir"
)

H.section("Acesso de outra rede: menu ordenado por bloqueio que atravessa")
local Remoto = require("custom.servidores.este_pc.acesso_remoto")
local methods
Remoto.methods(function(m)
  methods = m
end)
H.wait(function()
  return methods ~= nil
end, 4000)
H.ok(methods and #methods == 4, "4 métodos (Tailscale, 443, .onion, chisel)", methods and #methods)
local ids = vim.tbl_map(function(x)
  return x.id
end, methods or {})
H.ok(
  vim.deep_equal(ids, { "tailscale", "pinggy", "onion", "chisel" }),
  "ordem: do que passa em mais rede ao que fura mais",
  vim.inspect(ids)
)
for _, m in ipairs(methods or {}) do
  H.ok(type(m.label) == "string" and type(m.hint) == "string", m.id .. ": tem rótulo e dica")
end
local help = Remoto.help_text()
local blob = table.concat(help, "\n")
H.ok(
  blob:find("Tailscale", 1, true) and blob:find("onion", 1, true) and blob:find("obfs4", 1, true),
  "a ajuda explica como furar o bloqueio (Tailscale, .onion, pontes)"
)

H.section("Acesso de outra rede: chisel fica registrado, com prazo e a porta certa do sshd")
do
  local Chisel = require("custom.rede.chisel")
  local Reg = require("custom.servidores.seguranca.acessos_abertos")
  local Ui = require("custom.base.avisos_e_perguntas")
  local saved = {
    server = Chisel.server,
    ensure = Chisel.ensure,
    reverse = Chisel.client_reverse,
    stop = Chisel.stop,
    input_port = Ui.input_port,
    sshd_port = Remoto.sshd_port,
    item = Reg.items["ssh-remoto"],
    reg = vim.fn.getreg("+"),
  }
  local got, stopped, on_stop = {}, nil, nil
  Chisel.server = function()
    return "https://vps.exemplo.com:8080"
  end
  Chisel.ensure = function(cb)
    cb()
  end
  Chisel.client_reverse = function(server, rp, lp, cb, stop_cb)
    got = { server = server, rp = rp, lp = lp }
    on_stop = stop_cb
    cb()
  end
  Chisel.stop = function(_, rp, lp)
    stopped = { rp = rp, lp = lp }
  end
  Ui.input_port = function(_, _, cb)
    cb(2222)
  end
  Remoto.sshd_port = function(cb)
    cb(2200) -- sshd fora da 22
  end
  Reg.items["ssh-remoto"] = nil

  local good, err = pcall(Remoto.chisel)
  H.ok(good, "abre sem erro", err)
  local e = Reg.items["ssh-remoto"]
  H.ok(got.lp == 2200 and got.rp == 2222, "túnel aponta para a porta do sshd (não a 22 fixa)", vim.inspect(got))
  H.ok(e ~= nil and e.audience == "internet", "aparece em <leader>kz como os outros caminhos")
  H.ok(e and e.ttl == Remoto.TTL and Remoto.TTL > 0, "tem prazo", e and e.ttl)
  H.ok(
    e and e.url:match("^ssh %-p 2222 .+@vps%.exemplo%.com$") ~= nil,
    "comando do outro computador: porta e host da VPS",
    e and e.url
  )
  H.ok(Remoto.chisel_command("http://1.2.3.4", 2222):match("@1%.2%.3%.4$") ~= nil, "URL sem porta: host inteiro")
  -- o túnel caiu sozinho: sai da lista (senão "já há um acesso aberto" para sempre)
  H.ok(type(on_stop) == "function", "avisa quando o túnel cai sozinho")
  if on_stop then
    on_stop(1)
  end
  H.ok(Reg.items["ssh-remoto"] == nil, "túnel caído sai do <leader>kz")
  H.ok(stopped and stopped.rp == 2222 and stopped.lp == 2200, "fechar derruba o mesmo túnel", vim.inspect(stopped))

  Chisel.server, Chisel.ensure, Chisel.client_reverse, Chisel.stop =
    saved.server, saved.ensure, saved.reverse, saved.stop
  Ui.input_port, Remoto.sshd_port = saved.input_port, saved.sshd_port
  Reg.items["ssh-remoto"] = saved.item
  pcall(vim.fn.setreg, "+", saved.reg)
end

H.section("Acesso de outra rede: porta do sshd (link 443 e .onion usam a mesma)")
do
  local Sis = require("custom.servidores.este_pc.servidor_ssh")
  H.ok(
    Sis.parse_sshd_port("#Port 22\nPort 2222\nPort 9\n") == 2222,
    "sshd_config: 1ª linha Port vale; comentário não"
  )
  H.ok(Sis.parse_sshd_port("  port 2200\r\n") == 2200, "aceita minúsculas, espaço e CRLF")
  H.ok(Sis.parse_sshd_port("PermitRootLogin no\n") == nil, "sem Port → nil (padrão 22)")
  -- sem root o sistema não mostra o dono do processo: vale o Port do sshd_config
  local saved_lp, saved_cp = H.O.listening_ports, Sis.sshd_config_port
  H.O.listening_ports = function(cb)
    cb({ { proto = "tcp", port = 2200 } })
  end
  Sis.sshd_config_port = function()
    return 2200
  end
  local p
  Remoto.sshd_port(function(x)
    p = x
  end)
  H.ok(p == 2200, "sshd sem dono visível: usa o Port do sshd_config", p)
  Sis.sshd_config_port = function() end
  Remoto.sshd_port(function(x)
    p = x
  end)
  H.ok(p == 22, "sem Port configurado: 22", p)
  -- o link 443 tem de entregar a mesma porta à ponte TLS
  local Ponte = require("custom.servidores.este_pc.ponte_tls")
  local saved_start, saved_sp, got_port = Ponte.start, Remoto.sshd_port, nil
  Ponte.start = function(_, port)
    got_port = port
  end
  Remoto.sshd_port = function(cb)
    cb(2200)
  end
  local good, err = pcall(Remoto.pinggy)
  H.ok(good and got_port == 2200, "link 443: a ponte TLS aponta para a porta do sshd (não a 22 fixa)", err or got_port)
  Ponte.start, Remoto.sshd_port = saved_start, saved_sp
  H.O.listening_ports, Sis.sshd_config_port = saved_lp, saved_cp
end

H.section("Autorizar e endurecer: nada grava antes da prévia, a senha para de valer de verdade")
-- pasta pessoal de mentira: o ~/.ssh de verdade nunca é tocado
local function with_home(fn)
  local home, real = H.tmp .. "/casa-" .. uv.hrtime(), vim.env.HOME
  vim.fn.mkdir(home .. "/.ssh", "p")
  vim.env.HOME = home
  local fine, err = pcall(function()
    assert(vim.fn.expand("~") == home, "a pasta pessoal não foi trocada")
    fn(home, home .. "/.ssh/authorized_keys")
  end)
  vim.env.HOME = real
  if not fine then
    error(err, 0)
  end
end

--- roda o script de ligar/endurecer com /etc/ssh numa pasta e sudo/sshd/systemctl de mentira
--- opts: { sshd = "exit 1" (recusa), ativo = false } → código, saída, pasta, chamadas do systemctl
local function run_enable(home, script, opts)
  local etc = home .. "/etc"
  vim.fn.mkdir(etc .. "/ssh/sshd_config.d", "p")
  vim.fn.writefile({ "Include /etc/ssh/sshd_config.d/*.conf" }, etc .. "/ssh/sshd_config")
  local bin = H.fake_bin({
    sudo = 'exec env "$@"',
    sshd = opts.sshd or "exit 0",
    ufw = "exit 0",
    ["apt-get"] = "exit 0",
    systemctl = ([[echo "$*" >> '%s/systemctl'
case "$1" in is-active) %s ;; esac; exit 0]]):format(
      home,
      opts.ativo == false and "echo inactive; exit 3" or "echo active; exit 0"
    ),
  })
  script = script:gsub("/etc/ssh", etc .. "/ssh"):gsub("/etc/ufw", etc .. "/ufw"):gsub("/run/sshd", home .. "/run")
  local r = vim
    .system({ "bash", "-c", script }, { text = true, env = { HOME = home, PATH = bin .. ":" .. vim.env.PATH } })
    :wait(20000)
  local log = home .. "/systemctl"
  local calls = vim.fn.filereadable(log) == 1 and table.concat(vim.fn.readfile(log), "\n") or ""
  return r.code, (r.stdout or "") .. (r.stderr or ""), etc .. "/ssh/sshd_config.d/00-endurecer.conf", calls
end

--- <leader>kh com o SSH ligado/desligado → scripts que apareceram na prévia (nada roda)
local function kh(ligado, answers)
  local shown = {}
  local r
  H.with(require("custom.servidores.seguranca.procurar_portas_abertas"), {
    scan = function(cb)
      cb({ ssh = { on = ligado, password = true }, ports = {}, containers = {} })
    end,
  }, function()
    H.with(require("custom.servidores.executar_com_previa"), {
      explain = function() end,
      confirm_run = function(_, _, script)
        shown[#shown + 1] = script
      end,
    }, function()
      r = user(answers, EstePC.local_ssh)
    end)
  end)
  return shown, r
end

if O.is_linux and vim.fn.executable("ssh-keygen") == 1 then
  H.caso("endurecer com o SSH já ligado", function()
    with_home(function(home, ak)
      vim.fn.writefile({ good }, ak)
      local code, out, conf, calls =
        run_enable(home, (Sistema.ssh_enable_script("", "ana", "1.2.3.4", { ligado = true })), {})
      H.ok(
        code == 0 and calls:find("reload", 1, true) and vim.fn.filereadable(conf) == 1,
        "SSH já ligado: o serviço relê a regra (sem isso a senha continuava valendo)",
        out .. calls
      )
    end)
  end)
  H.caso("endurecer sem chave", function()
    with_home(function(home, ak)
      vim.fn.writefile({ "# só um comentário", typo }, ak)
      local code, out, conf, calls =
        run_enable(home, (Sistema.ssh_enable_script("", "ana", "1.2.3.4", { ligado = true })), {})
      H.ok(
        code ~= 0 and vim.fn.filereadable(conf) == 0 and calls == "" and out:find("Nenhuma chave"),
        "nenhuma chave válida autorizada: para antes de desligar a senha",
        out .. calls
      )
    end)
  end)
  H.caso("sshd recusa", function()
    with_home(function(home, ak)
      vim.fn.writefile({ good }, ak)
      local dir = home .. "/etc/ssh/sshd_config.d"
      vim.fn.mkdir(dir, "p")
      vim.fn.writefile({ "# a de antes" }, dir .. "/00-endurecer.conf")
      local code, out, conf, calls =
        run_enable(home, (Sistema.ssh_enable_script("", "ana", "1.2.3.4", { ligado = true })), { sshd = "exit 1" })
      H.ok(
        code ~= 0 and vim.deep_equal(vim.fn.readfile(conf), { "# a de antes" }) and not calls:find("reload"),
        "sshd recusa a configuração: volta a de antes e não recarrega",
        out .. calls
      )
    end)
  end)
  H.caso("chave no script", function()
    with_home(function(home, ak)
      -- última linha sem \n, a mesma chave com restrição, e uma antiga do mesmo aparelho
      local f = assert(io.open(ak, "w"))
      f:write(old_same .. "\n" .. 'from="10.0.0.0/8" ' .. good)
      f:close()
      local code, out = run_enable(
        home,
        (Sistema.ssh_enable_script(good, "ana", "1.2.3.4", { ligado = true, remover = { old_same } })),
        {}
      )
      H.ok(
        code == 0
          and vim.deep_equal(vim.fn.readfile(ak), { 'from="10.0.0.0/8" ' .. good })
          and vim.fn.readfile(ak .. ".bak-nvim")[1] == old_same,
        "o script tira a antiga (com cópia) e não repete a chave que já está com restrição",
        out .. table.concat(vim.fn.readfile(ak), "\n")
      )
    end)
  end)
end

if not O.is_win then
  H.caso("cancelar a prévia", function()
    with_home(function(_, ak)
      vim.fn.writefile({ other }, ak)
      local shown = kh(false, { "Colar", good, 1, "1 hora" })
      H.ok(
        #shown == 1 and shown[1]:find(good, 1, true) and vim.deep_equal(vim.fn.readfile(ak), { other }),
        "ligar o SSH: a chave aparece na prévia e só entra se ela rodar",
        vim.inspect(vim.fn.readfile(ak))
      )
      shown = kh(true, { "Endurecer", "Colar", good, 1 })
      H.ok(
        #shown == 1 and shown[1]:find(good, 1, true) and vim.deep_equal(vim.fn.readfile(ak), { other }),
        "endurecer: idem",
        vim.inspect(vim.fn.readfile(ak))
      )
    end)
  end)
  H.caso("segundo aparelho com o mesmo nome", function()
    with_home(function(_, ak)
      local function autorizar(answer)
        vim.fn.writefile({ old_same }, ak)
        local _, r = kh(true, { "Autorizar", "Colar", good, 1, answer })
        return vim.fn.readfile(ak), r
      end
      local now, r = autorizar("outro aparelho")
      H.ok(
        vim.deep_equal(now, { old_same, good }) and (r.prompts[5] or ""):find("u0_a1@localhost", 1, true),
        "outro aparelho com o mesmo nome de chave: os dois continuam entrando",
        vim.inspect(now)
      )
      now = autorizar("mesmo aparelho")
      H.ok(
        vim.deep_equal(now, { good }) and vim.deep_equal(vim.fn.readfile(ak .. ".bak-nvim"), { old_same }),
        "chave nova do mesmo aparelho: a antiga sai (com cópia)",
        vim.inspect(now)
      )
      now = autorizar(ESC)
      H.ok(vim.deep_equal(now, { old_same }), "Esc na pergunta: nada muda", vim.inspect(now))
    end)
  end)
end
