-- Web: Live Server, requisições HTTP e snippets (lua/custom/web/, projetos/snippets.lua)
local H = ...
local ok, section, wait, tmp, user = H.ok, H.section, H.wait, H.tmp, H.user
section("Cenários: Live Server")
do
  local L = require("custom.web.live_server")
  local site = tmp .. "/ls/Área de trabalho/meu site" -- pasta com espaço e acento
  vim.cmd.enew() -- arquivo de outro projeto (deixado por outra área) faria o servidor trocar de pasta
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

section("Snippets: arquivo com erro não perde os que já estavam lá")
do
  local S = require("custom.projetos.snippets")
  local saved_dir = S.dir
  S.dir = tmp .. "/snips-erro"
  vim.fn.mkdir(S.dir, "p")
  local file = S.dir .. "/python.json"
  local broken = '{ "a": { "prefix": "a", "body": ["1"] }, }' -- vírgula sobrando
  vim.fn.writefile({ broken }, file)
  local body, closed
  local function save_new()
    return user({ "python", "novo", "novo" }, function()
      H.with(_G, {
        Snacks = {
          win = function(o)
            body = o.buf
            return {
              close = function()
                closed = true
              end,
            }
          end,
        },
      }, function()
        S.new()
        vim.api.nvim_buf_set_lines(body, 0, -1, false, { "print(1)" })
        vim.api.nvim_exec_autocmds("BufWriteCmd", { buffer = body })
      end)
    end)
  end
  local r = save_new()
  ok(vim.fn.readfile(file)[1] == broken, "o arquivo com erro fica como estava", table.concat(vim.fn.readfile(file)))
  ok(r.said("tem um erro") and not closed, "avisa e deixa o texto aberto para salvar de novo", r.all())
  vim.api.nvim_buf_delete(body, { force = true })
  vim.fn.writefile({ '{ "a": { "prefix": "a", "body": ["1"] } }' }, file)
  save_new()
  local data = S.load("python")
  ok(data and data.a and data.novo and closed, "corrigido: o novo entra junto com os antigos", vim.inspect(data))
  ok(#vim.fn.readdir(S.dir) == 1, "não sobra arquivo temporário")
  S.dir = saved_dir
end

section("Etapa 2: rotas, Live Server e depurar")
do
  local Rq = require("custom.web.requisicoes_http")
  local function project(name, files)
    local dir = tmp .. "/" .. name
    for path, text in pairs(files) do
      vim.fn.mkdir(vim.fs.dirname(dir .. "/" .. path), "p")
      vim.fn.writefile(vim.split(text, "\n"), dir .. "/" .. path)
    end
    return dir
  end
  local function paths(dir)
    return table.concat(
      vim.tbl_map(function(r)
        return r.method .. " " .. r.path
      end, Rq.scan(dir)),
      ", "
    )
  end
  H.caso("rotas", function()
    local dir = project("rotas-express", {
      ["package.json"] = "{}",
      [".env"] = "DB_PORT=5432\nPORT=4000",
      ["index.js"] = "const users = require('./routes/users')\nconst app = express()\napp.use(express.json())\napp.use('/api/users', auth, users)\napp.get('/saude', f)",
      ["routes/users.js"] = "const router = express.Router()\nrouter.get('/', f)\nrouter.post('/:id', f)",
    })
    ok(Rq.base_url(dir) == "http://localhost:4000", "PORT do .env, não o DB_PORT", Rq.base_url(dir))
    ok(paths(dir) == "GET /api/users, POST /api/users/:id, GET /saude", "Express: prefixo do app.use", paths(dir))
    dir = project("rotas-aninhadas", {
      ["package.json"] = "{}",
      ["src/app.ts"] = "import { apiRouter } from './api/index.js'\nconst app = express()\napp.use('/api', apiRouter)",
      ["src/api/index.ts"] = "import itens from './itens'\nexport const apiRouter = Router()\napiRouter.use('/itens', itens)\napiRouter.get('/eu', f)",
      ["src/api/itens.ts"] = "const router = Router()\nrouter.get('/:id', f)\nexport default router",
    })
    ok(paths(dir) == "GET /api/eu, GET /api/itens/:id", "Express: roteador dentro de roteador (TypeScript)", paths(dir))
    dir = project("rotas-spring", {
      ["pom.xml"] = "",
      ["A.java"] = '@RestController\n@RequestMapping("/api")\npublic class A {\n@RequestMapping(value = "/x", method = RequestMethod.POST)\nvoid a() {}\n@GetMapping(produces = "application/json", value = "/y")\nvoid b() {}\n}',
    })
    ok(paths(dir) == "POST /api/x, GET /api/y", "Spring: method= e value= depois de produces=", paths(dir))
  end)

  H.caso("live server", function()
    local L = require("custom.web.live_server")
    local a = project("ls-a", { ["index.html"] = "<body>A</body>" })
    local b = project("ls-b", {
      ["index.html"] = "<body>B</body>",
      ["c# 100%.html"] = "<body>nome</body>",
      ["docs/index.html"] = "<body>docs</body>",
      ["lista/que#?.txt"] = "x",
    })
    local opened
    local function get(path, extra)
      local res
      vim.system(
        vim.list_extend(
          { "curl", "-s", "-m", "5", "-w", "\n%{http_code} %{redirect_url}" },
          { extra or "-s", ("http://127.0.0.1:%d%s"):format(L.port, path) }
        ),
        { text = true },
        function(o)
          res = o
        end
      )
      wait(function()
        return res ~= nil
      end)
      return res and res.stdout or ""
    end
    H.with(vim.ui, {
      open = function(u)
        opened = u
      end,
    }, function()
      vim.cmd.edit(vim.fn.fnameescape(a .. "/index.html"))
      user({}, function()
        L.start()
      end)
      vim.cmd.edit(vim.fn.fnameescape(b .. "/c# 100%.html"))
      user({}, function()
        L.open()
      end)
      ok(opened and opened:find("c%23%20100%25.html", 1, true), "nome com # e %: link certo", opened)
      ok(get("/"):find("B", 1, true), "arquivo de outro projeto: o servidor passa a servir ele", get("/"))
      local moved = get("/docs")
      ok(
        moved:find("301", 1, true) and moved:find("/docs/", 1, true),
        "/pasta vai para /pasta/ (CSS e imagens relativos)",
        moved
      )
      ok(get("/lista/"):find("que%23%3F.txt", 1, true), "listagem: nomes com # e ? viram link que abre")
      ok(get("/docs/"):find("docs", 1, true) and get("/docs/"):find("200", 1, true), "/pasta/ abre o index.html")
      user({}, function()
        L.stop()
      end)
    end)
    vim.cmd("silent! %bwipeout!")
  end)

  H.caso("depurar", function()
    local D = require("custom.web.depurar_no_navegador")
    local dap = package.loaded.dap
    package.loaded.dap = { ABORT = { "abort" } }
    local got
    H.with(vim.fn, {
      input = function(o)
        return type(o) == "table" and o.cancelreturn or ""
      end,
    }, function()
      H.with(D, {
        default_url = function()
          return "http://localhost:5173"
        end,
      }, function()
        got = D.ask_url()
      end)
    end)
    ok(got == package.loaded.dap.ABORT, "depurar no navegador: Esc cancela", vim.inspect(got))
    package.loaded.dap = dap
  end)
end
