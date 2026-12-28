-- Compartilhar pasta/app deste PC
local H = ...
local ok, section, wait, tmp, root, O, uv = H.ok, H.section, H.wait, H.tmp, H.root, H.O, vim.uv
---------------------------------------------------------------
section("Compartilhar pasta: só leitura e sem escapar da pasta")
local Pasta = require("custom.servidores.compartilhar.servidor_pasta")
local base = tmp .. "/share"
vim.fn.mkdir(base .. "/pub/sub", "p")
vim.fn.mkdir(base .. "/fora", "p")
vim.fn.mkdir(base .. "/pub/.git", "p")
vim.fn.writefile({ "publico" }, base .. "/pub/a.txt")
vim.fn.writefile({ "espaco" }, base .. "/pub/meu arquivo ção.txt")
vim.fn.writefile({ "sub" }, base .. "/pub/sub/b.txt")
vim.fn.writefile({ "SEGREDO" }, base .. "/pub/.env")
vim.fn.writefile({ "x" }, base .. "/pub/.git/config")
vim.fn.writefile({ "FORA" }, base .. "/fora/segredo.txt")
local links = pcall(uv.fs_symlink, base .. "/fora", base .. "/pub/link_fora", { dir = true })
-- link com nome comum apontando para um oculto DENTRO da pasta
local link_oculto = pcall(uv.fs_symlink, base .. "/pub/.env", base .. "/pub/leia.txt")
local real = uv.fs_realpath(base .. "/pub")
local s = Pasta.serve(real, "127.0.0.1", "abc123", "pub")
local url = "http://127.0.0.1:" .. s.port
local cases = {
  { "/abc123/a.txt", "200" },
  { "/abc123/meu%20arquivo%20%C3%A7%C3%A3o.txt", "200" }, -- nome com espaço e acento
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
ok(
  Pasta.inside("/a/b", "/a/b/c") and not Pasta.inside("/a/b", "/a/bc"),
  "contido na pasta (prefixo parecido não passa)"
)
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
    "echo 'INF Registered tunnel connection connIndex=0 protocol=quic' >&2",
    "sleep 5",
  }, fake .. "/cloudflared")
  vim.fn.setfperm(fake .. "/cloudflared", "rwxr-xr-x")
  local old_path = vim.env.PATH
  vim.env.PATH = fake .. ":" .. old_path
  local got_url
  local proc = require("custom.servidores.compartilhar.link_cloudflare").quick_tunnel(4321, function(u)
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
  -- rede de escola: o link é criado (443), mas a conexão (7844) não passa
  vim.fn.writefile({
    "#!/bin/sh",
    "echo '|  https://abc-def-ghi.trycloudflare.com  |' >&2",
    [[echo 'ERR Failed to dial a quic connection error="write udp ->198.41.200.53:7844: operation not permitted"' >&2]],
    "sleep 1",
    "echo '|  TCP Connectivity  region1.v2.argotunnel.com  FAIL  HTTP/2 connection is blocked or unreachable |' >&2",
    "sleep 5",
  }, fake .. "/cloudflared")
  vim.env.PATH = fake .. ":" .. old_path
  local blocked_url, blocked_err
  proc = require("custom.servidores.compartilhar.link_cloudflare").quick_tunnel(4321, function(u, e)
    blocked_url, blocked_err = u or false, e
  end)
  wait(function()
    return blocked_url ~= nil
  end, 10000)
  pcall(proc.kill, proc, 15)
  vim.env.PATH = old_path
  ok(
    blocked_url == false and (blocked_err or ""):find("7844") and blocked_err:find("escolas"),
    "rede que bloqueia a Cloudflare: não diz 'no ar' com link quebrado; explica e dá alternativa",
    tostring(blocked_url) .. " · " .. tostring(blocked_err)
  )
  -- ssh falso no papel do pinggy.io: endereço colorido (ESC[…m) na saída
  local Pinggy = require("custom.servidores.compartilhar.link_pinggy")
  vim.fn.writefile({
    "#!/bin/sh",
    'echo "$@" > "$(dirname "$0")/ssh_args"',
    "printf 'Your tunnel will expire in 60 minutes. Upgrade to Pinggy Pro https://dashboard.pinggy.io\\r\\n'",
    [[case "$*" in *tls@*) printf '\033[32mtls://abc-1-2.run.pinggy-free.link\033[0m\r\n' ;;]],
    [[*tcp@*) printf '\033[32mtcp://abc-1-2.run.pinggy-free.link:41234\033[0m\r\n' ;;]],
    [[*) printf '\033[32mhttps://abc-1-2.free.pinggy.net\033[0m\r\n' ;; esac]],
    "sleep 5",
  }, fake .. "/ssh")
  vim.fn.setfperm(fake .. "/ssh", "rwxr-xr-x")
  vim.env.PATH = fake .. ":" .. old_path
  local got = {}
  for _, mode in ipairs({ "http", "tls", "tcp" }) do
    local p = Pinggy.tunnel(22, mode, function(u, e)
      got[mode] = u or e or false
    end)
    wait(function()
      return got[mode] ~= nil
    end, 10000)
    pcall(p.kill, p, 15)
  end
  local sargs = table.concat(vim.fn.readfile(fake .. "/ssh_args"), " ")
  ok(
    got.http == "https://abc-1-2.free.pinggy.net"
      and got.tls == "tls://abc-1-2.run.pinggy-free.link"
      and got.tcp == "tcp://abc-1-2.run.pinggy-free.link:41234"
      and sargs:find("-p 443", 1, true)
      and sargs:find("tcp@a.pinggy.io", 1, true),
    "link reserva (pinggy, porta 443): lê o endereço http, tls e tcp sem as cores",
    vim.inspect(got) .. " · " .. sargs
  )
  ok(
    Pinggy.ssh_command("ze", "h.link")
        == 'ssh -o ProxyCommand="openssl s_client -quiet -connect h.link:443 -servername h.link" ze@h.link'
      and Pinggy.ssh_command("ze", "h.link", "41234") == "ssh -p 41234 ze@h.link",
    "SSH de outra rede: comando só pela 443 (tls) e com porta (tcp)"
  )
  -- Cloudflare bloqueada (cloudflared falso de cima) → cai no link reserva, prazo máx. 1 h
  local Share = require("custom.servidores.compartilhar")
  local Registro = require("custom.servidores.seguranca.acessos_abertos")
  local r = H.user({ base .. "/pub", "Internet", "Sem prazo" }, function(rr)
    H.with(Pasta, {
      forbidden = function()
        return false
      end,
    }, Share.folder)
    wait(function()
      return rr.said("no ar") or rr.said("Não consegui")
    end, 15000)
  end)
  vim.env.PATH = old_path
  local e
  for _, it in pairs(Registro.items) do
    e = (it.id:find("^pasta:") and it.audience == "internet") and it or e
  end
  ok(
    e and e.url:match("^https://abc%-1%-2%.free%.pinggy%.net/%x+/$") and e.ttl == 3600 and r.said("porta 443"),
    "Cloudflare bloqueada: usa o link reserva pela 443 sozinho e limita o prazo a 1 h",
    r.all()
  )
  if e then
    H.user({}, function()
      Registro.close(e.id)
    end)
  end
end

---------------------------------------------------------------
section("Cenários: compartilhar (erros simples)")
do
  local user, ESC = H.user, H.ESC
  local Share = require("custom.servidores.compartilhar")
  local Registro = require("custom.servidores.seguranca.acessos_abertos")
  -- pasta que não existe → explica e pergunta de novo; home inteira → recusa e pergunta de novo
  local r = user({ tmp .. "/nao-existe", "~", ESC }, function()
    Share.folder()
  end)
  ok(
    r.said("Pasta não encontrada") and r.said("não compartilho") and r.prompts[3]:find("✗"),
    "pasta errada ou home: explica e pergunta de novo",
    r.all()
  )
  -- pasta boa, rede local, 15 min → no ar com código no link e registrada na Segurança
  -- a pasta temporária do teste fica em /private/var (macOS) ou AppData (Windows),
  -- que a config recusa compartilhar de propósito: aqui só o fluxo interessa
  r = user({ base .. "/pub", "Rede local", "15 minutos" }, function()
    H.with(Pasta, {
      forbidden = function()
        return false
      end,
    }, Share.folder)
  end)
  local e
  for _, it in pairs(Registro.items) do
    e = it.id:find("^pasta:") and it or e
  end
  ok(
    e and e.url:match("^http://.+:%d+/%x+/$") and e.ttl == 900 and e.audience == "rede local",
    "pasta na rede local: link com código, prazo de 15 min, aparece na Segurança",
    e and e.url
  )
  if e then
    user({}, function()
      Registro.close(e.id)
    end)
  end
  -- app: porta digitada com texto → pergunta de novo; porta sem nada → avisa antes
  local probe = vim.uv.new_tcp()
  probe:bind("127.0.0.1", 0)
  local free = probe:getsockname().port
  probe:close()
  r = user({ "Outra porta", "abc", tostring(free), "Não" }, function(rr)
    H.with(require("custom.base.sistema_operacional"), {
      listening_ports = function(cb)
        cb({})
      end,
    }, function()
      Share.app()
      wait(function()
        return #rr.prompts >= 4
      end, 5000)
    end)
  end)
  ok(
    r.said("Porta inválida") and r.prompts[4] and r.prompts[4]:find("Nada responde na porta " .. free),
    "app: porta com texto pergunta de novo; porta sem app avisa (link daria erro 502)",
    r.all() .. " · " .. vim.inspect(r.prompts)
  )
end

section("Compartilhar a mesma app duas vezes: o 1º link não fica solto na internet")
H.caso("mesma porta duas vezes", function()
  local Share = require("custom.servidores.compartilhar")
  local Registro = require("custom.servidores.seguranca.acessos_abertos")
  local Cloudflare = require("custom.servidores.compartilhar.link_cloudflare")
  local procs = {}
  local function share(answers)
    local r
    H.with(O, {
      listening_ports = function(cb)
        cb({ { proto = "tcp", port = 5173, proc = "node" } })
      end,
    }, function()
      H.with(Cloudflare, {
        ensure = function(cb)
          cb()
        end,
        quick_tunnel = function(_, cb)
          local p = { vivo = true, url = ("https://link-%d.trycloudflare.com"):format(#procs + 1) }
          p.kill = function()
            p.vivo = false
          end
          procs[#procs + 1] = p
          vim.schedule(function()
            cb(p.url)
          end)
          return p
        end,
      }, function()
        local n = #procs
        r = H.user(answers, function(rr)
          Share.app()
          wait(function()
            return #procs > n and rr.said("no ar")
          end, 500)
        end)
      end)
    end)
    return r
  end
  local function abertos()
    local n = 0
    for _, p in ipairs(procs) do
      n = n + (p.vivo and 1 or 0)
    end
    return n,
      #vim.tbl_filter(function(e)
        return e.id:find("^app:5173") ~= nil
      end, vim.tbl_values(Registro.items))
  end
  -- outra coisa da mesma porta, na rede local: não pode ser fechada
  local lan_closed = false
  Registro.register({
    id = "app:5173:rede local",
    label = "app na rede",
    audience = "rede local",
    risk = "medio",
    url = "http://1.2.3.4:5173",
    close = function()
      lan_closed = true
    end,
  })
  share({ "5173", "1 hora" })
  local r = share({ "5173", "Manter" })
  local vivos, lista = abertos()
  ok(
    #procs == 1 and vivos == 1 and lista == 2 and (r.prompts[2] or ""):find("link-1", 1, true),
    "a mesma porta de novo: avisa que já está aberta e mantém o link",
    ("%d links abertos, %d na lista"):format(vivos, lista)
  )
  share({ "5173", "Trocar", "1 hora" })
  vivos, lista = abertos()
  ok(#procs == 2 and vivos == 1 and lista == 2 and not procs[1].vivo, "trocar: fecha o antigo e fica só o novo", vivos)
  share({ "5173", "Trocar", H.ESC })
  vivos = abertos()
  ok(vivos == 1 and #procs == 2 and procs[2].vivo, "trocar e desistir no prazo: o link atual continua", vivos)
  -- dois pedidos antes de o 1º link ficar pronto: nenhum pode sobrar fora da lista
  local antes = #procs
  H.with(O, {
    listening_ports = function(cb)
      cb({ { proto = "tcp", port = 5174, proc = "node" } })
    end,
  }, function()
    H.with(Cloudflare, {
      ensure = function(cb)
        cb()
      end,
      quick_tunnel = function(_, cb)
        local p = { vivo = true }
        p.kill = function()
          p.vivo = false
        end
        procs[#procs + 1] = p
        vim.defer_fn(function()
          cb("https://x.trycloudflare.com")
        end, 50)
        return p
      end,
    }, function()
      H.user({ "5174", "1 hora", "5174", "1 hora" }, function()
        Share.app()
        Share.app()
        wait(function()
          return false
        end, 300)
      end)
    end)
  end)
  ok(
    #procs == antes + 2 and not procs[antes + 1].vivo and procs[antes + 2].vivo,
    "dois pedidos ao mesmo tempo: só o link que está na lista fica aberto"
  )
  ok(not lan_closed, "a mesma app na rede local não é fechada")
  H.user({}, function()
    for id in pairs(vim.deepcopy(vim.tbl_map(tostring, Registro.items))) do
      Registro.close(id)
    end
  end)
end)

---------------------------------------------------------------
-- Link de verdade pela internet (Cloudflare). Só com NVIM_TESTE_INTERNET=1:
-- sem isso (e no CI) é pulado. Sem cloudflared no PATH, baixa um para a pasta
-- temporária do teste (nada é instalado no sistema).
section("Link da internet de verdade (Cloudflare ou reserva pela 443)")
if vim.env.NVIM_TESTE_INTERNET ~= "1" or O.is_win then
  io.stdout:write("  (pulado: rode com NVIM_TESTE_INTERNET=1)\n")
else
  ok(H.cloudflared(), "cloudflared disponível (baixado para a pasta do teste se faltar)")
  local Share = require("custom.servidores.compartilhar")
  local Registro = require("custom.servidores.seguranca.acessos_abertos")
  local e
  local r = H.user({ base .. "/pub", "Internet", "15 minutos" }, function(rr)
    H.with(Pasta, {
      forbidden = function()
        return false
      end,
    }, Share.folder)
    wait(function()
      return rr.said("no ar") or rr.said("Não consegui")
    end, 40000)
  end)
  for _, it in pairs(Registro.items) do
    e = (it.id:find("^pasta:") and it.audience == "internet") and it or e
  end
  ok(
    e
      and (
        e.url:match("^https://[%w%-]+%.trycloudflare%.com/%x+/$")
        or e.url:match("^https://[%w%-%.]*pinggy[%w%-%.]*/%x+/$")
      ),
    "link https://….trycloudflare.com/<código>/ criado (ou o reserva pinggy, se a rede bloquear a 7844)",
    r.all()
  )
  if e then
    -- o nome novo leva alguns segundos para existir no DNS
    -- curl assíncrono: o servidor da pasta roda neste mesmo Neovim (um :wait()
    -- travaria o loop e ele não responderia)
    local function get(path)
      local res
      vim.system({ "curl", "-s", "-m", "10", "-w", "\n%{http_code}", e.url .. path }, { text = true }, function(o)
        res = o
      end)
      wait(function()
        return res ~= nil
      end, 15000)
      local body, code = ((res or {}).stdout or ""):match("^(.*)\n(%d+)$")
      return body or "", code or "000"
    end
    local body, code
    wait(function()
      body, code = get("a.txt")
      return code == "200"
    end, 60000)
    ok(
      code == "200" and body:find("publico", 1, true),
      "o link abre o arquivo da pasta pela internet",
      code .. " " .. tostring(body)
    )
    local _, code_env = get(".env")
    ok(code_env == "404", "pela internet o .env continua bloqueado", code_env)
    H.user({}, function()
      Registro.close(e.id)
    end)
    local closed
    wait(function()
      local _, c = get("a.txt")
      closed = c ~= "200"
      return closed
    end, 20000)
    ok(closed and not Registro.items[e.id], "fechar na Segurança derruba o link")
  end
end

section("Compartilhar: link que caiu, Cloudflare com defeito, vídeo em partes")
H.caso("link que caiu", function()
  local Share = require("custom.servidores.compartilhar")
  local Registro = require("custom.servidores.seguranca.acessos_abertos")
  local Cloudflare = require("custom.servidores.compartilhar.link_cloudflare")
  local Pinggy = require("custom.servidores.compartilhar.link_pinggy")
  local stop, used
  local function share(cf_err)
    local r
    H.with(O, {
      listening_ports = function(cb)
        cb({ { proto = "tcp", port = 5199, proc = "node" } })
      end,
    }, function()
      H.with(Cloudflare, {
        ensure = function(cb)
          cb()
        end,
        quick_tunnel = function(_, cb, _, on_stop)
          stop = on_stop
          vim.schedule(function()
            cb(not cf_err and "https://a-b.trycloudflare.com" or nil, cf_err)
          end)
          return { kill = function() end }
        end,
      }, function()
        H.with(Pinggy, {
          tunnel = function(_, _, cb)
            used = "pinggy"
            vim.schedule(function()
              cb("https://x.free.pinggy.net")
            end)
            return { kill = function() end }
          end,
        }, function()
          H.with(require("custom.rede.chisel"), {
            server = function() end,
          }, function()
            r = H.user({ "5199", "1 hora" }, function(rr)
              Share.app()
              wait(function()
                return rr.said("no ar") or rr.said("Não consegui")
              end, 3000)
              if stop and not cf_err then
                stop(1)
              end
            end)
          end)
        end)
      end)
    end)
    return r
  end
  local r = share()
  ok(
    not Registro.items["app:5199:internet"] and r.said("caiu"),
    "o cloudflared parou: o link sai de <leader>kz e avisa",
    r.all()
  )
  Registro.items["app:5199:internet"] = nil
  r = share("cloudflared terminou (código 1)")
  ok(used == "pinggy" and r.said("no ar"), "falha comum do cloudflared: tenta o link reserva", r.all())
  Registro.items["app:5199:internet"] = nil
end)
H.caso("programa do link parou", function()
  if O.is_win then
    return
  end
  local bin = H.fake_bin({
    cloudflared = "echo 'https://abc-def.trycloudflare.com' >&2; echo 'Registered tunnel connection' >&2; sleep 0.5; exit 3",
  })
  local path, code = vim.env.PATH, nil
  vim.env.PATH = bin .. ":" .. path
  require("custom.servidores.compartilhar.link_cloudflare").quick_tunnel(4321, function() end, nil, function(c)
    code = c
  end)
  wait(function()
    return code ~= nil
  end, 5000)
  vim.env.PATH = path
  ok(code == 3, "avisa quando o cloudflared para depois de o link estar no ar", code)
end)
H.caso("pasta", function()
  local dir = tmp .. "/partes"
  vim.fn.mkdir(dir, "p")
  local f = assert(io.open(dir .. "/v.mp4", "wb"))
  f:write("0123456789")
  f:close()
  if not O.is_win then
    vim.fn.writefile({ "print" }, dir .. "/Captura 10:30:12.txt")
  end
  local srv = Pasta.serve(uv.fs_realpath(dir), "127.0.0.1", "k", "partes")
  local function get(path, range)
    local cmd = { "curl", "-s", "-i", ("http://127.0.0.1:%d/k/%s"):format(srv.port, path) }
    if range then
      vim.list_extend(cmd, { "-H", "Range: " .. range })
    end
    local res
    vim.system(cmd, { text = true }, function(x)
      res = x.stdout
    end)
    wait(function()
      return res ~= nil
    end, 8000)
    return res or ""
  end
  if not O.is_win then
    ok(get("Captura%2010%3A30%3A12.txt"):find("200 OK"), "arquivo com : no nome abre (Linux e macOS)")
    H.with(O, { is_win = true }, function()
      ok(Pasta.resolve(dir, "v.mp4:dados") == nil, "no Windows o : continua bloqueado")
    end)
  end
  local r = get("v.mp4", "bytes=2-5")
  ok(
    r:find("206 Partial") and r:find("Content%-Range: bytes 2%-5/10") and r:match("\n([^\n]*)$") == "2345",
    "pedido em partes (iPhone): manda só a parte",
    r
  )
  r = get("v.mp4", "bytes=-3")
  ok(r:find("206") and r:match("\n([^\n]*)$") == "789", "os últimos bytes", r)
  ok(get("v.mp4", "bytes=50-"):find("416"), "parte que não existe: 416")
  r = get("v.mp4")
  ok(
    r:find("200 OK") and r:find("Accept%-Ranges: bytes") and r:match("\n([^\n]*)$") == "0123456789",
    "sem partes: o arquivo inteiro",
    r
  )
  srv.close()
end)
