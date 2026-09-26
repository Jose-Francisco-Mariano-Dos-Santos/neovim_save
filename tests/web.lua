-- Web: Live Server, requisições HTTP e snippets (lua/custom/web/, projetos/snippets.lua)
local H = ...
local ok, section, wait, tmp, user = H.ok, H.section, H.wait, H.tmp, H.user
section("Cenários: Live Server")
do
  local L = require("custom.web.liveserver")
  local site = tmp .. "/ls/site"
  vim.fn.mkdir(site, "p")
  vim.fn.writefile({ "<html><body>oi</body></html>" }, site .. "/index.html")
  vim.fn.writefile({ "SEGREDO" }, tmp .. "/ls/fora.txt")
  user({}, function()
    L.start(site, true)
  end)
  local got = {}
  local pending = 0
  for _, p in ipairs({ "/", "/../fora.txt", "/%2e%2e/fora.txt" }) do
    pending = pending + 1
    vim.system(
      { "curl", "-s", "--path-as-is", "-o", H.O.is_win and "NUL" or "/dev/null", "-w", "%{http_code}", "http://127.0.0.1:" .. L.port .. p },
      { text = true },
      function(r)
        got[p] = r.stdout
        pending = pending - 1
      end
    )
  end
  wait(function()
    return pending == 0
  end)
  ok(got["/"] == "200", "serve o index.html", got["/"])
  ok(got["/../fora.txt"] == "403" and got["/%2e%2e/fora.txt"] == "403", "não sai da pasta (../ → 403)", vim.inspect(got))
  ok(L.status():find(tostring(L.port)), "barra de status mostra a porta")
  user({}, function()
    L.stop()
  end)
  ok(L.status() == "", "parado: some da barra")
end

section("Cenários: requisições e snippets")
do
  local Rq = require("custom.web.requests")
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
    H.with(_G, { Snacks = { win = function(o)
      opened = o
      return { close = function() end }
    end } }, function()
      S.new()
    end)
  end)
  S.dir = saved_dir
  ok(
    r.said("Tipo de arquivo desconhecido") and r.said("sem espaços") and opened and opened.title:find("%[python%] loop"),
    "snippet: filetype com erro de digitação e prefixo com espaço perguntam de novo",
    r.all()
  )
end
