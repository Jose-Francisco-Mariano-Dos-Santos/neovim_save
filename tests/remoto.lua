-- Recursos remotos contra um servidor de verdade (container com sshd).
-- Só roda com: bash tests/vps.sh   (fora disso é pulado, inclusive no CI)
local H = ...
local ok, section, wait, user, ESC = H.ok, H.section, H.wait, H.user, H.ESC
local env = vim.env.NVIM_TESTE_VPS
section("Servidor de teste (container)")
if not env then
  io.stdout:write("  (pulado: rode bash tests/vps.sh)\n")
  return
end
local host, port, key, known = env:match("^([^:]+):(%d+):([^:]+):(.+)$")
local Dados = require("custom.servidores.dados_salvos")
local Ssh = require("custom.servidores.ssh")
local Servicos = require("custom.servidores.servicos")
local Tuneis = require("custom.servidores.tuneis_ssh")
local O = H.O
Dados.config.ssh_options = { "-o", "UserKnownHostsFile=" .. known }

local srv = { name = "teste", host = host, port = tonumber(port), user = "deploy", key = key }

--- Ssh.run esperando o fim → ok, saída, erro
local function run(server, sh)
  local res
  Ssh.run(server, sh, function(...)
    res = { ... }
  end)
  wait(function()
    return res ~= nil
  end, 20000)
  return unpack(res or { false, "", "sem resposta" })
end

local good, out = run(srv, "whoami")
ok(good and vim.trim(out) == "deploy", "entra no servidor novo sem pedir confirmação (accept-new)", out)

local _, _, err = run(vim.tbl_extend("force", srv, { user = "root" }), "true")
ok(err:find("PermitRootLogin"), "root recusado: explica e sugere trocar o usuário", err)

local _, _, err2 = run(vim.tbl_extend("force", srv, { port = tonumber(port) + 1 }), "true")
ok(err2:find("nada escuta na porta SSH"), "porta errada: diz que nada escuta nela", err2)

-- ensure_reachable com porta errada: oferece tentar de novo / corrigir
local offered
local r = user({ "Cancelar" }, function()
  H.with(vim.ui, {
    select = function(items, o, cb)
      offered = o.prompt .. " | " .. table.concat(items, ", ")
      cb(nil)
    end,
  }, function()
    Ssh.ensure_reachable(vim.tbl_extend("force", srv, { port = tonumber(port) + 1 }), function() end)
    wait(function()
      return offered ~= nil
    end, 10000)
  end)
end)
ok(
  offered and offered:find("nada escuta") and offered:find("Corrigir IP/porta/usuário"),
  "servidor fora: explica e oferece corrigir",
  offered
)

-- portas do servidor (ss) → leitura
local okp, pout = run(srv, "ss -tulnH")
local list = O.parse_ss(pout)
ok(okp and vim.iter(list):any(function(e)
  return e.port == 22
end), "portas do servidor: acha o SSH (22)", pout)

-- container sem systemd e sem docker: a mensagem precisa dizer isso
local function said_after(fn)
  return user({}, function(rr)
    fn()
    wait(function()
      return #rr.msgs > 0
    end, 10000)
  end)
end
r = said_after(function()
  Servicos.services(srv)
end)
ok(r.said("systemd"), "servidor sem systemd: explica (não mostra só o erro do bash)", r.all())
r = said_after(function()
  Servicos.docker(srv)
end)
ok(r.said("Nenhum container"), "Docker sem containers: diz isso", r.all())

-- túnel de verdade: porta 22 do servidor → porta local livre
local probe = vim.uv.new_tcp()
probe:bind("127.0.0.1", 0)
local lp = probe:getsockname().port
probe:close()
H.with_data({ servers = { srv } }, function()
  local t = { name = "t", server = "teste", ["local"] = lp, remote = 22 }
  local started
  user({}, function()
    Tuneis.tunnel_start(t, function()
      started = true
    end)
    wait(function()
      return started
    end, 15000)
  end)
  local opened
  require("custom.servidores.monitor").check("127.0.0.1:" .. lp, function(o)
    opened = o
  end)
  wait(function()
    return opened ~= nil
  end)
  ok(opened == true and Tuneis.active["teste:" .. lp], "túnel SSH abre a porta local", tostring(opened))
  -- a mesma porta de novo: avisa que está em uso
  r = user({}, function(rr)
    Tuneis.tunnel_start(vim.tbl_extend("force", t, { name = "t2", remote = 80, server = "teste" }))
    wait(function()
      return #rr.msgs > 0
    end)
  end)
  ok(r.said("já"), "túnel na mesma porta: avisa", r.all())
  user({}, function()
    Tuneis.tunnel_stop(t)
    Tuneis.tunnel_stop(t) -- parar de novo não dá erro
  end)
  ok(not Tuneis.active["teste:" .. lp], "túnel fechado")
end)

-- deploy de verdade: site estático → IP:porta, pelo mesmo caminho do <leader>kw
section("Deploy de ponta a ponta (site estático por IP:porta)")
local web = tonumber(vim.env.NVIM_TESTE_WEB or "")
if web then
  local Publicar = require("custom.servidores.publicar")
  -- caminhos com espaço e acento, como "~/Área de trabalho/Web" e chaves em
  -- "C:\Users\José Silva\.ssh" (o rsync -e e o tar|ssh precisam das aspas)
  local proj = H.tmp .. "/Área de trabalho/Meu Site"
  vim.fn.mkdir(proj, "p")
  vim.fn.writefile({ "<h1>ola do teste</h1>" }, proj .. "/index.html")
  vim.fn.writefile({ "espaço ok" }, proj .. "/arquivo com espaço ção.txt")
  local keydir = H.tmp .. "/minhas chaves ssh"
  vim.fn.mkdir(keydir, "p")
  vim.uv.fs_copyfile(key, keydir .. "/chave de teste")
  vim.fn.setfperm(keydir .. "/chave de teste", "rw-------")
  srv = vim.tbl_extend("force", srv, { key = keydir .. "/chave de teste" })
  H.with_data({ servers = { srv } }, function(Dd)
    local d = {
      name = "site",
      server = "teste",
      dir = proj,
      mode = "docker",
      port = 8080,
      kind = "static",
      publish = { mode = "ip", public_port = web },
    }
    Dd.save({ servers = { srv }, deploys = { d } })
    local r = user({ "Sim" }, function(rr) -- "Criar Dockerfile?" → Sim
      Publicar.deploy(d)
      -- a prévia do script abre; <CR> executa (como a pessoa faria)
      wait(function()
        return vim.bo.filetype == "sh" and vim.fn.maparg("<CR>", "n", false, true).buffer == 1
      end, 20000)
      vim.fn.maparg("<CR>", "n", false, true).callback()
      wait(function()
        return rr.said("No ar") or rr.said("não respondeu") or rr.said("terminou com erro") or rr.said("Falha")
      end, 240000)
    end)
    ok(vim.uv.fs_stat(proj .. "/Dockerfile") ~= nil, "Dockerfile criado para o site estático")
    local term = {}
    for _, b in ipairs(vim.api.nvim_list_bufs()) do
      if vim.bo[b].buftype == "terminal" then
        local ls = vim.tbl_filter(function(l)
          return l ~= ""
        end, vim.api.nvim_buf_get_lines(b, 0, -1, false))
        vim.list_extend(term, vim.list_slice(ls, math.max(1, #ls - 25)))
      end
    end
    ok(
      r.said("No ar"),
      "deploy: código enviado, container no ar e conferido deste PC",
      r.all() .. "\n      terminal:\n      " .. table.concat(term, "\n      ")
    )
    local page = vim.system({ "curl", "-s", "http://127.0.0.1:" .. web }, { text = true }):wait().stdout or ""
    ok(
      page:find("ola do teste", 1, true),
      "a página publicada é a do projeto (pasta e chave com espaço/acento)",
      page
    )
    local _, sp = run(srv, "cat ~/apps/site/'arquivo com espaço ção.txt'")
    ok(sp:find("espaço ok", 1, true), "rsync: arquivo com espaço e acento chegou ao servidor", sp)
    -- o outro jeito de enviar (Windows, ou sem rsync): tar | ssh
    run(srv, "rm -f ~/apps/site/'arquivo com espaço ção.txt'")
    local up
    H.with(H.O, {
      has = function(b)
        return b ~= "rsync" and vim.fn.executable(b) == 1
      end,
    }, function()
      Publicar.upload(d, srv, function(okk, e)
        up = { okk, e }
      end)
      wait(function()
        return up ~= nil
      end, 60000)
    end)
    local _, sp2 = run(srv, "cat ~/apps/site/'arquivo com espaço ção.txt'")
    ok(
      up and up[1] and sp2:find("espaço ok", 1, true),
      "tar | ssh: também envia com pasta e chave com espaço/acento",
      vim.inspect(up) .. " " .. sp2
    )
    -- visto do celular (com NVIM_TESTE_CELULAR e VPS_WEB_HOST=0.0.0.0)
    local lan = vim.env.VPS_WEB_HOST and vim.env.VPS_WEB_HOST ~= "127.0.0.1" and H.O.lan_ip()
    if vim.env.NVIM_TESTE_CELULAR and lan then
      local _, out = H.phone(("curl -s -m 10 http://%s:%d/"):format(lan, web))
      ok(out and out:find("ola do teste", 1, true), "o celular abre o site publicado por IP:porta", out)
    end
    pcall(vim.cmd, "silent! tabonly!")
    -- desligar pelo menu de remover (mantém os arquivos)
    local r2 = user({ "Desligar no servidor" }, function(rr)
      Publicar.remove(Dd.load().deploys[1])
      wait(function()
        return vim.fn.maparg("<CR>", "n", false, true).buffer == 1
      end, 10000)
      vim.fn.maparg("<CR>", "n", false, true).callback()
      wait(function()
        return rr.said("removida da lista") or rr.said("terminou com erro")
      end, 60000)
    end)
    local gone = vim
      .system({ "curl", "-s", "-o", "/dev/null", "-w", "%{http_code}", "http://127.0.0.1:" .. web }, { text = true })
      :wait().stdout
    ok(
      r2.said("removida da lista") and #Dd.load().deploys == 0 and gone == "000",
      "desligar: container parado e app fora da lista",
      r2.all() .. " · HTTP " .. tostring(gone)
    )
    local _, files = run(srv, "ls ~/apps/site")
    ok(files:find("index.html"), "desligar sem apagar: os arquivos continuam no servidor", files)
    pcall(vim.cmd, "silent! tabonly!")
  end)
else
  io.stdout:write("  (pulado: sem NVIM_TESTE_WEB)\n")
end
