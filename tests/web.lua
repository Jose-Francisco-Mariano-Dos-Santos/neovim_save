-- Web: Live Server, requisições HTTP e snippets (lua/custom/web/, projetos/snippets.lua)
local H = ...
local ok, section, wait, tmp, user = H.ok, H.section, H.wait, H.tmp, H.user
section("Cenários: Live Server")
do
  local L = require("custom.web.live_server")
  local site = tmp .. "/ls/Área de trabalho/meu site" -- pasta com espaço e acento
  vim.fn.mkdir(site, "p")
  vim.fn.writefile({ "espaco" }, site .. "/pagina ção.txt")
  vim.fn.writefile({ "<html><body>oi</body></html>" }, site .. "/index.html")
  vim.fn.writefile({ "SEGREDO" }, site .. "/../../fora.txt")
  user({}, function()
    L.start(site, true)
  end)
  local got = {}
  local pending = 0
  for _, p in ipairs({ "/", "/../fora.txt", "/%2e%2e/fora.txt", "/pagina%20%C3%A7%C3%A3o.txt" }) do
    pending = pending + 1
    vim.system({
      "curl",
      "-s",
      "--path-as-is",
      "-o",
      H.O.is_win and "NUL" or "/dev/null",
      "-w",
      "%{http_code}",
      "http://127.0.0.1:" .. L.port .. p,
    }, { text = true }, function(r)
      got[p] = r.stdout
      pending = pending - 1
    end)
  end
  wait(function()
    return pending == 0
  end)
  ok(got["/"] == "200", "serve o index.html", got["/"])
  ok(
    got["/pagina%20%C3%A7%C3%A3o.txt"] == "200",
    "pasta e arquivo com espaço e acento",
    got["/pagina%20%C3%A7%C3%A3o.txt"]
  )
  ok(
    got["/../fora.txt"] == "403" and got["/%2e%2e/fora.txt"] == "403",
    "não sai da pasta (../ → 403)",
    vim.inspect(got)
  )
  ok(L.status():find(tostring(L.port)), "barra de status mostra a porta")

  -- rede local: outro aparelho vê o site, mas não ocultos nem nada fora da raiz
  local ip = H.O.lan_ip()
  if ip then
    vim.fn.writefile({ "SEGREDO" }, site .. "/.env")
    local linked = pcall(vim.uv.fs_symlink, tmp .. "/ls/fora.txt", site .. "/atalho.txt")
    local Registro = require("custom.servidores.seguranca.acessos_abertos")
    local r = user({ "15 minutos" }, function()
      L.lan_toggle()
    end)
    ok(
      L.lan and L.lan.url == ("http://%s:%d/"):format(ip, L.port) and Registro.items["liveserver-lan"],
      "rede local: link com o IP do Wi-Fi, prazo e na Segurança",
      r.all()
    )
    ok(
      r.said("mesmo Wi-Fi") and r.said("isolar"),
      "rede local: explica o que fazer se não abrir no outro aparelho",
      r.all()
    )
    ok(L.status():find("rede"), "barra de status mostra que está na rede")
    local function lan_get(path, host)
      local res
      vim.system({
        "curl",
        "-s",
        "--path-as-is",
        "-m",
        "5",
        "-w",
        "\n%{http_code}",
        ("http://%s:%d%s"):format(host or ip, L.port, path),
      }, { text = true }, function(o)
        res = o
      end)
      wait(function()
        return res ~= nil
      end)
      local body, code = ((res or {}).stdout or ""):match("^(.*)\n(%d+)$")
      return code or "000", body or ""
    end
    local c_idx = lan_get("/")
    local c_env = lan_get("/.env")
    local c_link = linked and lan_get("/atalho.txt") or "404"
    local _, list = lan_get("/sem-index/")
    ok(
      c_idx == "200" and c_env == "404" and c_link == "404",
      "pela rede: site 200; .env e link para fora 404",
      c_idx .. " " .. c_env .. " " .. c_link
    )
    local c_local_env = lan_get("/.env", "127.0.0.1")
    ok(c_local_env == "200", "neste PC continua igual (o .env abre em localhost)", c_local_env)
    vim.fn.mkdir(site .. "/sem-index", "p")
    vim.fn.writefile({ "x" }, site .. "/sem-index/.oculto")
    vim.fn.writefile({ "x" }, site .. "/sem-index/visivel.txt")
    _, list = lan_get("/sem-index/")
    ok(list:find("visivel.txt", 1, true) and not list:find(".oculto", 1, true), "pela rede: a listagem esconde ocultos")
    user({}, function()
      L.lan_toggle() -- de novo: tira da rede
    end)
    ok(
      not L.lan
        and not Registro.items["liveserver-lan"]
        and lan_get("/") == "000"
        and lan_get("/", "127.0.0.1") == "200",
      "de novo: sai da rede e continua neste PC"
    )
    user({ "1 hora" }, function()
      L.lan_toggle()
    end)
  end
  user({}, function()
    L.stop()
  end)
  ok(L.status() == "" and not L.lan, "parado: some da barra (e sai da rede)")
end

section("Cenários: requisições e snippets")
do
  local Rq = require("custom.web.requisicoes_http")
  local cwd = vim.fn.getcwd()
  vim.cmd.enew()
  vim.cmd.cd(vim.fn.fnameescape(vim.fn.expand("~")))
  local r = user({}, function()
    Rq.generate()
  end)
  vim.cmd.cd(vim.fn.fnameescape(cwd))
  ok(r.said("Nenhum projeto aberto"), "fora de projeto: não varre a home inteira", r.all())

  local S = require("custom.projetos.snippets")
  local saved_dir = S.dir
  S.dir = tmp .. "/snips"
  vim.fn.mkdir(S.dir, "p")
  local opened
  r = user({ "pyhton", "python", "for i", "fori", "loop" }, function()
    H.with(_G, {
      Snacks = {
        win = function(o)
          opened = o
          return { close = function() end }
        end,
      },
    }, function()
      S.new()
    end)
  end)
  S.dir = saved_dir
  ok(
    r.said("Tipo de arquivo desconhecido")
      and r.said("sem espaços")
      and opened
      and opened.title:find("%[python%] loop"),
    "snippet: filetype com erro de digitação e prefixo com espaço perguntam de novo",
    r.all()
  )
end
