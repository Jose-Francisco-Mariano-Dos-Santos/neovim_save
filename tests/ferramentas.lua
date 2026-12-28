-- Ferramentas de linguagem: a tabela, as preferências e o que cada plugin recebe
local H = ...
local ok, section = H.ok, H.section
local F = require("custom.codigo.ferramentas_de_linguagem")

local function by_id(id)
  for _, l in ipairs(F.languages) do
    if l.id == id then
      return l
    end
  end
end
--- finge quais programas existem e o que o Mason já instalou
local function pc(programs, fn, installed)
  local has, inst = H.O.has, F.installed
  H.O.has = function(b)
    return vim.tbl_contains(programs, b)
  end
  F.installed = function(p)
    return vim.tbl_contains(installed or {}, p)
  end
  local good, err = pcall(fn)
  H.O.has, F.installed, vim.g.ferramentas = has, inst, nil
  if not good then
    error(err, 0)
  end
end
local PY = H.O.is_win and "python" or "python3"
local all =
  { "npm", PY, "python3", "go", "cargo", "zig", "java", "php", "docker", "terraform", "tofu", "helm", "R", "julia" }

section("Ferramentas: a tabela")
do
  local ids, bad = {}, {}
  local levels = { sempre = true, linguagem = true, abrir = true }
  for _, l in ipairs(F.languages) do
    if ids[l.id] or not levels[l.nivel] or #l.ft == 0 or (l.nivel == "linguagem" and not l.tem) then
      bad[#bad + 1] = l.id
    end
    ids[l.id] = true
  end
  ok(#bad == 0, "ids únicos, nível válido e `tem` onde precisa", table.concat(bad, " "))
end

section("Ferramentas: níveis de instalação")
pc({ "npm", PY, "python3" }, function()
  local set = F.startup_packages()
  ok(set["lua-language-server"] and set.shfmt and set.tombi, "as de sempre entram na abertura")
  ok(set.ty and set.ruff, "Python entra porque há Python")
  ok(not set.gopls and not set["rust-analyzer"] and not set.phpactor, "sem Go, Rust e PHP, nada deles")
  ok(not set.marksman and not set["vue-language-server"], "as de nível “abrir” esperam o 1º arquivo")
  ok(not set.basedpyright and not set.black and not set.taplo, "reservas não são instaladas")
end)
pc({}, function()
  local p = F.plan(by_id("shell"))
  ok(p.lsp == nil and p.falta[1][1] == "bashls", "sem npm: diz o que falta em vez de tentar instalar")
  ok(vim.tbl_contains(p.pacotes, "shfmt"), "e instala o que não depende do npm")
end)

section("Ferramentas: preferência")
pc(all, function()
  ok(F.plan(by_id("python")).lsp[1] == "ty", "a 1ª da lista é a usada")
  vim.g.ferramentas = { python = { lsp = "basedpyright", fmt = "black" }, kotlin = false }
  local p = F.plan(by_id("python"))
  ok(p.lsp[1] == "basedpyright" and p.fmt[1][1] == "black", "vim.g.ferramentas troca a escolha")
  ok(vim.tbl_contains(p.pacotes, "black") and not vim.tbl_contains(p.pacotes, "ty"), "e o que é instalado")
  local servers = {}
  F.servers(servers)
  ok(servers.ty.enabled == false and servers.basedpyright.enabled, "só um servidor de Python ligado")
  ok(servers.kotlin_lsp.enabled == false, "kotlin = false desliga a linguagem")
end)
pc({ "npm", "java" }, function()
  vim.g.ferramentas = {}
  ok(F.plan(by_id("python")).lsp[1] == "pyright", "sem Python, cai para a próxima que dá para instalar")
end)
pc({ "tofu" }, function()
  ok(F.plan(by_id("terraform")).lsp[1] == "tofu_ls", "só com o OpenTofu: usa o servidor dele")
  local lint = {}
  F.linters(lint)
  ok(#lint.linters_by_ft.terraform == 0, "e não chama o programa terraform, que não existe")
end)

section("Ferramentas: o que cada plugin recebe")
pc(all, function()
  local servers = { vtsls = { filetypes = { "typescript" } } }
  F.servers(servers)
  ok(servers.lua_ls.enabled and servers.marksman.enabled, "servidores ligados, instalados ou não")
  ok(servers.lua_ls.mason == false, "sem o mason-lspconfig: ele não baixa nada na 1ª abertura de uma máquina nova")
  ok(servers.intelephense.enabled == false, "reserva desligada")
  ok(servers.jdtls == nil, "jdtls fica com o nvim-jdtls")
  ok(not vim.tbl_contains(servers.vtsls.filetypes, "vue"), "sem o servidor do Vue, o vtsls não abre .vue")

  local fmt = {}
  F.formatters(fmt)
  local by = fmt.formatters_by_ft
  ok(vim.deep_equal(by.go, { "goimports", "gofumpt" }), "Go: os dois, em sequência")
  ok(by.gomod == nil, "go.mod não passa pelo goimports")
  ok(by.typescript[1] == "biome" and by.typescript.stop_after_first, "web: um só, o do projeto primeiro")
  local dir = H.tmp .. "/ferramentas"
  vim.fn.mkdir(dir .. "/com", "p")
  vim.fn.mkdir(dir .. "/sem", "p")
  vim.fn.writefile({ "{}" }, dir .. "/com/biome.json")
  local cond = fmt.formatters.biome.condition
  ok(cond(nil, { dirname = dir .. "/com" }) and not cond(nil, { dirname = dir .. "/sem" }), "biome só com biome.json")

  local fixer = fmt.formatters.php_cs_fixer.args
  vim.fn.writefile({ "{}" }, dir .. "/com/composer.json")
  ok(
    #fixer(nil, { dirname = dir .. "/com" }) == 2
      and vim.tbl_contains(fixer(nil, { dirname = dir .. "/sem" }), "--rules=@PSR12"),
    "PHP avulso, sem composer.json: usa PSR-12 em vez de dar erro"
  )
  local function dialect(file, ft)
    vim.cmd.edit(vim.fn.fnameescape(file))
    vim.bo.filetype = ft
    local d = fmt.formatters.sqlfluff.args(nil, { buf = 0 })[2]
    vim.cmd.bwipeout({ bang = true })
    return d
  end
  ok(dialect(dir .. "/sem/a.sql", "sql") == "--dialect=ansi", "SQL sem configuração: dialeto padrão")
  ok(dialect(dir .. "/sem/a.sql", "mysql") == "--dialect=mysql", "e o do tipo do arquivo")
  vim.fn.writefile({ "[sqlfluff]", "dialect = postgres" }, dir .. "/com/.sqlfluff")
  ok(dialect(dir .. "/com/a.sql", "sql") == "--nocolor", "com .sqlfluff, vale o do projeto")

  local lint = {}
  F.linters(lint)
  ok(lint.linters_by_ft["yaml.docker-compose"] == nil, "o hadolint não lê compose")
  local list = F.ensure({ "stylua", "cmakelang", "codelldb" })
  ok(vim.tbl_contains(list, "codelldb"), "o que os extras pedem continua")
  ok(vim.tbl_contains(list, "lua-language-server") and vim.tbl_contains(list, "ty"), "os servidores entram na lista")
  ok(not vim.tbl_contains(list, "marksman"), "menos os de nível “abrir”")
  ok(not vim.tbl_contains(list, "cmakelang") and vim.tbl_contains(list, "gersemi"), "menos o que aqui é reserva")
end)
pc(all, function()
  local servers = { vtsls = { filetypes = { "typescript" } } }
  F.servers(servers)
  ok(vim.tbl_contains(servers.vtsls.filetypes, "vue"), "com o servidor do Vue instalado, o vtsls atende .vue")
  ok(#servers.vtsls.settings.vtsls.tsserver.globalPlugins == 1, "com o plugin do Vue")
end, { "vue-language-server" })

section("Ferramentas: jdtls quando a Eclipse apaga o build")
do
  local old = "https://download.eclipse.org/jdtls/snapshots/jdt-language-server-{{ version }}-202610191322.tar.gz"
  local file = "jdt-language-server-1.64.0-202612071418.tar.gz"
  ok(
    F.jdtls_url(old, file .. "\n") == "https://download.eclipse.org/jdtls/milestones/1.64.0/" .. file,
    "usa a versão final, que não é apagada"
  )
  ok(F.jdtls_url(old, "<html>404</html>") == nil, "resposta estranha: não inventa endereço")
  ok(F.jdtls_url("https://outro.exemplo/jdtls.tar.gz", file) == nil, "endereço de outro lugar fica como está")
end

section("Ferramentas: jdtls conforme o Java")
do
  local home, before = H.tmp .. "/jdk", vim.env.JAVA_HOME
  local function major(version)
    vim.fn.mkdir(home .. "/bin", "p")
    vim.fn.writefile({}, home .. "/bin/java" .. (H.O.is_win and ".exe" or ""))
    vim.fn.writefile({ 'JAVA_VERSION="' .. version .. '"' }, home .. "/release")
    vim.env.JAVA_HOME = home
    return F.java_major()
  end
  ok(major("21.0.13") == 21 and major("25") == 25 and major("1.8.0_402") == 8, "lê a versão do Java sem abrir a JVM")

  local function catalog(version)
    major(version)
    package.loaded["custom.codigo.ferramentas_de_linguagem"] = nil -- a versão é lida uma vez por sessão
    local fresh = require("custom.codigo.ferramentas_de_linguagem")
    local spec = {
      name = "jdtls",
      source = {
        id = "pkg:generic/eclipse/eclipse.jdt.ls@v1.64.0",
        download = { { files = { ["jdtls.tar.gz"] = "x" } } },
      },
    }
    fresh.adjust_catalog({ { name = "outro", source = {} }, spec })
    return spec.source.id:match("@(.*)$"), spec.source.download[1].files["jdtls.tar.gz"]
  end
  local id, url = catalog("21.0.13")
  ok(id == "v1.61.0" and url:find("milestones/1.61.0/", 1, true), "Java 21: a última versão que roda nele", url)
  -- numa máquina nova o catálogo é lido dentro de um evento do libuv
  local tools = require("custom.codigo.ferramentas_de_linguagem")
  local good, err
  local timer = vim.uv.new_timer()
  timer:start(0, 0, function()
    local spec = { name = "jdtls", source = { id = "x@v1", download = { { files = {} } } } }
    good, err = pcall(tools.adjust_catalog, { spec })
    good = good and spec.source.id == "x@v1.61.0"
    timer:close()
  end)
  H.wait(function()
    return good ~= nil
  end, 2000)
  ok(good, "funciona também dentro de um evento do libuv (1ª abertura)", err)
  id, url = catalog("25.0.1")
  ok(id == "v1.64.0" and url == "x", "Java 25: a do catálogo do Mason")
  package.loaded["custom.codigo.ferramentas_de_linguagem"] = F
  vim.env.JAVA_HOME = before
end

section("Ferramentas: a tela")
pc({ "npm" }, function()
  local lines, items = F.lines()
  local text = table.concat(lines, "\n")
  ok(text:find("✗ zls", 1, true) and text:find("precisa de zig", 1, true), "diz o programa que falta")
  ok(vim.tbl_count(items) > #F.languages, "cada ferramenta é um item")
end)
