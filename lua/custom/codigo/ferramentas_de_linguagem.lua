------------------------------------------------------------------
-- FERRAMENTAS DE LINGUAGEM (:Ferramentas): qual servidor (LSP), formatador e
-- linter cada linguagem usa, em ordem de preferência, e quando o Mason instala.
-- Máquina nova: nada a fazer, tudo sai desta tabela.
--
-- QUANDO INSTALA (nivel)
--   "sempre"      na 1ª abertura do Neovim
--   "linguagem"   na abertura, se a linguagem existe neste PC (`tem`); senão, ao abrir um arquivo
--   "abrir"       só quando você abre o 1º arquivo desse tipo
--
-- QUAL USA (ordem da lista)
--   lsp     o 1º que dá para instalar aqui; os outros são reserva e ficam desligados
--   junto   servidores que trabalham ao lado do principal
--   fmt     o 1º disponível (`todos = true`: roda todos, em sequência)
--   lint    todos da lista
--
-- Cada ferramenta: { "nome no plugin", pkg = pacote do Mason (false = vem com a linguagem),
--   precisa = programa sem o qual ela não instala ou não roda,
--   projeto = { arquivos }: só entra se o projeto tiver um deles, e quem instala é o projeto,
--   bin = executável, conf = ajustes do servidor (ou do formatador, ou do linter) }
--
-- SUA PREFERÊNCIA, sem mexer aqui, em lua/config/options.lua:
--   vim.g.ferramentas = { python = { lsp = "basedpyright", fmt = "black" }, kotlin = false }
------------------------------------------------------------------
local M = {}
local O = require("custom.base.sistema_operacional")
local notify = require("custom.base.avisos_e_perguntas").notifier("Ferramentas")

local PY = O.is_win and "python" or "python3"
local BIOME = { "biome.json", "biome.jsonc", ".biome.json", ".biome.jsonc" }
local function web(extra)
  return vim.list_extend({ { "biome", projeto = BIOME }, { "prettier", precisa = "npm" } }, extra or {})
end
-- o ty já mostra a documentação (K): o ruff cuida só de lint e correções
local ruff = {
  "ruff",
  conf = {
    on_attach = function(client)
      client.server_capabilities.hoverProvider = false
    end,
  },
}

-- O sqlfluff não roda sem saber o dialeto. O do projeto (.sqlfluff) manda; sem ele,
-- vale o do tipo do arquivo.
local function sql_dialect(buf)
  local file = vim.api.nvim_buf_get_name(buf)
  if file ~= "" and vim.fs.root(file, ".sqlfluff") then
    return "--nocolor" -- nada a acrescentar
  end
  return "--dialect=" .. (({ mysql = "mysql", plsql = "oracle" })[vim.bo[buf].filetype] or "ansi")
end
local sqlfluff = {
  fmt = {
    require_cwd = false,
    args = function(_, ctx)
      return { "format", sql_dialect(ctx.buf), "--stdin-filename", "$FILENAME", "-" }
    end,
  },
  lint = {
    args = {
      "lint",
      "--format=json",
      function()
        return sql_dialect(0)
      end,
      "-",
    },
  },
}

-- Arquivo .php avulso: sem regras, o php-cs-fixer dá erro e ainda cria
-- .php-cs-fixer.dist.php e .gitignore na pasta
local PHP_CONF = { "composer.json", ".php-cs-fixer.php", ".php-cs-fixer.dist.php" }
local php_cs_fixer = {
  args = function(_, ctx)
    if vim.fs.root(ctx.dirname, PHP_CONF) then
      return { "fix", "$FILENAME" }
    end
    return { "fix", "--rules=@PSR12", "--using-cache=no", "$FILENAME" }
  end,
}

-- Sem pasta de projeto o phpactor cai: num arquivo avulso, vale a pasta dele
-- (menos a pasta pessoal, que ele leria inteira)
local phpactor = {
  workspace_required = false,
  root_dir = function(buf, on_dir)
    local dir = vim.fs.dirname(vim.fs.normalize(vim.api.nvim_buf_get_name(buf)))
    local root = vim.fs.root(buf, { ".git", "composer.json", ".phpactor.json", ".phpactor.yml" })
    if root or dir ~= vim.fs.normalize(vim.uv.os_homedir()) then
      on_dir(root or dir)
    end
  end,
}

-- compila as cores (tree-sitter) das linguagens que não vêm prontas
M.always = { "tree-sitter-cli" }

---@class Ferramenta
---@field [1] string
---@field pkg? string|false
---@field precisa? string
---@field projeto? string[]
---@field bin? string
---@field conf? table
---@field quando? fun(file:string):boolean
---@field externo? boolean quem liga o servidor é outro plugin (nvim-jdtls, extra do LazyVim)

---@class Linguagem
---@field id string
---@field nome string
---@field ft string[]
---@field ft_fmt? string[] tipos que o formatador entende (padrão: ft)
---@field ft_lint? string[] tipos que o linter entende (padrão: ft)
---@field nivel "sempre"|"linguagem"|"abrir"
---@field tem? string[]
---@field lsp? Ferramenta[]
---@field junto? Ferramenta[]
---@field fmt? Ferramenta[]|{todos?:boolean}
---@field lint? Ferramenta[]
---@field parser? string[]
---@field apoio? Ferramenta[] programas que o servidor usa por conta própria
---@field raiz? string[] arquivos que identificam o projeto, quando o tipo do arquivo não basta
---@field raiz_ft? string[]

-- stylua: ignore
---@type Linguagem[]
M.languages = {
  -- sempre ---------------------------------------------------------
  { id = "lua", nome = "Lua", ft = { "lua" }, nivel = "sempre",
    lsp = { { "lua_ls", pkg = "lua-language-server" }, { "emmylua_ls" } },
    fmt = { { "stylua" } } },
  { id = "shell", nome = "Shell", ft = { "sh", "bash" }, nivel = "sempre",
    -- o bashls roda o shellcheck sozinho: no nvim-lint também, cada aviso sairia em dobro
    lsp = { { "bashls", pkg = "bash-language-server", precisa = "npm" } },
    apoio = { { "shellcheck" } },
    fmt = { { "shfmt" } } },
  { id = "json", nome = "JSON", ft = { "json", "jsonc", "json5" }, nivel = "sempre",
    lsp = { { "jsonls", pkg = "json-lsp", precisa = "npm" } },
    fmt = web() },
  { id = "yaml", nome = "YAML e GitHub Actions", ft = { "yaml" }, nivel = "sempre",
    lsp = { { "yamlls", pkg = "yaml-language-server", precisa = "npm" } },
    fmt = { { "prettier", precisa = "npm" }, { "yamlfmt" } },
    lint = { { "actionlint", quando = function(file) return file:find("/%.github/workflows/") ~= nil end } } },
  { id = "toml", nome = "TOML", ft = { "toml" }, nivel = "sempre",
    lsp = { { "tombi" }, { "taplo" } },
    fmt = { { "tombi" }, { "taplo" } } },
  { id = "web", nome = "JavaScript e TypeScript", nivel = "sempre",
    ft = { "javascript", "javascriptreact", "typescript", "typescriptreact" },
    -- o servidor nativo do TypeScript 7 (tsc) ainda não atende Vue, Svelte e Angular
    lsp = { { "vtsls", precisa = "npm" }, { "ts_ls", pkg = "typescript-language-server", precisa = "npm" } },
    junto = { { "eslint", pkg = "eslint-lsp", precisa = "npm" } },
    fmt = web() },
  { id = "html", nome = "HTML", ft = { "html" }, nivel = "sempre",
    lsp = { { "html", pkg = "html-lsp", precisa = "npm" } },
    junto = { { "emmet_language_server", pkg = "emmet-language-server", precisa = "npm" } },
    fmt = { { "prettier", precisa = "npm" } } },
  { id = "css", nome = "CSS e Tailwind", ft = { "css", "scss", "less" }, nivel = "sempre",
    lsp = { { "cssls", pkg = "css-lsp", precisa = "npm" } },
    junto = { { "tailwindcss", pkg = "tailwindcss-language-server", precisa = "npm" } },
    fmt = { { "prettier", precisa = "npm" } },
    lint = { { "stylelint", projeto = { ".stylelintrc", ".stylelintrc.json", ".stylelintrc.yml", "stylelint.config.js", "stylelint.config.mjs" } } } },
  { id = "cpp", nome = "C e C++", ft = { "c", "cpp" }, nivel = "sempre",
    -- formata (.clang-format) e faz o lint (clang-tidy) sem outro programa
    lsp = { { "clangd" } } },
  { id = "cmake", nome = "CMake", ft = { "cmake" }, nivel = "sempre",
    lsp = { { "neocmake", pkg = "neocmakelsp" } },
    fmt = { { "gersemi", precisa = PY }, { "cmake_format", pkg = "cmakelang", bin = "cmake-format", precisa = PY } },
    lint = { { "cmakelint", precisa = PY } } },
  { id = "sql", nome = "SQL", ft = { "sql", "mysql", "plsql" }, nivel = "sempre",
    fmt = { { "sqlfluff", precisa = PY, conf = sqlfluff.fmt }, { "sqruff" } },
    lint = { { "sqlfluff", precisa = PY, conf = sqlfluff.lint } } },
  -- os extras do LazyVim procuram estes dois em toda abertura, e avisam se faltarem
  { id = "svelte", nome = "Svelte", ft = { "svelte" }, nivel = "sempre",
    lsp = { { "svelte", pkg = "svelte-language-server", precisa = "npm" } } }, -- formata pelo servidor
  { id = "angular", nome = "Angular", ft = { "htmlangular" }, nivel = "sempre",
    raiz = { "angular.json", "nx.json" }, raiz_ft = { "typescript", "html" },
    lsp = { { "angularls", pkg = "angular-language-server", precisa = "npm" } },
    fmt = { { "prettier", precisa = "npm" } } },

  -- quando a linguagem existe no PC ----------------------------------
  { id = "python", nome = "Python", ft = { "python" }, nivel = "linguagem", tem = { "python3", "python" },
    -- medido nesta config: mesmos erros e recursos, 1º aviso em 0,1 s (basedpyright 1,4 s) e metade da memória
    lsp = { { "ty", precisa = PY }, { "basedpyright", precisa = PY }, { "pyright", precisa = "npm" } },
    junto = { ruff },
    fmt = { { "ruff_format", pkg = "ruff", bin = "ruff" }, { "black", precisa = PY } } },
  { id = "go", nome = "Go", ft = { "go", "gomod", "gowork" }, ft_fmt = { "go" }, ft_lint = { "go" }, nivel = "linguagem", tem = { "go" },
    lsp = { { "gopls", precisa = "go" } },
    fmt = { { "goimports", precisa = "go" }, { "gofumpt", precisa = "go" }, todos = true },
    lint = { { "golangcilint", pkg = "golangci-lint", bin = "golangci-lint", precisa = "go" } } },
  { id = "rust", nome = "Rust", ft = { "rust" }, nivel = "linguagem", tem = { "cargo" }, parser = { "rust", "ron" },
    lsp = { { "rust_analyzer", pkg = "rust-analyzer", precisa = "cargo", conf = function()
      -- o lint é o clippy, quando instalado (rustup component add clippy)
      return { settings = { ["rust-analyzer"] = { check = { command = O.has("cargo-clippy") and "clippy" or "check" } } } }
    end } },
    fmt = { { "rustfmt", pkg = false, precisa = "cargo" } } },
  { id = "zig", nome = "Zig", ft = { "zig" }, nivel = "linguagem", tem = { "zig" }, parser = { "zig" },
    lsp = { { "zls", precisa = "zig" } },
    fmt = { { "zigfmt", pkg = false, bin = "zig" } } },
  { id = "java", nome = "Java", ft = { "java" }, nivel = "linguagem", tem = { "java" },
    lsp = { { "jdtls", externo = true, precisa = "java" } } }, -- formata e avisa sozinho (lua/plugins/java.lua)
  { id = "php", nome = "PHP e Laravel", ft = { "php" }, nivel = "linguagem", tem = { "php" },
    -- o intelephense cobra por renomear e outros recursos: fica de reserva
    lsp = { { "phpactor", precisa = "php", conf = phpactor }, { "intelephense", precisa = "npm" } },
    fmt = { { "pint", projeto = { "vendor/bin/pint" } }, { "php_cs_fixer", pkg = "php-cs-fixer", bin = "php-cs-fixer", precisa = "php", conf = php_cs_fixer } },
    lint = { { "phpcs", precisa = "php" }, { "phpstan", projeto = { "phpstan.neon", "phpstan.neon.dist", "phpstan.dist.neon" } } } },
  { id = "docker", nome = "Docker", ft = { "dockerfile", "yaml.docker-compose" }, ft_lint = { "dockerfile" }, nivel = "linguagem", tem = { "docker", "podman" },
    lsp = { { "dockerls", pkg = "dockerfile-language-server", precisa = "npm" } },
    junto = { { "docker_compose_language_service", pkg = "docker-compose-language-service", precisa = "npm" } },
    lint = { { "hadolint" } } },
  { id = "terraform", nome = "Terraform", ft = { "terraform", "terraform-vars", "tf" }, nivel = "linguagem", tem = { "terraform", "tofu" },
    lsp = { { "terraformls", pkg = "terraform-ls", precisa = "terraform" }, { "tofu_ls", pkg = "tofu-ls", precisa = "tofu" } },
    junto = { { "tflint" } },
    fmt = { { "terraform_fmt", pkg = false, bin = "terraform" }, { "tofu_fmt", pkg = false, bin = "tofu" } },
    lint = { { "terraform_validate", pkg = false, bin = "terraform", precisa = "terraform" } } },
  { id = "helm", nome = "Helm", ft = { "helm" }, nivel = "linguagem", tem = { "helm" },
    lsp = { { "helm_ls", pkg = "helm-ls", externo = true } } },
  { id = "r", nome = "R", ft = { "r" }, nivel = "linguagem", tem = { "R" }, parser = { "r" },
    lsp = { { "r_language_server", pkg = "r-languageserver", precisa = "R" } },
    junto = { { "air" } },
    fmt = { { "air" } } },
  { id = "julia", nome = "Julia", ft = { "julia" }, nivel = "linguagem", tem = { "julia" }, parser = { "julia" },
    lsp = { { "julials", pkg = "julia-lsp", precisa = "julia" } } }, -- formata pelo servidor

  -- só ao abrir um arquivo -------------------------------------------
  { id = "markdown", nome = "Markdown", ft = { "markdown" }, nivel = "abrir",
    lsp = { { "marksman" }, { "markdown_oxide", pkg = "markdown-oxide" } },
    fmt = { { "prettier", precisa = "npm" } },
    -- as regras são de estilo: só vale onde o projeto escolheu as dele
    lint = { { "markdownlint-cli2", projeto = { ".markdownlint-cli2.jsonc", ".markdownlint-cli2.yaml", ".markdownlint.json", ".markdownlint.jsonc", ".markdownlint.yaml" } } } },
  { id = "vue", nome = "Vue", ft = { "vue" }, nivel = "abrir", parser = { "vue" },
    lsp = { { "vue_ls", pkg = "vue-language-server", precisa = "npm" } }, -- com o vtsls: veja M.vtsls_vue
    fmt = web() },
  { id = "blade", nome = "Blade", ft = { "blade" }, nivel = "abrir",
    fmt = { { "blade-formatter", precisa = "npm" } } },
  { id = "xml", nome = "XML", ft = { "xml" }, nivel = "abrir", lsp = { { "lemminx" } } },
  { id = "kotlin", nome = "Kotlin", ft = { "kotlin" }, nivel = "abrir", parser = { "kotlin" },
    lsp = { { "kotlin_lsp", pkg = "kotlin-lsp" }, { "kotlin_language_server", pkg = "kotlin-language-server", precisa = "java" } },
    fmt = { { "ktlint", precisa = "java" }, { "ktfmt", precisa = "java" } },
    lint = { { "ktlint", precisa = "java" } } },
  { id = "prisma", nome = "Prisma", ft = { "prisma" }, nivel = "abrir", parser = { "prisma" },
    lsp = { { "prismals", pkg = "prisma-language-server", precisa = "npm" } } },
  { id = "glsl", nome = "GLSL (OpenGL e Vulkan)", ft = { "glsl" }, nivel = "abrir", parser = { "glsl" },
    lsp = { { "glsl_analyzer" } } },
  { id = "asm", nome = "Assembly", ft = { "asm" }, nivel = "abrir", parser = { "asm" },
    lsp = { { "asm_lsp", pkg = "asm-lsp", precisa = "cargo" } } },
}

---------------------------------------------------------------
-- Escolhas
---------------------------------------------------------------
--- pacote do Mason (nil = não é o Mason quem instala)
function M.package(tool)
  if tool.pkg == false or tool.projeto then
    return nil
  end
  return tool.pkg or tool[1]
end

function M.installed(pkg)
  return vim.uv.fs_stat(vim.fn.stdpath("data") .. "/mason/packages/" .. pkg) ~= nil
end

local function can_use(tool)
  return not tool.precisa or O.has(tool.precisa)
end

--- a preferência da pessoa (vim.g.ferramentas) para uma linguagem; false = desligada
local function wish(lang)
  local all = vim.g.ferramentas
  if type(all) == "table" then
    return all[lang.id]
  end
end

--- a lista com a escolha da pessoa na frente
local function ordered(lang, kind)
  local list = lang[kind] or {}
  local w = wish(lang)
  local first = type(w) == "table" and w[kind]
  if not first then
    return list
  end
  local out = { todos = false }
  for _, t in ipairs(list) do
    table.insert(out, t[1] == first and 1 or #out + 1, t)
  end
  if not (out[1] and out[1][1] == first) then
    notify(
      ("%s: “%s” não está entre as opções de %s (veja :Ferramentas)"):format(lang.nome, first, kind),
      vim.log.levels.WARN
    )
  end
  return out
end

--- a 1ª da lista que dá para usar neste PC (as do projeto não contam: são dele)
local function pick(list)
  for _, t in ipairs(list) do
    if not t.projeto and can_use(t) then
      return t
    end
  end
end

--- a linguagem existe neste PC (ou é das que valem sempre)?
function M.active(lang)
  if lang.nivel == "sempre" then
    return true
  elseif lang.nivel == "abrir" then
    return false
  end
  for _, bin in ipairs(lang.tem) do
    if O.has(bin) then
      return true
    end
  end
  return false
end

--- O que uma linguagem usa neste PC
---@return {lsp?:Ferramenta, junto:Ferramenta[], fmt:Ferramenta[], lint:Ferramenta[], pacotes:string[], falta:Ferramenta[]}
function M.plan(lang)
  local p = { junto = lang.junto or {}, fmt = ordered(lang, "fmt"), lint = lang.lint or {}, pacotes = {}, falta = {} }
  local seen = {}
  local function want(tool)
    local pkg = tool and M.package(tool)
    if not pkg or seen[pkg] then
      return
    end
    seen[pkg] = true
    if can_use(tool) then
      p.pacotes[#p.pacotes + 1] = pkg
    else
      p.falta[#p.falta + 1] = tool
    end
  end
  local lsp = ordered(lang, "lsp")
  p.lsp = pick(lsp)
  want(p.lsp or lsp[1])
  for _, t in ipairs(p.fmt.todos and p.fmt or { pick(p.fmt) or p.fmt[1] }) do
    want(t)
  end
  for _, list in ipairs({ p.junto, p.lint, lang.apoio or {} }) do
    for _, t in ipairs(list) do
      want(t)
    end
  end
  return p
end

--- linguagens ligadas (sem as que a pessoa desligou)
function M.enabled()
  return vim.tbl_filter(function(lang)
    return wish(lang) ~= false
  end, M.languages)
end

--- pacotes instalados na abertura: { [pacote] = true }
function M.startup_packages()
  local set = {}
  for _, pkg in ipairs(M.always) do
    set[pkg] = true
  end
  for _, lang in ipairs(M.enabled()) do
    if M.active(lang) then
      for _, pkg in ipairs(M.plan(lang).pacotes) do
        set[pkg] = true
      end
    end
  end
  return set
end

--- pacotes que são só reserva (de linguagens ligadas): não instalar sozinho
function M.spare_packages()
  local used, spare = {}, {}
  for _, lang in ipairs(M.enabled()) do
    for _, pkg in ipairs(M.plan(lang).pacotes) do
      used[pkg] = true
    end
  end
  for _, lang in ipairs(M.enabled()) do
    for _, kind in ipairs({ "lsp", "fmt" }) do
      for _, t in ipairs(lang[kind] or {}) do
        local pkg = M.package(t)
        if pkg and not used[pkg] then
          spare[pkg] = true
        end
      end
    end
  end
  return spare
end

---------------------------------------------------------------
-- Ligação com os plugins (lua/plugins/formatacao.lua)
---------------------------------------------------------------
--- o vtsls entende .vue pelo plugin que vem com o vue-language-server
function M.vtsls_vue()
  if not M.installed("vue-language-server") then
    return nil
  end
  return {
    name = "@vue/typescript-plugin",
    location = vim.fn.stdpath("data") .. "/mason/packages/vue-language-server/node_modules/@vue/language-server",
    languages = { "vue" },
    configNamespace = "typescript",
    enableForWorkspaceTypeScriptVersions = true,
  }
end

local function add_vue(vtsls)
  local plugin = M.vtsls_vue()
  if not (plugin and vtsls and vtsls.filetypes) or vim.tbl_contains(vtsls.filetypes, "vue") then
    return
  end
  table.insert(vtsls.filetypes, "vue")
  local path = { "settings", "vtsls", "tsserver", "globalPlugins" }
  local list = vim.list_extend({}, vim.tbl_get(vtsls, unpack(path)) or {})
  list[#list + 1] = plugin
  vtsls.settings =
    vim.tbl_deep_extend("force", vtsls.settings or {}, { vtsls = { tsserver = { globalPlugins = list } } })
end

--- Servidores do nvim-lspconfig: liga o escolhido e desliga as reservas.
--- `mason = false`: quem instala é M.ensure. Pelo mason-lspconfig, a 1ª abertura de uma
--- máquina nova não baixaria nenhum, porque o catálogo do Mason ainda não chegou.
function M.servers(servers)
  local function enable(tool)
    local name = tool[1]
    if tool.externo then
      if type(servers[name]) == "table" then
        servers[name].mason = false
      end
      return
    end
    local conf = type(tool.conf) == "function" and tool.conf() or tool.conf or {}
    local base = type(servers[name]) == "table" and servers[name] or {}
    servers[name] = vim.tbl_deep_extend("force", base, conf)
    servers[name].enabled = true
    servers[name].mason = false
  end
  for _, lang in ipairs(M.languages) do
    local on = wish(lang) ~= false
    local plan = M.plan(lang)
    for _, t in ipairs(lang.lsp or {}) do
      if not t.externo and not (on and t == plan.lsp) then
        servers[t[1]] = { enabled = false }
      end
    end
    if on then
      if plan.lsp then
        enable(plan.lsp)
      end
      for _, t in ipairs(plan.junto) do
        enable(t)
      end
    end
  end
  add_vue(servers.vtsls)
end

--- completa a lista do Mason; tira dela o que aqui é só reserva
function M.ensure(list)
  local spare, seen, out = M.spare_packages(), {}, {}
  local function add(pkg)
    if not seen[pkg] and not spare[pkg] then
      seen[pkg] = true
      out[#out + 1] = pkg
    end
  end
  for _, pkg in ipairs(list or {}) do
    add(pkg)
  end
  local mine = vim.tbl_keys(M.startup_packages())
  table.sort(mine)
  for _, pkg in ipairs(mine) do
    add(pkg)
  end
  return out
end

local function in_project(tool, dir)
  return vim.fs.root(dir, tool.projeto) ~= nil
end

--- conform.nvim: formatadores por tipo de arquivo, na ordem da tabela
function M.formatters(opts)
  opts.formatters_by_ft = opts.formatters_by_ft or {}
  opts.formatters = opts.formatters or {}
  for _, lang in ipairs(M.enabled()) do
    local list = M.plan(lang).fmt
    if #list > 0 then
      local names = { stop_after_first = not list.todos or nil }
      for _, t in ipairs(list) do -- ipairs: a lista também leva o campo `todos`
        names[#names + 1] = t[1]
      end
      for _, ft in ipairs(lang.ft_fmt or lang.ft) do
        opts.formatters_by_ft[ft] = names
      end
      for _, t in ipairs(list) do
        if t.conf then
          opts.formatters[t[1]] = t.conf
        end
        if t.projeto then
          opts.formatters[t[1]] = vim.tbl_extend("force", opts.formatters[t[1]] or {}, {
            condition = function(_, ctx)
              return in_project(t, ctx.dirname)
            end,
          })
        end
      end
    end
  end
end

--- nvim-lint: linters por tipo de arquivo; o que não está instalado fica calado em vez de dar erro
function M.linters(opts)
  opts.linters_by_ft = opts.linters_by_ft or {}
  opts.linters = opts.linters or {}
  for _, lang in ipairs(M.enabled()) do
    -- os que vêm com a linguagem (pkg = false) só entram se ela estiver instalada
    local list = vim.tbl_filter(function(t)
      return t.pkg ~= false or can_use(t)
    end, lang.lint or {})
    for _, ft in ipairs(lang.lint and (lang.ft_lint or lang.ft) or {}) do
      opts.linters_by_ft[ft] = vim.tbl_map(function(t)
        return t[1]
      end, list)
    end
    for _, t in ipairs(lang.lint or {}) do
      local name = t[1]
      local function condition(ctx)
        local file = vim.fs.normalize(ctx.filename)
        if (t.quando and not t.quando(file)) or (t.projeto and not in_project(t, ctx.dirname)) then
          return false
        end
        local def = require("lint").linters[name]
        local cmd = type(def) == "table" and def.cmd or nil
        cmd = type(cmd) == "function" and cmd() or cmd or t.bin or name
        return vim.fn.executable(cmd) == 1
      end
      if t.pkg ~= false then -- alguns desses são função no nvim-lint, e uma tabela aqui a trocaria
        opts.linters[name] = vim.tbl_extend("force", opts.linters[name] or {}, t.conf or {}, { condition = condition })
      end
    end
  end
end

--- parsers do tree-sitter das linguagens que existem neste PC
function M.parsers(list)
  for _, lang in ipairs(M.enabled()) do
    if lang.parser and M.active(lang) then
      vim.list_extend(list, lang.parser)
    end
  end
  return list
end

---------------------------------------------------------------
-- Instalar
---------------------------------------------------------------
-- Do 1.62 em diante o jdtls só roda no Java 25; no 21, a última é esta (testado).
M.jdtls_java21 = { version = "1.61.0", file = "jdt-language-server-1.61.0-202609031315.tar.gz" }

--- versão do Java que o jdtls vai usar (JAVA_HOME, depois o PATH); nil = não descobriu
function M.java_major()
  local home = vim.env.JAVA_HOME
  local exe = home and home ~= "" and (home .. "/bin/java" .. (O.is_win and ".exe" or "")) or nil
  if not exe or not vim.uv.fs_stat(exe) then
    exe = vim.fn.exepath("java")
  end
  if exe == "" then
    return nil
  end
  -- o arquivo `release` do JDK responde sem abrir a JVM
  local real = vim.fs.normalize(vim.uv.fs_realpath(exe) or exe)
  local ok, lines = pcall(vim.fn.readfile, vim.fs.dirname(vim.fs.dirname(real)) .. "/release")
  local text = ok and table.concat(lines, "\n"):match('JAVA_VERSION="([^"]+)"')
  if not text then -- o `java` do macOS é só um atalho, sem esse arquivo ao lado
    local ran, job = pcall(vim.system, { exe, "-version" }, { text = true })
    local res = ran and job:wait(5000) or {}
    text = ((res.stderr or "") .. (res.stdout or "")):match('version "([^"]+)"')
  end
  return text and tonumber(text:match("^1%.(%d+)") or text:match("^%d+"))
end

local java -- uma leitura por sessão
--- Lê a versão do Java. Chamar ANTES de o Mason ler o catálogo: numa máquina nova ele o lê
--- assim que termina de baixar, dentro de um evento do libuv, onde vim.fn e vim.env dão erro
--- (e o erro parava a instalação de tudo).
function M.read_java()
  if java == nil and not vim.in_fast_event() then
    java = M.java_major() or false
  end
  return java
end

local function old_java()
  local major = M.read_java()
  return major and major < 25
end

--- Catálogo do Mason, ao ser lido: num Java antigo o jdtls passa a ser o que roda nele
---@param specs table[]
function M.adjust_catalog(specs)
  for _, spec in ipairs(specs) do
    if spec.name == "jdtls" and type(spec.source) == "table" and type(spec.source.download) == "table" then
      if old_java() then
        local pin = M.jdtls_java21
        spec.source.id = (spec.source.id or ""):gsub("@.*$", "@v" .. pin.version)
        for _, item in ipairs(spec.source.download) do
          item.files["jdtls.tar.gz"] = ("https://download.eclipse.org/jdtls/milestones/%s/%s"):format(
            pin.version,
            pin.file
          )
        end
      end
      break
    end
  end
  return specs
end

--- o jdtls instalado é novo demais para o Java daqui?
function M.jdtls_too_new()
  local path = vim.fn.stdpath("data") .. "/mason/packages/jdtls/mason-receipt.json"
  local ok, lines = pcall(vim.fn.readfile, path)
  local version = ok and table.concat(lines):match("eclipse%.jdt%.ls@v([%d.]+)")
  return version ~= nil and vim.version.gt(version, M.jdtls_java21.version) and old_java() or false
end

--- A Eclipse apaga os builds do jdtls depois de algumas semanas, e o catálogo do Mason
--- aponta para um deles. A versão final fica para sempre em milestones/.
---@param url string endereço que falhou
---@param latest string conteúdo de milestones/<versão>/latest.txt
function M.jdtls_url(url, latest)
  local file = vim.trim(latest or "")
  local base = url:match("^(https://download%.eclipse%.org/jdtls/)snapshots/")
  local version = file:match("^jdt%-language%-server%-(%d+%.%d+%.%d+)%-%d+%.tar%.gz$")
  return base and version and (base .. "milestones/" .. version .. "/" .. file) or nil
end

local rescue -- nil = não tentou; lista = esperando; booleano = resultado
--- jdtls falhou: tenta uma vez pelo endereço permanente → cb(deu_certo)
function M.rescue_jdtls(pkg, cb)
  if type(rescue) == "boolean" then
    return cb(rescue)
  elseif rescue then
    rescue[#rescue + 1] = cb
    return
  end
  rescue = { cb }
  local function finish(good)
    local waiting = rescue
    rescue = good
    for _, fn in ipairs(waiting) do
      fn(good)
    end
  end
  local source = pkg.spec.source or {}
  local version = (source.id or ""):match("@v?([%d.]+)$")
  if not version or type(source.download) ~= "table" then
    return finish(false)
  end
  local list = "https://download.eclipse.org/jdtls/milestones/" .. version .. "/latest.txt"
  local ran = pcall(
    vim.system,
    { "curl", "-fsSL", "-m", "20", list },
    { text = true },
    vim.schedule_wrap(function(res)
      local changed = false
      for _, item in ipairs(source.download) do
        local url = res.code == 0 and M.jdtls_url(item.files["jdtls.tar.gz"] or "", res.stdout)
        if url then
          item.files["jdtls.tar.gz"], changed = url, true
        end
      end
      if not changed or pkg:is_installing() then
        return finish(false)
      end
      pkg:install(
        {},
        vim.schedule_wrap(function(good)
          finish(good)
        end)
      )
    end)
  )
  if not ran then
    finish(false)
  end
end

--- a mesma saída quando quem instala é o próprio Mason, na abertura
function M.watch_mason()
  local ok, registry = pcall(require, "mason-registry")
  if ok and not M.watching then
    M.watching = true
    registry:on(
      "package:install:failed",
      vim.schedule_wrap(function(pkg)
        if pkg.name == "jdtls" then
          M.rescue_jdtls(pkg, function() end)
        end
      end)
    )
  end
end

--- instala pelo Mason o que falta de `pkgs` → cb(instalados, falharam)
function M.install(pkgs, cb)
  local ok, registry = pcall(require, "mason-registry")
  if not ok then
    return cb({}, pkgs)
  end
  registry.refresh(vim.schedule_wrap(function()
    local good, bad, left = {}, {}, #pkgs
    local done
    function done(name, fine)
      if name == "jdtls" and not fine and rescue ~= false then
        return M.rescue_jdtls(registry.get_package(name), function(saved)
          done(name, saved)
        end)
      end
      table.insert(fine and good or bad, name)
      left = left - 1
      if left == 0 then
        cb(good, bad)
      end
    end
    if left == 0 then
      return cb(good, bad)
    end
    for _, name in ipairs(pkgs) do
      local found, pkg = pcall(registry.get_package, name)
      if not found then
        done(name, false)
      elseif pkg:is_installed() and not (name == "jdtls" and M.jdtls_too_new()) then
        done(name, true)
      elseif pkg:is_installing() then
        pkg:once(
          "install:success",
          vim.schedule_wrap(function()
            done(name, true)
          end)
        )
        pkg:once(
          "install:failed",
          vim.schedule_wrap(function()
            done(name, false)
          end)
        )
      else
        local started = pcall(
          pkg.install,
          pkg,
          { force = pkg:is_installed() },
          vim.schedule_wrap(function(success)
            done(name, success)
          end)
        )
        if not started then
          done(name, false)
        end
      end
    end
  end))
end

local function missing(pkgs)
  return vim.tbl_filter(function(pkg)
    return not M.installed(pkg) or (pkg == "jdtls" and M.jdtls_too_new())
  end, pkgs)
end

--- "asm-lsp (precisa de cargo)"
local function why(tools)
  return table.concat(
    vim.tbl_map(function(t)
      return ("%s (precisa de %s)"):format(M.package(t), t.precisa)
    end, tools),
    ", "
  )
end

--- o Vue chegou com o vtsls já rodando: ele só lê o plugin ao subir
local function restart_vtsls()
  local conf = vim.lsp.config.vtsls
  if conf and vim.lsp.is_enabled("vtsls") then
    conf = vim.deepcopy(conf)
    add_vue(conf)
    vim.lsp.config("vtsls", { filetypes = conf.filetypes, settings = conf.settings })
    vim.lsp.enable("vtsls", false)
    vim.lsp.enable("vtsls")
  end
end

--- linguagens de um buffer (o Angular é reconhecido pela pasta, não pelo tipo do arquivo)
function M.for_buffer(buf)
  local ft, file = vim.bo[buf].filetype, vim.api.nvim_buf_get_name(buf)
  return vim.tbl_filter(function(lang)
    if vim.tbl_contains(lang.ft, ft) then
      return true
    end
    return lang.raiz ~= nil
      and file ~= ""
      and vim.tbl_contains(lang.raiz_ft, ft)
      and vim.fs.root(file, lang.raiz) ~= nil
  end, M.enabled())
end

local tried = {} -- uma tentativa por linguagem por sessão
--- 1º arquivo de uma linguagem: instala o que falta dela
function M.on_open(buf)
  if not vim.api.nvim_buf_is_valid(buf) or vim.bo[buf].buftype ~= "" then
    return
  end
  for _, lang in ipairs(M.for_buffer(buf)) do
    if not tried[lang.id] then
      tried[lang.id] = true
      local plan = M.plan(lang)
      local pkgs = missing(plan.pacotes)
      if #pkgs > 0 then
        notify(("%s: instalando %s (só na 1ª vez)"):format(lang.nome, table.concat(pkgs, ", ")))
        M.install(pkgs, function(_, bad)
          if #bad > 0 then
            notify(
              ("%s: não instalou %s. Veja o motivo em :MasonLog; tento de novo na próxima vez que abrir o Neovim"):format(
                lang.nome,
                table.concat(bad, ", ")
              ),
              vim.log.levels.WARN
            )
          elseif lang.id == "vue" then
            restart_vtsls()
          end
          -- o linter chegou depois do arquivo: sem isto só rodaria no próximo salvamento
          if vim.api.nvim_buf_is_valid(buf) then
            vim.api.nvim_buf_call(buf, function()
              pcall(vim.api.nvim_exec_autocmds, "BufReadPost", { group = "nvim-lint", buffer = buf, modeline = false })
            end)
          end
        end)
      end
      if #plan.falta > 0 then
        notify(("%s: falta %s. :DevCheck mostra como instalar"):format(lang.nome, why(plan.falta)))
      end
      if lang.parser and not M.active(lang) then
        M.install(M.always, function()
          local ok, ts = pcall(require, "nvim-treesitter")
          if ok and ts.install then
            pcall(ts.install, lang.parser)
          end
        end)
      end
    end
  end
end

--- :Ferramentas! → instala agora o que falta e espera (bom para preparar uma máquina):
---   nvim --headless "+Ferramentas!" +qa
---@param all boolean também as linguagens que só instalam ao abrir
function M.install_now(all)
  local want, seen = missing(M.always), {}
  for _, lang in ipairs(M.enabled()) do
    if all or M.active(lang) then
      for _, pkg in ipairs(missing(M.plan(lang).pacotes)) do
        if not seen[pkg] then
          seen[pkg] = true
          want[#want + 1] = pkg
        end
      end
    end
  end
  if #want == 0 then
    notify("Nada a instalar: está tudo no lugar")
    return true
  end
  notify("Instalando " .. table.concat(want, ", "))
  local result
  M.install(want, function(_, bad)
    result = bad
    if #bad > 0 then
      notify("Não instalou: " .. table.concat(bad, ", ") .. ". Veja :MasonLog", vim.log.levels.ERROR)
    else
      notify("Pronto: " .. #want .. " instalado(s)")
    end
  end)
  if #vim.api.nvim_list_uis() == 0 then
    vim.wait(30 * 60 * 1000, function()
      return result ~= nil
    end, 200)
    return result ~= nil and #result == 0
  end
end

---------------------------------------------------------------
-- Tela
---------------------------------------------------------------
local LEVEL = { sempre = "sempre", linguagem = "com a linguagem", abrir = "ao abrir" }

--- Linhas de :Ferramentas
function M.lines()
  local lines, items, hl = {}, {}, {}
  local function add(text, group, item)
    lines[#lines + 1] = text
    items[#lines] = item
    if group then
      hl[#hl + 1] = { #lines - 1, group }
    end
  end
  add(
    "  Em cada linha, a 1ª ferramenta é a preferida. ✓ instalada · ○ ainda não · ✗ falta um programa",
    "Comment"
  )
  for _, lang in ipairs(M.languages) do
    local off = wish(lang) == false
    local plan = M.plan(lang)
    add("", nil, nil)
    add("  " .. lang.nome, "Title", { lang = lang })
    hl[#hl].direita = off and "desligada" or LEVEL[lang.nivel]
    local function row(tool, role)
      local pkg = M.package(tool)
      local sign, group = "✓", "DiagnosticOk"
      if tool.projeto then
        sign, group, role = "◌", "Comment", role .. ", se o projeto usar"
      elseif not can_use(tool) then
        sign, group, role = "✗", "DiagnosticWarn", role .. " · precisa de " .. tool.precisa
      elseif pkg and not M.installed(pkg) or not pkg and not O.has(tool.bin or tool[1]) then
        sign, group = "○", "Comment"
      end
      add(("  %s %-34s %s"):format(sign, pkg or tool[1], role), group, { lang = lang, pkg = pkg, tool = tool })
    end
    for _, t in ipairs(lang.lsp and ordered(lang, "lsp") or {}) do
      row(t, t == plan.lsp and "servidor (em uso)" or "servidor, reserva")
    end
    for _, t in ipairs(plan.junto) do
      row(t, "servidor, junto do principal")
    end
    local first = pick(plan.fmt)
    for _, t in ipairs(plan.fmt) do
      row(
        t,
        (t == first or plan.fmt.todos) and "formatador (em uso)" or t.projeto and "formatador" or "formatador, reserva"
      )
    end
    for _, t in ipairs(plan.lint) do
      row(t, "linter")
    end
    for _, t in ipairs(lang.apoio or {}) do
      row(t, "linter (usado pelo servidor)")
    end
  end
  return lines, items, hl
end

function M.open()
  require("custom.base.janela_de_lista").view({
    title = "Ferramentas de linguagem",
    width = 100,
    render = function(set)
      set(M.lines())
    end,
    keys = {
      {
        "i",
        function(it, v)
          if not it then
            return
          end
          -- em cima de uma ferramenta: só ela (também serve para uma reserva); no título: a linguagem
          local pkgs = missing(it.tool and { it.pkg } or M.plan(it.lang).pacotes)
          if it.tool and not can_use(it.tool) then
            return notify(why({ it.tool }) .. ": veja :DevCheck", vim.log.levels.WARN)
          elseif #pkgs == 0 then
            return notify("Nada a instalar aqui")
          end
          notify("Instalando " .. table.concat(pkgs, ", "))
          M.install(pkgs, function(_, bad)
            if #bad > 0 then
              notify("Não instalou: " .. table.concat(bad, ", ") .. ". Veja :MasonLog", vim.log.levels.ERROR)
            end
            v.refresh()
          end)
        end,
        "instalar esta",
      },
      {
        "I",
        function()
          M.install_now(false)
        end,
        "instalar as deste PC",
      },
      {
        "m",
        function(_, v)
          v.close()
          vim.cmd("Mason")
        end,
        "Mason",
      },
    },
  })
end

return M
