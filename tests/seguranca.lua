-- Segurança: prazos do que o Neovim abriu (lua/custom/servidores/seguranca/)
local H = ...
local ok, section, wait, user = H.ok, H.section, H.wait, H.user
local Registro = require("custom.servidores.seguranca.acessos_abertos")
section("Cenários: prazo vencido")

local closed = {}
local function item(id, ttl)
  return Registro.register({
    id = id,
    label = "pasta " .. id,
    audience = "rede local",
    risk = "medio",
    started = os.time() - 100,
    ttl = ttl,
    close = function()
      closed[id] = true
    end,
  })
end

-- escolhe "Manter mais 30 min": prazo estende, não fecha
local e = item("a", 10)
local r = user({ "30 min" }, function()
  Registro.ask_expired(e)
end)
ok(
  not closed.a and Registro.items.a and Registro.remaining(e) > 25 * 60,
  "manter mais 30 min: continua aberto e o prazo cresce",
  Registro.remaining(e)
)
ok(
  r.prompts[1]:find("pasta a") and r.prompts[1]:find("Fechar"),
  "pergunta diz o que é e há quanto tempo",
  r.prompts[1]
)

-- ninguém responde: fecha sozinho no tempo
local saved = Registro.config.ask_timeout
Registro.config.ask_timeout = 1
local b = item("b", 10)
local pending_cb
user({}, function(rr)
  H.with(vim.ui, {
    select = function(_, _, cb)
      pending_cb = cb -- a pergunta fica aberta, sem resposta
    end,
  }, function()
    Registro.ask_expired(b)
    wait(function()
      return closed.b
    end, 4000)
  end)
  ok(closed.b and not Registro.items.b and rr.said("sem resposta"), "sem resposta: fecha sozinho e avisa", rr.all())
end)
Registro.config.ask_timeout = saved
-- responder depois de já ter fechado não reabre nem dá erro
local good = pcall(pending_cb, "Manter sem prazo")
ok(good and not Registro.items.b, "responder depois que já fechou: nada acontece")

-- Esc na pergunta = fechar (o seguro)
local c = item("c", 10)
user({ H.ESC }, function()
  Registro.ask_expired(c)
end)
ok(closed.c and not Registro.items.c, "Esc na pergunta: fecha (o seguro é fechar)")

Registro.unregister("a")
ok(vim.tbl_isempty(Registro.items), "registro vazio no fim")

section("Porta temporária no ufw (pasta, Live Server, receber chave)")
do
  local PT = require("custom.servidores.seguranca.porta_temporaria")
  local Exec = require("custom.servidores.executar_com_previa")
  local shown, deleted = {}, {}
  local pending_cb
  H.with(PT, {
    ufw_on = function()
      return true
    end,
  }, function()
    H.with(Exec, {
      confirm_run = function(_, _, script, cb)
        shown[#shown + 1] = script
        pending_cb = cb
      end,
      run_script = function(_, script, _, cb)
        deleted[#deleted + 1] = script
        if cb then
          cb(0)
        end
      end,
    }, function()
      local h = PT.open(5500, "192.168.15.10", "teste")
      pending_cb(0) -- a pessoa confirmou e digitou a senha
      h.close()
      h.close() -- fechar de novo não repete
      local h2 = PT.open(5501, "192.168.15.10")
      h2.close() -- fechou antes da senha do sudo
      pending_cb(0)
    end)
  end)
  ok(
    shown[1] == "sudo ufw allow from 192.168.15.0/24 to any port 5500 proto tcp",
    "libera só para a rede /24 deste PC",
    shown[1]
  )
  ok(
    #deleted == 2
      and deleted[1]:find("delete allow from 192.168.15.0/24 to any port 5500")
      and deleted[2]:find("port 5501"),
    "fecha ao terminar, uma vez só, mesmo se fechou antes do sudo",
    vim.inspect(deleted)
  )
  local none = H.with(PT, {
    ufw_on = function()
      return false
    end,
  }, function()
    return PT.open(80, "192.168.15.10")
  end)
  ok(none and none.close, "sem ufw ligado: não pede nada")
end

section("ufw em outro idioma (pt_BR: Estado: ativo)")
do
  -- "ufw status" muda com o idioma e precisa de sudo: ligado/desligado vem do ufw.conf
  local bad = {}
  for _, f in ipairs(vim.fn.globpath(H.root .. "/lua", "**/*.lua", false, true)) do
    for n, l in ipairs(vim.fn.readfile(f)) do
      if l:find("Status: active", 1, true) then
        bad[#bad + 1] = vim.fn.fnamemodify(f, ":t") .. ":" .. n
      end
    end
  end
  ok(#bad == 0, "nenhuma checagem depende do texto do 'ufw status'", table.concat(bad, ", "))
  if not H.O.is_win and not H.O.is_mac then
    local script = require("custom.servidores.este_pc.servidor_ssh").ssh_enable_script("", "u", "1.2.3.4")
    -- roda o trecho do firewall com um ufw.conf de mentira e um sudo que só anota
    local fw = script:match("(if command %-v ufw.-\nfi)")
    local bin = H.tmp .. "/fakesudo"
    vim.fn.mkdir(bin, "p")
    vim.fn.writefile({ "#!/bin/sh", 'echo "SUDO $*"' }, bin .. "/sudo")
    vim.fn.writefile({ "#!/bin/sh", "true" }, bin .. "/ufw")
    vim.fn.setfperm(bin .. "/sudo", "rwxr-xr-x")
    vim.fn.setfperm(bin .. "/ufw", "rwxr-xr-x")
    vim.fn.writefile({ "# ufw", "ENABLED=yes" }, H.tmp .. "/ufw.conf")
    local code = (fw or ""):gsub("/etc/ufw/ufw%.conf", H.tmp .. "/ufw.conf")
    local out = vim
      .system({ "bash", "-c", code }, { text = true, env = { PATH = bin .. ":" .. vim.env.PATH, LANG = "pt_BR.UTF-8" } })
      :wait().stdout or ""
    ok(
      out:find("SUDO ufw allow from 192.168.0.0/16 to any port 22", 1, true),
      "ufw ligado (sistema em português): ligar o SSH libera a 22 para a rede local",
      out
    )
  end
end

section("SSH com prazo vencido de outra sessão: Esc não apaga o prazo")
H.caso("prazo do SSH", function()
  local Vigia = require("custom.servidores.seguranca.verificacao_automatica")
  local function vencido(answer)
    package.loaded["custom.servidores.seguranca.verificacao_automatica"] = nil -- outra abertura do Neovim
    Vigia = require("custom.servidores.seguranca.verificacao_automatica")
    Registro.write_state({ ssh_until = 1000 })
    local asked = 0
    H.with(require("custom.servidores.seguranca.procurar_portas_abertas"), {
      scan = function(cb)
        cb({ ssh = { on = true }, ports = {}, containers = {} })
      end,
    }, function()
      local r = user({ answer, answer }, function()
        Vigia.check_long_running()
        Vigia.check_long_running()
      end)
      asked = #r.prompts
    end)
    return Registro.read_state().ssh_until, asked
  end
  local prazo, asked = vencido(H.ESC)
  ok(prazo == 1000 and asked == 1, "Esc: o prazo fica e a pergunta não se repete nesta abertura", tostring(prazo))
  prazo, asked = vencido("Manter ligado")
  ok(prazo == nil and asked == 1, "Manter ligado: aí sim o prazo sai", tostring(prazo))
  Registro.write_state({})
end)

section("Neovim morto: os programas que ele abriu são avisados na próxima abertura")
if H.O.is_linux then
  H.caso("programas órfãos", function()
    local bin = H.fake_bin({ cloudflared = "while :; do sleep 1; done" })
    local child = H.tmp .. "/dono.lua"
    vim.fn.writefile({
      ("vim.opt.rtp:prepend(%q)"):format(H.root),
      'local R = require("custom.servidores.seguranca.acessos_abertos")',
      ("R.config.state_file = %q"):format(Registro.config.state_file),
      ("local cmd = { %q, 'tunnel', '--token', 'SENHA-SECRETA' }"):format(bin .. "/cloudflared"),
      "local p = R.track(vim.system(cmd), cmd[1])",
      "io.stdout:write(p.pid .. '\\n')",
      "vim.wait(60000, function() return false end)",
    }, child)
    local pid
    local dono = vim.system({ vim.v.progpath, "--headless", "-u", "NONE", "-l", child }, {
      stdout = function(_, data)
        pid = pid or tonumber((data or ""):match("%d+"))
      end,
    })
    wait(function()
      return pid
    end, 10000)
    assert(pid, "o Neovim de teste não abriu o programa")
    local function orphans()
      local list
      Registro.orphans(function(l)
        list = l
      end)
      wait(function()
        return list
      end, 10000)
      return list
    end
    local function alive()
      return vim.uv.kill(pid, 0) == 0
    end
    local fine, err = pcall(function()
      local dir = vim.fs.dirname(Registro.config.state_file) .. "/programas-abertos"
      local file = ("%s/%d.json"):format(dir, dono.pid)
      local text = table.concat(vim.fn.readfile(file), "\n")
      ok(text:find("cloudflared") and not text:find("SENHA"), "guarda PID e nome, nunca o comando", text)
      ok(#orphans() == 0, "o Neovim dono ainda aberto: nada a avisar")
      dono:kill(9)
      dono:wait(5000)
      ok(alive(), "o programa sobrevive ao Neovim morto (é o problema)")
      local list = orphans()
      ok(
        #list == 1 and list[1].pid == pid and list[1].nome == "cloudflared",
        "avisa do que ficou rodando",
        vim.inspect(list)
      )
      -- o mesmo PID, mas outro programa ou outra hora de início: não é dele
      vim.fn.writefile({ (text:gsub("cloudflared", "chisel")) }, file)
      ok(#orphans() == 0, "PID que hoje é de outro programa: não encosta")
      vim.fn.writefile({ (text:gsub('"inicio":%s*%d+', '"inicio":1000')) }, file)
      ok(#orphans() == 0, "PID reaproveitado (hora de início diferente): não encosta")
      vim.fn.writefile({ text }, file)
      local r = user({ H.ESC }, function(rr)
        Registro.check_orphans()
        wait(function()
          return #rr.prompts > 0
        end, 10000)
      end)
      ok(alive() and r.prompts[1]:find("cloudflared"), "Esc: só avisa, não encerra", r.prompts[1])
      user({ "Encerrar" }, function(rr)
        Registro.check_orphans()
        wait(function()
          return #rr.msgs > 0
        end, 10000)
      end)
      wait(function()
        return not alive()
      end, 5000)
      ok(not alive(), "Encerrar: termina o programa")
      orphans()
      ok(vim.fn.filereadable(file) == 0, "terminou tudo: o registro velho é apagado")
    end)
    pcall(vim.uv.kill, pid, 9)
    pcall(dono.kill, dono, 9)
    if not fine then
      error(err, 0)
    end
  end)
end

section("Tela de Segurança: encerrar, prazo e portas do sistema")
H.caso("tela", function()
  local O = H.O
  local Varredura = require("custom.servidores.seguranca.procurar_portas_abertas")
  local EstePC = require("custom.servidores.este_pc.servidor_ssh")
  local function scan(ports, err, docker)
    local got
    local bin = H.fake_bin({ docker = docker or "exit 1" })
    local path = vim.env.PATH
    vim.env.PATH = bin .. ":" .. path
    H.with(O, {
      listening_ports = function(cb)
        cb(ports, err)
      end,
    }, function()
      H.with(EstePC, {
        ssh_server_status = function(cb)
          cb({ on = true, port = 22, ports = { 22 }, password = false })
        end,
      }, function()
        Varredura.scan(function(r)
          got = r
        end)
        wait(function()
          return got ~= nil
        end, 8000)
      end)
    end)
    vim.env.PATH = path
    return got
  end
  if not O.is_win then
    local function open(port, addr)
      return { proto = "tcp", port = port, exp = "todas", addrs = { addr or "0.0.0.0" } }
    end
    local r = scan(
      { open(22), open(80), open(445), open(5355), open(9000) },
      nil,
      "printf 'web\\t2 hours ago\\t0.0.0.0:9000->80/tcp\\n'"
    )
    local ports = vim.tbl_map(function(e)
      return e.port
    end, r and r.ports or {})
    ok(
      vim.deep_equal(ports, { 80, 445 }),
      "site na 80 e Samba aparecem (sem repetir o SSH e o container)",
      vim.inspect(ports)
    )
    ok(
      r and Varredura.port_label and Varredura.port_label(r.ports[2]):find("Samba"),
      "programa de outro usuário: diz o que costuma ser"
    )
    r = scan({}, "falta o ss")
    ok(r and r.err == "falta o ss", "sem o ss: a tela sabe que não deu para verificar")
    if Varredura.docker_timeout then
      Varredura.docker_timeout = 500
    end
    local t0 = vim.uv.now()
    r = scan({}, nil, "exec sleep 9")
    ok(r and vim.uv.now() - t0 < 5000, "Docker travado não segura a tela")
    Varredura.docker_timeout = 5000
  end

  -- teclas da tela, com uma varredura de mentira
  local Tela = require("custom.servidores.seguranca")
  local function key(k, e, port)
    Registro.items = e and { [e.id] = e } or {}
    return user({}, function()
      H.with(vim.fn, {
        confirm = function()
          return 1
        end,
      }, function()
        H.with(Varredura, {
          scan = function(cb)
            vim.schedule(function()
              cb({ ports = port and { port } or {}, containers = {}, ssh = { on = false } })
            end)
          end,
        }, function()
          Tela.open()
          wait(function()
            return table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n"):find("TECLAS") ~= nil
          end, 3000)
          vim.api.nvim_feedkeys(k, "x", false)
          vim.api.nvim_win_close(0, true)
        end)
      end)
    end)
  end
  local e =
    { id = "z", label = "app", audience = "internet", risk = "alto", started = os.time() - 60, close = function() end }
  key("+", e)
  ok(e.ttl == nil, "+ num item sem prazo não cria um limite de 30 min", e.ttl)
  e.ttl = 600
  key("+", e)
  ok(e.ttl == 2400, "+ estende o prazo que existe", e.ttl)
  if not O.is_win and vim.uv.getuid() ~= 0 then
    local r = key("K", nil, { proto = "tcp", port = 80, exp = "todas", addrs = { "0.0.0.0" }, proc = "init", pid = 1 })
    ok(r.said("permiss") and not r.said("Encerrado"), "K sem permissão: diz que não encerrou", r.all())
  end
  Registro.items = {}
end)

section("Porta temporária que ficou aberta ao sair do Neovim")
H.caso("regra que ficou", function()
  local PT = require("custom.servidores.seguranca.porta_temporaria")
  local dir = vim.fs.dirname(Registro.config.state_file) .. "/portas-temporarias"
  local ran = {}
  local function with_exec(fn)
    H.with(PT, {
      ufw_on = function()
        return true
      end,
    }, function()
      H.with(require("custom.servidores.executar_com_previa"), {
        confirm_run = function(_, _, script, cb)
          ran[#ran + 1] = script
          cb(0)
        end,
        run_script = function(_, script, _, cb)
          ran[#ran + 1] = script
          if cb then
            cb(0)
          end
        end,
      }, fn)
    end)
  end
  local mine = ("%s/%d.json"):format(dir, vim.uv.os_getpid())
  with_exec(function()
    local h = PT.open(5500, "192.168.15.10")
    ok(vim.uv.fs_stat(mine), "a liberação fica anotada enquanto está aberta")
    h.close()
    ok(not vim.uv.fs_stat(mine), "fechou: a anotação sai")
  end)
  -- outro Neovim (PID que não existe) que saiu sem poder apagar
  vim.fn.mkdir(dir, "p")
  local file = dir .. "/99999999.json"
  local rule = "allow from 192.168.15.0/24 to any port 5500 proto tcp"
  local function left(rules)
    vim.fn.writefile({ vim.json.encode(rules) }, file)
  end
  left({ rule, "allow 22; rm -rf /" })
  ran = {}
  local check = PT.check_leftover or function() end
  local r
  with_exec(function()
    r = user({ H.ESC }, check)
  end)
  ok(
    (r.prompts[1] or ""):find("5500") and #ran == 0 and vim.uv.fs_stat(file),
    "próxima abertura: avisa; Esc não mexe em nada",
    r.all()
  )
  with_exec(function()
    r = user({ "Fechar no firewall" }, check)
  end)
  ok(
    #ran == 1 and ran[1] == "sudo ufw delete " .. rule and not vim.uv.fs_stat(file),
    "fechar: apaga só a regra anotada (texto estranho é ignorado)",
    vim.inspect(ran)
  )
end)
