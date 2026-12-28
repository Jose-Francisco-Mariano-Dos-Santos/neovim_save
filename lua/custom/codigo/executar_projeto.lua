------------------------------------------------------------------
-- RUNNER: executar / compilar / testar o projeto ou o arquivo atual.
--
-- Detecta o projeto pela raiz mais próxima (CMake, Maven, Gradle, Laravel,
-- Go, Cargo, Zig, Julia, Node, Make). Sem projeto, roda o arquivo sozinho conforme o filetype
-- (C/C++ compila com g++/gcc, Java usa "java Arquivo.java", etc.).
-- Tudo roda num terminal do snacks, na raiz do projeto.
------------------------------------------------------------------
local M = {}

local function exists(path)
  return vim.uv.fs_stat(path) ~= nil
end

local function read(path)
  local f = io.open(path, "r")
  if not f then
    return ""
  end
  local s = f:read("*a")
  f:close()
  return s
end

local O = require("custom.base.sistema_operacional") -- Linux / macOS / Windows

--- ./mvnw e ./gradlew (no Windows: mvnw.cmd / gradlew.bat, sem "./")
local function wrapper(root, script, fallback)
  if O.is_win then
    for _, ext in ipairs({ ".cmd", ".bat" }) do
      if exists(root .. "/" .. script .. ext) then
        return script .. ext
      end
    end
    return fallback
  end
  return exists(root .. "/" .. script) and ("./" .. script) or fallback
end

---------------------------------------------------------------
-- Tipos de projeto
---------------------------------------------------------------
---@class RunnerProject
---@field name string
---@field markers string[]
---@field run fun(root:string, s:RunnerSettings):string?
---@field build fun(root:string):string?
---@field compile? fun(root:string):string[] compila fora do terminal (erros → quickfix): <leader>rb e antes do run
---@field prepare? fun(root:string, cb:fun()) pergunta o que falta antes de rodar (ex: classe do Maven)
---@field test fun(root:string):string?
---@field test_file? fun(root:string, file:string):string?
---@field tasks? fun(root:string):string[]

local function node_pm(root)
  if exists(root .. "/pnpm-lock.yaml") then
    return "pnpm"
  elseif exists(root .. "/yarn.lock") then
    return "yarn"
  elseif exists(root .. "/bun.lockb") or exists(root .. "/bun.lock") then
    return "bun"
  end
  return "npm"
end

local function node_scripts(root)
  local ok, pkg = pcall(vim.json.decode, read(root .. "/package.json"))
  return ok and type(pkg) == "table" and pkg.scripts or {}
end

local function node_script(root, names)
  local scripts = node_scripts(root)
  for _, n in ipairs(names) do
    if scripts[n] then
      return node_pm(root) .. " run " .. n
    end
  end
end

local function java_class(file)
  return vim.fn.fnamemodify(file, ":t:r")
end

---------------------------------------------------------------
-- Configurações por projeto (ou arquivo avulso): argumentos, entrada, classe.
-- Salvas em stdpath("state")/projetos.json; a chave é a raiz (ou o arquivo).
---------------------------------------------------------------
---@class RunnerSettings
---@field args? string argumentos do programa
---@field input? string arquivo que vira a entrada (stdin) do programa
---@field main? string classe principal escolhida (Maven)
---@field profile? string perfil de compilação do arquivo C/C++ avulso (M.profiles)

--- Chave das configurações: o caminho real, com barras "/". O mesmo arquivo chega
--- escrito de jeitos diferentes conforme o sistema (macOS: /var é atalho de
--- /private/var; Windows: barras invertidas e nomes curtos tipo RUNNER~1), e sem
--- isto a escolha guardada por um caminho não era achada pelo outro.
local function settings_key(path)
  if not path or path == "" then
    return path
  end
  return vim.fs.normalize(vim.uv.fs_realpath(path) or path)
end

local saved = require("custom.base.ajustes_salvos").abrir(vim.fn.stdpath("state") .. "/projetos.json", {
  chave = settings_key,
})

---@return RunnerSettings
function M.settings(key)
  return saved.pegar(key)
end

function M.save_settings()
  return saved.salvar()
end

--- Argumentos e entrada no fim do comando, no jeito de cada ferramenta
---@param style? "maven"|"spring"|"gradle"|"npm"
function M.apply_io(cmd, s, style)
  local args = s and s.args or ""
  if args ~= "" then
    if style == "maven" then
      cmd = cmd .. " " .. O.quote("-Dexec.args=" .. args)
    elseif style == "spring" then
      cmd = cmd .. " " .. O.quote("-Dspring-boot.run.arguments=" .. args)
    elseif style == "gradle" then
      cmd = cmd .. " " .. O.quote("--args=" .. args)
    elseif style == "npm" then
      cmd = cmd .. " -- " .. args
    else
      cmd = cmd .. " " .. args
    end
  end
  if s and s.input and s.input ~= "" then
    cmd = cmd .. " < " .. vim.fn.shellescape(s.input)
  end
  return cmd
end

local function spring(root)
  return (read(root .. "/pom.xml") .. read(root .. "/build.gradle") .. read(root .. "/build.gradle.kts")):find(
    "spring%-boot"
  ) ~= nil
end

--- Classes com main() em src/main/java: {"pacote.Classe", ...}
function M.java_mains(root)
  local mains = {}
  local src = root .. "/src/main/java"
  if not exists(src) then
    return mains
  end
  for name, kind in vim.fs.dir(src, { depth = 20 }) do
    if kind == "file" and name:match("%.java$") then
      local text = read(src .. "/" .. name)
      if text:find("static%s+void%s+main%s*%(") then
        local pkg = text:match("\n%s*package%s+([%w_.]+)%s*;") or text:match("^%s*package%s+([%w_.]+)%s*;")
        local class = vim.fn.fnamemodify(name, ":t:r")
        mains[#mains + 1] = pkg and (pkg .. "." .. class) or class
      end
    end
  end
  table.sort(mains)
  return mains
end

--- O jdtls (LSP do Java) compila no mesmo target/classes do Maven. Arquivo com erro
--- vira um .class "com erro dentro" (lança "Unresolved compilation problem" ao rodar)
--- e mais novo que o .java: o Maven acha que está tudo compilado e diz ok. Apaga esses
--- .class para o Maven recompilar e mostrar o erro de verdade. Retorna quantos apagou.
function M.purge_broken_classes(root)
  local dir, n = root .. "/target/classes", 0
  if not exists(dir) then
    return 0
  end
  for name, kind in vim.fs.dir(dir, { depth = 30 }) do
    if kind == "file" and name:match("%.class$") then
      local path = dir .. "/" .. name
      if read(path):find("Unresolved compilation problem", 1, true) then
        os.remove(path)
        n = n + 1
      end
    end
  end
  return n
end

--- O pom já diz qual classe rodar? (exec.mainClass / mainClass)
local function pom_has_main(root)
  local pom = read(root .. "/pom.xml")
  return pom:find("<exec%.mainClass>") ~= nil or pom:find("<mainClass>") ~= nil
end
M.pom_has_main, M.is_spring, M.node_pm, M.node_scripts = pom_has_main, spring, node_pm, node_scripts

--- Maven sem classe no pom: acha a classe com main (uma → usa; várias → pergunta
--- uma vez e salva). `force` = escolher de novo (tecla m do painel).
function M.choose_main(root, cb, force)
  local s = M.settings(root)
  local mains = M.java_mains(root)
  if s.main and not vim.tbl_contains(mains, s.main) then
    s.main = nil -- a classe salva foi renomeada ou apagada: escolhe de novo
    M.save_settings()
  end
  if not force and (s.main or pom_has_main(root) or spring(root)) then
    return cb()
  end
  if #mains == 0 then
    if force then
      vim.notify("Nenhuma classe com main() em src/main/java", vim.log.levels.WARN, { title = "Maven" })
    end
    return cb() -- o Maven explica o que falta
  end
  if #mains == 1 and not force then
    s.main = mains[1]
    M.save_settings()
    return cb()
  end
  vim.ui.select(mains, {
    prompt = "Classe principal (fica salva; troque no painel <leader>r, tecla m)",
    format_item = function(c)
      return (c == s.main and "● " or "  ") .. c
    end,
  }, function(c)
    if c then
      s.main = c
      M.save_settings()
      cb()
    end
  end)
end

---@type RunnerProject[]
M.projects = {
  {
    -- antes do cmake: projeto ESP-IDF tem CMakeLists.txt na mesma pasta do platformio.ini
    name = "platformio",
    markers = { "platformio.ini" },
    -- placas: o módulo placas.lua (script bin/esp) grava, compila e abre o monitor
    run = function()
      return ":lua require('custom.codigo.placas').up()"
    end,
    build = function()
      return ":lua require('custom.codigo.placas').build()"
    end,
    test = function()
      return ":lua require('custom.codigo.placas').teste()"
    end,
    tasks = function()
      return {
        "pio run",
        "pio run -t upload",
        "pio device monitor",
        "pio test",
        "pio run -t clean",
        "pio run -t size",
        "pio run -t uploadfs",
        "pio run -t erase",
        "pio run -t compiledb",
        "pio pkg update",
      }
    end,
  },
  {
    name = "cmake",
    markers = { "CMakeLists.txt" },
    -- configura/compila/roda sem plugin (lua/custom/codigo/cmake.lua; alvo em <leader>ms)
    run = function()
      return ":lua require('custom.codigo.cmake').run()"
    end,
    build = function()
      return ":lua require('custom.codigo.cmake').build()"
    end,
    test = function()
      return ":lua require('custom.codigo.cmake').test()"
    end,
    tasks = function(root)
      return require("custom.codigo.cmake").tasks(root)
    end,
  },
  {
    name = "maven",
    markers = { "pom.xml" },
    -- compila primeiro (erros na quickfix); o terminal só roda o programa
    compile = function(root)
      M.purge_broken_classes(root) -- .class com erro gerado pelo jdtls
      return { wrapper(root, "mvnw", "mvn"), "-B", "compile" }
    end,
    prepare = function(root, cb)
      M.choose_main(root, cb)
    end,
    run = function(root, s)
      local mvn = wrapper(root, "mvnw", "mvn")
      if spring(root) then
        return M.apply_io(mvn .. " -q spring-boot:run", s, "spring")
      end
      return M.apply_io(mvn .. " -q exec:java" .. (s.main and (" -Dexec.mainClass=" .. s.main) or ""), s, "maven")
    end,
    build = function(root)
      return wrapper(root, "mvnw", "mvn") .. " package -DskipTests"
    end,
    test = function(root)
      return wrapper(root, "mvnw", "mvn") .. " test"
    end,
    test_file = function(root, file)
      return wrapper(root, "mvnw", "mvn") .. " test -Dtest=" .. java_class(file)
    end,
    tasks = function(root)
      local mvn = wrapper(root, "mvnw", "mvn")
      return vim.tbl_map(function(goal)
        return mvn .. " " .. goal
      end, {
        "clean",
        "compile",
        "test",
        "package",
        "install",
        "clean install",
        "spring-boot:run",
        "dependency:tree",
        "versions:display-dependency-updates",
      })
    end,
  },
  {
    name = "gradle",
    markers = { "build.gradle", "build.gradle.kts", "settings.gradle", "settings.gradle.kts" },
    compile = function(root)
      return { wrapper(root, "gradlew", "gradle"), "classes", "--console=plain" }
    end,
    run = function(root, s)
      local gradle = wrapper(root, "gradlew", "gradle")
      return M.apply_io(gradle .. " -q --console=plain " .. (spring(root) and "bootRun" or "run"), s, "gradle")
    end,
    build = function(root)
      return wrapper(root, "gradlew", "gradle") .. " build -x test"
    end,
    test = function(root)
      return wrapper(root, "gradlew", "gradle") .. " test"
    end,
    test_file = function(root, file)
      return wrapper(root, "gradlew", "gradle") .. " test --tests " .. java_class(file)
    end,
    tasks = function(root)
      local gradle = wrapper(root, "gradlew", "gradle")
      return vim.tbl_map(function(task)
        return gradle .. " " .. task
      end, { "clean", "build", "test", "bootRun", "run", "dependencies", "tasks" })
    end,
  },
  {
    name = "laravel",
    markers = { "artisan" },
    run = function()
      return "php artisan serve"
    end,
    build = function()
      return "composer install"
    end,
    test = function()
      return "php artisan test"
    end,
    test_file = function(_, file)
      return "php artisan test " .. vim.fn.shellescape(file)
    end,
    tasks = function(root)
      local out = vim.fn.systemlist({ "php", root .. "/artisan", "list", "--raw" })
      local tasks = { "npm run dev", "composer install", "composer update" }
      if vim.v.shell_error == 0 then
        for _, line in ipairs(out) do
          local name = line:match("^(%S+)")
          if name then
            tasks[#tasks + 1] = "php artisan " .. name
          end
        end
      end
      return tasks
    end,
  },
  {
    name = "go",
    markers = { "go.mod" },
    compile = function()
      return { "go", "build", "./..." }
    end,
    run = function(_, s)
      return M.apply_io("go run .", s)
    end,
    build = function()
      return "go build ./..."
    end,
    test = function()
      return "go test ./..."
    end,
    test_file = function(root, file)
      local rel = vim.fs.relpath(root, vim.fs.dirname(file)) or "."
      return "go test " .. O.quote("./" .. rel) -- pasta com espaço
    end,
    tasks = function()
      return { "go mod tidy", "go vet ./...", "go test -race ./...", "go test -cover ./...", "go generate ./..." }
    end,
  },
  {
    name = "cargo",
    markers = { "Cargo.toml" },
    run = function(_, s)
      return M.apply_io("cargo run --quiet", s, "npm") -- argumentos depois de "--"
    end,
    build = function()
      return "cargo build"
    end,
    test = function()
      return "cargo test"
    end,
    tasks = function()
      return { "cargo check", "cargo clippy", "cargo fmt", "cargo build --release", "cargo update", "cargo doc --open" }
    end,
  },
  {
    name = "zig",
    markers = { "build.zig" },
    run = function(_, s)
      return M.apply_io("zig build run", s, "npm")
    end,
    build = function()
      return "zig build"
    end,
    test = function()
      return "zig build test"
    end,
    tasks = function()
      return { "zig build -Doptimize=ReleaseSafe", "zig fmt .", "zig build --help" }
    end,
  },
  {
    -- projeto Julia: roda o main.jl da raiz (ou o arquivo aberto) com os pacotes do projeto
    name = "julia",
    markers = { "Project.toml", "JuliaProject.toml" },
    run = function(root, s)
      local file = exists(root .. "/main.jl") and "main.jl" or vim.fs.relpath(root, vim.api.nvim_buf_get_name(0))
      return file and M.apply_io("julia --project=. " .. O.quote(file), s)
    end,
    build = function()
      return 'julia --project=. -e "using Pkg; Pkg.instantiate(); Pkg.precompile()"'
    end,
    test = function(root)
      return exists(root .. "/test/runtests.jl") and "julia --project=. test/runtests.jl"
        or 'julia --project=. -e "using Pkg; Pkg.test()"'
    end,
    tasks = function()
      return {
        'julia --project=. -e "using Pkg; Pkg.instantiate()"',
        'julia --project=. -e "using Pkg; Pkg.update()"',
        'julia --project=. -e "using Pkg; Pkg.status()"',
        "julia --project=.",
      }
    end,
  },
  {
    name = "node",
    markers = { "package.json" },
    run = function(root, s)
      local cmd = node_script(root, { "dev", "start", "serve" })
      return cmd and M.apply_io(cmd, s, "npm")
    end,
    build = function(root)
      return node_script(root, { "build" })
    end,
    test = function(root)
      return node_script(root, { "test" })
    end,
    tasks = function(root)
      local pm = node_pm(root)
      local tasks = { pm .. " install" }
      for name in pairs(node_scripts(root)) do
        tasks[#tasks + 1] = pm .. " run " .. name
      end
      table.sort(tasks)
      return tasks
    end,
  },
  {
    name = "terraform",
    markers = { "main.tf", ".terraform.lock.hcl" },
    run = function()
      return "terraform plan"
    end,
    build = function()
      return "terraform init"
    end,
    test = function()
      return "terraform validate"
    end,
    tasks = function()
      return {
        "terraform init",
        "terraform fmt -recursive",
        "terraform validate",
        "terraform plan",
        "terraform apply",
        "terraform destroy",
        "terraform output",
      }
    end,
  },
  {
    name = "compose",
    markers = { "compose.yaml", "compose.yml", "docker-compose.yml", "docker-compose.yaml" },
    run = function()
      return "docker compose up"
    end,
    build = function()
      return "docker compose build"
    end,
    test = function()
      return "docker compose ps"
    end,
    tasks = function()
      return {
        "docker compose up -d",
        "docker compose down",
        "docker compose logs -f",
        "docker compose ps",
        "docker compose build --no-cache",
        "docker compose restart",
      }
    end,
  },
  {
    name = "make",
    markers = { "Makefile", "makefile", "GNUmakefile" },
    run = function()
      return "make run"
    end,
    build = function()
      return "make"
    end,
    test = function()
      return "make test"
    end,
    tasks = function(root)
      local tasks, seen = {}, {}
      -- mesma ordem de procura do make; "\n" na frente pega o alvo da 1ª linha
      for _, name in ipairs({ "GNUmakefile", "makefile", "Makefile" }) do
        local text = read(root .. "/" .. name)
        if text ~= "" then
          for target in ("\n" .. text):gmatch("\n([%w_%-]+):[^=]") do
            if not seen[target] then
              seen[target] = true
              tasks[#tasks + 1] = "make " .. target
            end
          end
          break
        end
      end
      return tasks
    end,
  },
}

---------------------------------------------------------------
-- Arquivo avulso (sem projeto)
---------------------------------------------------------------
local tmpbin = vim.fn.stdpath("cache") .. "/runner"

--- binário do arquivo avulso: uma subpasta por pasta de origem, para dois fontes de
--- mesmo nome (aula1/main.c e aula2/main.c) não usarem o mesmo programa
local function out_path(f)
  local dir = vim.fs.normalize(vim.fn.fnamemodify(f, ":p:h"))
  return tmpbin
    .. "/"
    .. vim.fn.sha256(dir):sub(1, 8)
    .. "/"
    .. vim.fn.fnamemodify(f, ":t:r")
    .. (O.is_win and ".exe" or "")
end
--- o mesmo, já com a pasta criada (para compilar)
local function make_out(f)
  local out = out_path(f)
  vim.fn.mkdir(vim.fs.dirname(out), "p")
  return out
end
M.out_path, M.tmpbin = out_path, tmpbin -- o painel de engenharia reversa analisa este binário

--- Compiladores de arquivo avulso (C/C++)
M.compilers = {
  cpp = { "g++", "-std=c++20", "-Wall", "-Wextra" },
  c = { "gcc", "-std=c17", "-Wall", "-Wextra" },
}
-- ASan (memória, vazamentos) + UBSan + STL com checagem (v[i] fora do vector, iterador inválido)
M.sanitize_flags = { "-g", "-O1", "-fno-omit-frame-pointer", "-fsanitize=address,undefined", "-D_GLIBCXX_DEBUG" }
-- ThreadSanitizer (condições de corrida entre threads); não combina com ASan
M.thread_flags = { "-g", "-O1", "-fno-omit-frame-pointer", "-fsanitize=thread" }

--- Perfis de compilação do arquivo C/C++ avulso (painel <leader>r, tecla P). O
--- escolhido fica em projetos.json (chave = o arquivo) e vale para f, i e A.
--- "analise" deixa o binário fácil de ler no painel de engenharia reversa (<leader>B):
--- sem otimização, com frame pointer, sem canário; no Linux também endereços fixos
--- (sem PIE) e ligação tardia (-z lazy), que é o que o ltrace consegue enxergar.
---@type {id:string, name:string, desc:string, flags:string[]}[]
M.profiles = {
  { id = "padrao", name = "Padrão", desc = "Padrão (-g)", flags = { "-g" } },
  { id = "release", name = "Release", desc = "Release (-O2)", flags = { "-O2" } },
  { id = "pequeno", name = "Pequeno", desc = "Pequeno (-Os, sem símbolos)", flags = { "-Os", "-s" } },
  {
    id = "analise",
    name = "Análise",
    desc = "Análise (-O0, sem PIE nem canário)",
    flags = vim.list_extend(
      { "-g", "-O0", "-fno-omit-frame-pointer", "-fno-stack-protector" },
      O.is_linux and { "-no-pie", "-Wl,-z,lazy" } or {}
    ),
  },
}

--- perfil do arquivo (sem escolha = o primeiro, que compila como sempre compilou)
function M.profile(file)
  local id = file and file ~= "" and M.settings(file).profile
  for _, p in ipairs(M.profiles) do
    if p.id == id then
      return p
    end
  end
  return M.profiles[1]
end

--- `launcher` (opcional) vai antes do executável, ex: "setarch x86_64 -R"
local function compile_cmd(ft, f, flags, launcher)
  local parts = vim.list_extend(vim.deepcopy(M.compilers[ft]), flags)
  local out = vim.fn.shellescape(make_out(f))
  vim.list_extend(parts, { vim.fn.shellescape(f), "-o", out })
  return table.concat(parts, " ") .. " && " .. (launcher and (launcher .. " ") or "") .. out
end

--- mesma compilação como lista de argumentos (vim.system, sem shell)
function M.compile_args(ft, f, flags)
  local cmd = vim.list_extend(vim.deepcopy(M.compilers[ft]), flags or {})
  return vim.list_extend(cmd, { f, "-o", make_out(f) })
end

---@type table<string, fun(file:string):string>
M.single = {
  cpp = function(f)
    return compile_cmd("cpp", f, { "-g" })
  end,
  c = function(f)
    return compile_cmd("c", f, { "-g" })
  end,
  java = function(f)
    return "java " .. vim.fn.shellescape(f) -- single-file source launcher (JDK 11+)
  end,
  python = function(f)
    return O.python() .. " " .. vim.fn.shellescape(f)
  end,
  javascript = function(f)
    return "node " .. vim.fn.shellescape(f)
  end,
  typescript = function(f)
    return "npx --yes tsx " .. vim.fn.shellescape(f)
  end,
  go = function(f)
    return "go run " .. vim.fn.shellescape(f)
  end,
  php = function(f)
    return "php " .. vim.fn.shellescape(f)
  end,
  sh = function(f)
    -- no Windows precisa do Git Bash (ou WSL) no PATH
    return (O.has("bash") and "bash " or "sh ") .. vim.fn.shellescape(f)
  end,
  lua = function(f)
    return ":luafile " .. vim.fn.fnameescape(f)
  end,
  julia = function(f)
    return "julia " .. vim.fn.shellescape(f)
  end,
  r = function(f)
    return "Rscript " .. vim.fn.shellescape(f)
  end,
  zig = function(f)
    return "zig run " .. vim.fn.shellescape(f)
  end,
  rust = function(f)
    local out = vim.fn.shellescape(make_out(f))
    return ("rustc %s -o %s && %s"):format(vim.fn.shellescape(f), out, out)
  end,
  -- NASM, Linux x86-64, sem libc (ponto de entrada _start)
  asm = function(f)
    local out = vim.fn.shellescape(make_out(f))
    local obj = vim.fn.shellescape(out_path(f) .. ".o")
    return ("nasm -f elf64 -g %s -o %s && ld %s -o %s && %s"):format(vim.fn.shellescape(f), obj, obj, out, out)
  end,
}
M.single.nasm = M.single.asm

---------------------------------------------------------------
-- Execução
---------------------------------------------------------------
M.last = nil ---@type {cmd:string, cwd:string, opts?:table, redo?:fun()}?
local term ---@type {buf?:integer, win?:snacks.win}? terminal do runner (um só por vez)
local own_terms = {} ---@type table<string, {buf?:integer, win?:snacks.win, done?:boolean}> Docker, kubectl

--- Atalho usado com o foco no terminal/quickfix/explorer: volta para a janela de
--- código antes (senão o "arquivo atual" seria o terminal). false = não há nenhuma.
function M.focus_code()
  if vim.bo.buftype == "" then
    return true
  end
  local wins = { vim.fn.win_getid(vim.fn.winnr("#")) }
  vim.list_extend(wins, vim.api.nvim_tabpage_list_wins(0))
  for _, w in ipairs(wins) do
    if
      w ~= 0
      and vim.api.nvim_win_is_valid(w)
      and vim.api.nvim_win_get_config(w).relative == ""
      and vim.bo[vim.api.nvim_win_get_buf(w)].buftype == ""
    then
      vim.api.nvim_set_current_win(w)
      return true
    end
  end
  return false
end

local function close(t)
  if not t then
    return
  end
  if t.win and t.win.valid and t.win:valid() then
    pcall(t.win.close, t.win)
  end
  if t.buf and vim.api.nvim_buf_is_valid(t.buf) then
    pcall(vim.api.nvim_buf_delete, t.buf, { force = true })
  end
end

--- Fecha o terminal da execução anterior (e mata o programa, se ainda roda)
function M.close_term()
  close(term)
  term = nil
end

--- Salva os arquivos modificados do projeto que vai rodar (o .git acima de `dir`,
--- ou a própria pasta). Arquivos de outros lugares abertos no editor ficam como estão.
function M.save_files(dir)
  dir = dir or vim.fn.getcwd()
  local base = vim.fs.normalize(vim.fs.root(dir, ".git") or dir)
  local real = vim.uv.fs_realpath(base) or base
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    local name = vim.api.nvim_buf_get_name(buf)
    if name ~= "" and vim.bo[buf].modified and vim.bo[buf].buftype == "" then
      local file = vim.fs.normalize(name)
      local file_real = vim.uv.fs_realpath(file) or file
      if vim.fs.relpath(base, file) or vim.fs.relpath(vim.fs.normalize(real), vim.fs.normalize(file_real)) then
        vim.api.nvim_buf_call(buf, function()
          pcall(vim.cmd, "silent! update")
        end)
      end
    end
  end
end

--- `cwd` pode vir com o motivo de não haver comando (de file_cmd): é mostrado.
--- opts.focus = false: programa gráfico (janela própria), o teclado fica no código.
--- opts.own = "docker": terminal à parte. Não derruba o app que está rodando, nem um
--- comando anterior do mesmo grupo que ainda não terminou (ex.: os logs).
---@param opts? {focus?: boolean, own?: string}
function M.exec(cmd, cwd, opts)
  local focus = not (opts and opts.focus == false)
  if not cmd or cmd == "" then
    vim.notify(cwd or "Nada para executar aqui", vim.log.levels.WARN, { title = "Runner" })
    return
  end
  M.last = { cmd = cmd, cwd = cwd, opts = opts }
  M.save_files(cwd)
  if cmd:sub(1, 1) == ":" then
    vim.cmd(cmd:sub(2))
    return
  end
  local own = opts and opts.own
  if not own then
    M.run_result = { cmd = cmd, running = true }
  end
  vim.fn.mkdir(tmpbin, "p")
  if not own then
    M.close_term()
  elseif own_terms[own] and own_terms[own].done then
    close(own_terms[own])
  end
  local code_win = vim.api.nvim_get_current_win()
  -- enquanto o programa roda, o terminal fica em modo de digitação (cin/scanf funcionam);
  -- auto_insert = false: voltar ao terminal depois não prende o teclado nele de novo
  local win = Snacks.terminal.open(cmd, {
    cwd = cwd,
    auto_close = false,
    start_insert = focus,
    auto_insert = false,
    win = { position = "bottom", height = 0.35, title = " " .. cmd .. " " },
  })
  local opened = win and { win = win, buf = win.buf } or nil
  if own then
    own_terms[own] = opened
  else
    term = opened
  end
  if not focus and vim.api.nvim_win_is_valid(code_win) then
    vim.cmd("stopinsert")
    vim.api.nvim_set_current_win(code_win)
  end
  if opened and opened.buf and vim.api.nvim_buf_is_valid(opened.buf) then
    -- o programa terminou: sai do modo de digitação e volta para o código. Sem isso a
    -- próxima tecla (ex: o espaço do <leader>mr) fechava o terminal e o resto virava
    -- comando normal ("mr" = marca), e nenhum atalho <leader> funcionava.
    vim.api.nvim_create_autocmd("TermClose", {
      buffer = opened.buf,
      once = true,
      callback = function(ev)
        opened.done = true
        if not own then
          M.run_result = { cmd = cmd, code = vim.v.event.status }
        end
        vim.schedule(function()
          if vim.api.nvim_get_current_buf() == ev.buf then
            vim.cmd("stopinsert")
            if vim.api.nvim_win_is_valid(code_win) then
              vim.api.nvim_set_current_win(code_win)
            end
          end
        end)
      end,
    })
  end
end

---------------------------------------------------------------
-- Compilação fora do terminal: erros vão para a quickfix
---------------------------------------------------------------
local qf_kind = { error = "E", ["fatal error"] = "E", warning = "W", note = "N" }

--- Saída de gcc/clang/ld/CMake → itens da quickfix. Linhas de contexto ficam
--- como texto (sem arquivo), então nada da mensagem se perde.
---@return table[] items, integer errors, integer warnings
function M.parse_errors(text, cwd)
  local items, errors, warnings, seen = {}, 0, 0, {}
  local function abs(f)
    f = vim.trim(f)
    local absolute = vim.fn.isabsolutepath(f) == 1 or f:match("^%a:[/\\]") -- "C:/..." nunca é relativo
    return vim.fs.normalize(absolute and f or (cwd .. "/" .. f))
  end
  for line in (text or ""):gmatch("[^\r\n]+") do
    -- arquivo:linha:coluna: error: msg  (no Windows o arquivo pode ter "C:")
    local f, l, c, kind, msg = line:match("^(%a?:?[^:]+):(%d+):(%d+): ([%a ]-): (.*)$")
    if not (f and qf_kind[kind]) then
      f, l, kind, msg = line:match("^(%a?:?[^:]+):(%d+): ([%a ]-): (.*)$")
      c = nil
    end
    -- Maven: "[ERROR] /x/A.java:[12,5] msg"  ·  Kotlin: "e: file:///x/A.kt:12:5 msg"
    -- Go: "./a.go:12:5: msg" (sem "error:")
    local mk, mf, ml, mc, mm = line:match("^%[(%u+)%] (.-):%[(%d+),(%d+)%] (.*)$")
    if mf and (mk == "ERROR" or mk == "WARNING") then
      f, l, c, kind, msg = mf, ml, mc, mk == "ERROR" and "error" or "warning", mm
    elseif not (f and qf_kind[kind]) then
      local kk, kf, kl, kc, km = line:match("^([ew]): file://(.-):(%d+):(%d+) (.*)$")
      if kf then
        kf = kf:gsub("^/(%a:)", "%1") -- Windows: file:///C:/x → C:/x
        f, l, c, kind, msg = kf, kl, kc, kk == "e" and "error" or "warning", km
      else
        local gf, gl, gc, gm = line:match("^(%S+%.go):(%d+):(%d+): (.*)$")
        if gf then
          f, l, c, kind, msg = gf, gl, gc, "error", gm
        end
      end
    end
    local cf, cl = line:match("^CMake Error at (.-):(%d+)")
    local key = f and table.concat({ f, l, c or "", msg or "" }, ":")
    if key and seen[key] then
      f = nil -- o Maven repete cada erro no resumo final: conta uma vez só
      kind = nil
    elseif key then
      seen[key] = true
    end
    if f and qf_kind[kind] then
      local t = qf_kind[kind]
      errors, warnings = errors + (t == "E" and 1 or 0), warnings + (t == "W" and 1 or 0)
      items[#items + 1] = { filename = abs(f), lnum = tonumber(l), col = tonumber(c) or 0, type = t, text = msg }
    elseif cf then
      errors = errors + 1
      items[#items + 1] = { filename = abs(cf), lnum = tonumber(cl), type = "E", text = line }
    else
      -- erros sem linha: link (undefined reference, ld, collect2), CMake, ninja/make
      local bad = line:find("undefined reference")
        or line:find("^/?[%w/._-]*ld[%.%w]*: ")
        or line:find("^collect2")
        or line:find("^CMake Error")
        or line:find("^ninja: error")
        or line:find("^FAILED: ")
        or line:find("%*%*%* ")
      -- não entram na contagem: um erro de link gera várias linhas (ld + collect2 + FAILED)
      items[#items + 1] = { text = line, type = bad and "E" or nil, valid = 0 }
    end
  end
  return items, errors, warnings
end

--- Preenche a quickfix com a saída do compilador; `open` abre a janela
function M.quickfix(title, text, cwd, open)
  local items, errors, warnings = M.parse_errors(text, cwd)
  vim.fn.setqflist({}, " ", { title = title, items = items })
  if open then
    vim.cmd("botright copen")
  end
  return errors, warnings
end

--- Acha o programa de cmd[1] → (lista pronta para vim.system, ou nil se não existe).
--- "./mvnw" e "mvnw.cmd" são da pasta do projeto (não do cwd do Neovim). No Windows,
--- mvn/gradle/npm são .cmd/.bat, que o vim.system (libuv) não roda direto: vão via cmd.exe /c.
---@param resolve? fun(name:string):string exepath (trocável nos testes)
function M.system_cmd(cmd, cwd, resolve)
  resolve = resolve or vim.fn.exepath
  local first = cmd[1]
  local path
  if first:find("[/\\]") or exists(cwd .. "/" .. first) then
    path = vim.fs.normalize(cwd .. "/" .. first:gsub("^%./", ""))
    path = exists(path) and path or nil
  else
    path = resolve(first)
    path = path ~= "" and path or nil
  end
  if not path then
    return nil
  end
  local out = vim.list_extend({ path }, cmd, 2)
  if O.is_win and path:lower():match("%.[cb][ma][dt]$") then
    return vim.list_extend({ "cmd.exe", "/d", "/c" }, out)
  end
  return out
end

--- Compila com vim.system (lista de argumentos, sem shell). Erro → quickfix
--- aberta e para. Sucesso com avisos → quickfix preenchida (sem abrir). Depois chama on_ok.
---@param cmd string[]
function M.compile(cmd, cwd, title, on_ok)
  M.save_files(cwd)
  local opts = { title = "Runner", id = "runner_compile" }
  local ready = M.system_cmd(cmd, cwd)
  if not ready then
    return vim.notify(
      cmd[1] .. " não está instalado (ou não está no PATH): :DevCheck mostra como instalar",
      vim.log.levels.ERROR,
      opts
    )
  end
  vim.notify(title .. "...", vim.log.levels.INFO, opts)
  local start = vim.uv.hrtime()
  M.result = { title = title, running = true }
  local ok_start, err = pcall(
    vim.system,
    ready,
    { text = true, cwd = cwd },
    vim.schedule_wrap(function(res)
      local out = (res.stdout or "") .. "\n" .. (res.stderr or "")
      local secs = (vim.uv.hrtime() - start) / 1e9
      if res.code ~= 0 then
        local errors = M.quickfix(title, out, cwd, true)
        M.result = { title = title, ok = false, errors = errors, secs = secs }
        vim.notify(
          ("%s: falhou%s (veja a quickfix, ]q vai para o próximo)"):format(
            title,
            errors > 0 and (" com " .. errors .. " erro(s)") or ""
          ),
          vim.log.levels.ERROR,
          opts
        )
        return
      end
      local _, warnings = M.quickfix(title, out, cwd, false)
      M.result = { title = title, ok = true, warnings = warnings, secs = secs }
      vim.notify(
        title .. ": ok" .. (warnings > 0 and (" · " .. warnings .. " aviso(s) na quickfix") or ""),
        warnings > 0 and vim.log.levels.WARN or vim.log.levels.INFO,
        opts
      )
      if on_ok then
        on_ok()
      end
    end)
  )
  if not ok_start then
    M.result = { title = title, ok = false, errors = 0 }
    vim.notify(title .. ": não consegui iniciar: " .. tostring(err), vim.log.levels.ERROR, opts)
  end
end

--- Projeto do buffer atual: a raiz mais profunda vence; empate -> ordem de M.projects.
---@return RunnerProject?, string?
function M.detect(buf)
  local best, best_root
  for _, p in ipairs(M.projects) do
    local root = vim.fs.root(buf or 0, p.markers)
    if root and (not best_root or #root > #best_root) then
      best, best_root = p, root
    end
  end
  return best, best_root
end

--- programa que roda cada linguagem (para avisar quando não está instalado)
local needs = {
  cpp = function()
    return M.compilers.cpp[1]
  end,
  c = function()
    return M.compilers.c[1]
  end,
  java = "java",
  python = function()
    return O.python()
  end,
  javascript = "node",
  typescript = "npx",
  go = "go",
  php = "php",
  julia = "julia",
  r = "Rscript",
  zig = "zig",
  rust = "rustc",
  asm = "nasm",
  nasm = "nasm",
}

--- comando para o arquivo atual → cmd, pasta  |  nil, motivo (em português)
local function file_cmd()
  local file = vim.api.nvim_buf_get_name(0)
  local ft = vim.bo.filetype
  local fn = M.single[ft]
  if file == "" then
    return nil, "Salve o arquivo com um nome primeiro (:w nome.ext): sem nome não dá para saber a linguagem"
  elseif not fn then
    local langs = vim.tbl_keys(M.single)
    table.sort(langs)
    return nil,
      ("Não sei executar arquivos “%s” sozinhos (fora de um projeto). Linguagens: %s. Comando próprio: <leader>rc"):format(
        ft ~= "" and ft or vim.fn.fnamemodify(file, ":e"),
        table.concat(langs, ", ")
      )
  end
  local prog = needs[ft]
  prog = type(prog) == "function" and prog() or prog
  if prog and vim.fn.executable(prog) == 0 then
    return nil, ("%s não está instalado (ou não está no PATH): :DevCheck mostra como instalar"):format(prog)
  end
  return fn(file), vim.fs.dirname(file)
end
M._file_cmd = file_cmd -- para testes

---@param action "run"|"build"|"test"
---@param project? RunnerProject o <leader>rl repete o projeto executado, não o do arquivo aberto agora
---@param root? string
function M.action(action, project, root)
  if not project then
    project, root = M.detect()
  end
  if project and root and project.compile and (action == "run" or action == "build") then
    -- Maven/Gradle/Go: compila fora do terminal (erros → quickfix); run só roda depois
    local function go()
      M.compile(project.compile(root), root, "Compilando (" .. project.name .. ")", function()
        if action == "run" then
          M.exec(project.run(root, M.settings(root)), root)
          M.last.redo = function()
            M.action("run", project, root)
          end
        end
      end)
    end
    if action == "run" and project.prepare then
      return project.prepare(root, go)
    end
    return go()
  end
  if project and project[action] then
    M.exec(project[action](root, M.settings(root)), root)
  elseif action == "run" then
    M.run_file(true)
  else
    vim.notify("Nenhum projeto detectado para '" .. action .. "'", vim.log.levels.WARN)
  end
end

--- C/C++ avulso: compila fora do terminal (erros na quickfix) e roda só o programa.
--- `extra` = texto depois do executável (ex: "< input.txt"); `launcher` vai antes.
--- `redo` = o que o <leader>rl repete (recompila, não só roda o binário velho).
local function compile_and_run(ft, file, flags, opts)
  opts = opts or {}
  vim.fn.mkdir(tmpbin, "p")
  local dir = vim.fs.dirname(file)
  M.compile(M.compile_args(ft, file, flags), dir, "Compilando " .. vim.fs.basename(file), function()
    local run = (opts.launcher and (opts.launcher .. " ") or "")
      .. vim.fn.shellescape(out_path(file))
      .. (opts.extra and (" " .. opts.extra) or "")
    M.exec(run, dir)
    M.last.redo = opts.redo
  end)
end

--- Rodar só o arquivo. C/C++ de um projeto CMake: pergunta antes (sozinho, o
--- arquivo não tem os includes/bibliotecas do projeto e o link falha).
---@param from_action? boolean veio do <leader>rr sem projeto (não pergunta)
function M.run_file(from_action)
  local cmd, cwd = file_cmd()
  local ft, file = vim.bo.filetype, vim.api.nvim_buf_get_name(0)
  local s = file ~= "" and M.settings(file) or {} -- argumentos/entrada do arquivo (painel: a / I)
  if not cmd or not M.compilers[ft] then
    return M.exec(cmd and cmd:sub(1, 1) ~= ":" and M.apply_io(cmd, s) or cmd, cwd)
  end
  -- o arquivo é o desta execução: o <leader>rl repete este, mesmo com outro aberto
  local function single()
    local extra = vim.trim(M.apply_io("", s))
    compile_and_run(ft, file, M.profile(file).flags, { redo = single, extra = extra ~= "" and extra or nil })
  end
  local cm_root = not from_action and require("custom.codigo.cmake").root()
  if not cm_root then
    return single()
  end
  vim.ui.select({ "Rodar o alvo do projeto (CMake)", "Compilar só este arquivo" }, {
    prompt = "Este arquivo é do projeto CMake " .. vim.fs.basename(cm_root),
  }, function(_, idx)
    if idx == 1 then
      require("custom.codigo.cmake").run()
    elseif idx == 2 then
      single()
    end
  end)
end

--- Arquivo de entrada para o programa: <nome>.in, input.txt, in.txt ou entrada.txt
--- (na pasta do arquivo). Sem nenhum, cria input.txt e abre ao lado.
---@return string?
function M.input_file(file, create)
  local dir, name = vim.fs.dirname(file), vim.fn.fnamemodify(file, ":t:r")
  for _, cand in ipairs({ name .. ".in", name .. ".txt", "input.txt", "in.txt", "entrada.txt" }) do
    local path = dir .. "/" .. cand
    if cand ~= vim.fn.fnamemodify(file, ":t") and exists(path) then
      return path
    end
  end
  if create then
    local path = dir .. "/input.txt"
    vim.cmd("vsplit " .. vim.fn.fnameescape(path))
    vim.notify(
      "Criei input.txt: preencha a entrada, salve e rode de novo (<leader>ri)",
      vim.log.levels.INFO,
      { title = "Runner" }
    )
  end
end

--- Executa o arquivo com a entrada vinda de um arquivo (stdin < input.txt)
function M.run_file_input()
  local file = vim.api.nvim_buf_get_name(0)
  local cmd, cwd = file_cmd()
  if not cmd or cmd:sub(1, 1) == ":" then
    return M.exec(cmd, cwd)
  end
  local input = M.input_file(file, true)
  if not input then
    return
  end
  local ft = vim.bo.filetype
  if M.compilers[ft] then
    local function go()
      compile_and_run(ft, file, M.profile(file).flags, { extra = "< " .. vim.fn.shellescape(input), redo = go })
    end
    return go()
  end
  M.exec(cmd .. " < " .. vim.fn.shellescape(input), cwd)
end

--- C/C++: compila com AddressSanitizer + UBSan + STL de debug (vazamentos, acesso inválido,
--- overflow, índice fora do vector...). `thread` = ThreadSanitizer (data races).
function M.run_file_sanitize(thread)
  local ft, file = vim.bo.filetype, vim.api.nvim_buf_get_name(0)
  if not M.compilers[ft] or file == "" then
    vim.notify("Sanitizers: só para arquivos C/C++ salvos", vim.log.levels.WARN, { title = "Runner" })
    return
  end
  local ok_cmd, why = file_cmd() -- sucesso = (comando, pasta); falha = (nil, motivo)
  if not ok_cmd then
    return vim.notify(why, vim.log.levels.WARN, { title = "Runner" })
  end
  -- cada compilador tem o seu suporte: gcc/clang têm ASan, UBSan e TSan;
  -- o MinGW (gcc do Windows) não tem nenhum dos três
  local version = vim.fn.system({ M.compilers[ft][1], "--version" })
  local flags
  if version:find("clang") then
    -- libc++ (macOS) usa o modo de "hardening"; libstdc++ (Linux) usa _GLIBCXX_DEBUG
    flags = vim.deepcopy(thread and M.thread_flags or M.sanitize_flags)
    if not thread then
      flags[#flags + 1] = "-D_LIBCPP_HARDENING_MODE=_LIBCPP_HARDENING_MODE_DEBUG"
    end
  elseif O.is_win then
    if thread then
      return vim.notify(
        "ThreadSanitizer não existe no MinGW. Use clang/MSVC, ou rode no Linux/macOS/WSL.",
        vim.log.levels.WARN,
        { title = "Runner" }
      )
    end
    vim.notify(
      "MinGW não tem AddressSanitizer: rodando só com as checagens da STL (_GLIBCXX_DEBUG). Para ASan: clang ou MSVC.",
      vim.log.levels.WARN,
      { title = "Runner" }
    )
    flags = { "-g", "-O0", "-D_GLIBCXX_DEBUG", "-fstack-protector-strong" }
  else
    flags = thread and M.thread_flags or M.sanitize_flags
  end
  -- o TSan quebra com o ASLR dos kernels 6.x ("unexpected memory mapping"):
  -- setarch -R desliga o ASLR só para este processo (Linux; não precisa de root)
  local launcher = thread
      and O.is_linux
      and vim.fn.executable("setarch") == 1
      and ("setarch " .. vim.uv.os_uname().machine .. " -R")
    or nil
  local input = M.input_file(file, false)
  local function go()
    compile_and_run(ft, file, flags, {
      launcher = launcher,
      extra = input and ("< " .. vim.fn.shellescape(input)) or nil,
      redo = go,
    })
  end
  go()
end

--- C/C++: compila com -g -O0 e abre o debugger (codelldb) no arquivo atual.
--- Usa input.txt (se existir) como entrada do programa.
function M.debug_file()
  local ft, file = vim.bo.filetype, vim.api.nvim_buf_get_name(0)
  if not M.compilers[ft] or file == "" then
    vim.notify("Debug do arquivo: só C/C++ (outras linguagens: <leader>dc)", vim.log.levels.WARN, { title = "Runner" })
    return
  end
  local ok_cmd, why = file_cmd() -- sucesso = (comando, pasta); falha = (nil, motivo)
  if not ok_cmd then
    return vim.notify(why, vim.log.levels.WARN, { title = "Runner" })
  end
  vim.fn.mkdir(tmpbin, "p")
  local dir = vim.fs.dirname(file)
  -- perfil Análise: o debugger vê o mesmo binário que o painel de engenharia reversa
  local profile = M.profile(file)
  local flags = profile.id == "analise" and profile.flags or { "-g", "-O0" }
  M.compile(M.compile_args(ft, file, flags), dir, "Compilando para debug", function()
    local input = M.input_file(file, false)
    require("dap").run({
      type = "codelldb",
      request = "launch",
      name = "Debug: " .. vim.fn.fnamemodify(file, ":t"),
      program = out_path(file),
      cwd = dir,
      stopOnEntry = false,
      stdio = input and { input } or nil,
    })
  end)
end

--- C/C++: o assembly que o compilador gera para o arquivo atual (sintaxe Intel em
--- x86), com o perfil escolhido, aberto ao lado. Sem -g e sem tabelas de unwind:
--- só as instruções, com o nome das variáveis nos comentários (-fverbose-asm).
function M.show_asm()
  local ft, file = vim.bo.filetype, vim.api.nvim_buf_get_name(0)
  if not M.compilers[ft] or file == "" then
    vim.notify("Ver assembly: só para arquivos C/C++ salvos", vim.log.levels.WARN, { title = "Runner" })
    return
  end
  local ok_cmd, why = file_cmd()
  if not ok_cmd then
    return vim.notify(why, vim.log.levels.WARN, { title = "Runner" })
  end
  vim.fn.mkdir(tmpbin, "p")
  local out = vim.fs.dirname(make_out(file)) .. "/" .. vim.fn.fnamemodify(file, ":t:r") .. ".s"
  local cmd =
    vim.list_extend(vim.deepcopy(M.compilers[ft]), { "-S", "-fverbose-asm", "-fno-asynchronous-unwind-tables" })
  local machine = vim.uv.os_uname().machine
  if machine:match("86") or machine == "AMD64" then -- x86_64, i686, AMD64 (Windows)
    cmd[#cmd + 1] = "-masm=intel"
  end
  for _, flag in ipairs(M.profile(file).flags) do
    if flag ~= "-g" and flag ~= "-s" and not flag:match("^%-Wl,") and flag ~= "-no-pie" then
      cmd[#cmd + 1] = flag
    end
  end
  vim.list_extend(cmd, { file, "-o", out })
  M.compile(cmd, vim.fs.dirname(file), "Assembly de " .. vim.fs.basename(file), function()
    vim.cmd("botright vsplit " .. vim.fn.fnameescape(out))
    vim.cmd("silent! edit!") -- mesmo arquivo já aberto de antes: relê o novo
    vim.bo.filetype = "asm"
    vim.bo.readonly = true
    vim.bo.modifiable = false
  end)
end

--- clangd sem compile_commands.json usa flags padrão (não C++20) e acusa erros que
--- o <leader>rf não tem. Em arquivo avulso, manda ao clangd o mesmo comando do runner
--- (extensão "compilationDatabaseChanges" do clangd; não cria arquivo nenhum na pasta).
M.project_files = {
  "compile_commands.json",
  "compile_flags.txt",
  ".clangd",
  "CMakeLists.txt",
  "platformio.ini",
  "Makefile",
  "meson.build",
}
function M.clangd_single(client, buf)
  local file, ft = vim.api.nvim_buf_get_name(buf), vim.bo[buf].filetype
  if file == "" or not M.compilers[ft] or vim.fs.root(buf, M.project_files) then
    return false
  end
  local cmd = vim.list_extend(vim.deepcopy(M.compilers[ft]), { file })
  client:notify("workspace/didChangeConfiguration", {
    settings = {
      compilationDatabaseChanges = {
        [file] = { workingDirectory = vim.fs.dirname(file), compilationCommand = cmd },
      },
    },
  })
  return true
end

function M.test_file()
  local project, root = M.detect()
  local file = vim.api.nvim_buf_get_name(0)
  if project and project.test_file and root then
    M.exec(project.test_file(root, file), root)
  else
    M.action("test")
  end
end

function M.tasks()
  local project, root = M.detect()
  if not (project and project.tasks and root) then
    vim.notify("Nenhum projeto com tarefas detectado", vim.log.levels.WARN)
    return
  end
  local tasks = project.tasks(root)
  vim.ui.select(tasks, { prompt = "Tarefas (" .. project.name .. ")" }, function(choice)
    if choice then
      M.exec(choice, root)
    end
  end)
end

function M.custom()
  local _, root = M.detect()
  root = root or vim.fn.getcwd()
  Snacks.input(
    { prompt = "Comando em " .. vim.fn.fnamemodify(root, ":~"), default = M.last and M.last.cmd or "" },
    function(cmd)
      if cmd and cmd ~= "" then
        M.exec(cmd, root)
      end
    end
  )
end

-- comandos que apagam coisas: repetir sem querer (<leader>rl) custa caro
local DESTRUCTIVE = {
  "kubectl%s.*%f[%w]delete%f[%W]",
  "kubectl%s.*%f[%w]drain%f[%W]",
  "docker[%s%-]compose%s.*%f[%w]down%f[%W]",
  "docker[%s%-]compose%s.*%f[%w]rm%f[%W]",
  "docker%s.*%f[%w]prune%f[%W]",
  "docker%s.*%f[%w]rmi?%f[%W]",
  "%f[%w]terraform%s.*destroy",
  "%f[%w]helm%s+uninstall",
  "%f[%w]rm%s+%-",
  "%f[%w]git%s+clean",
  "%f[%w]git%s+reset%s+%-%-hard",
}

function M.destructive(cmd)
  for _, p in ipairs(DESTRUCTIVE) do
    if (cmd or ""):find(p) then
      return true
    end
  end
  return false
end

function M.rerun()
  if M.last and M.last.redo then
    M.last.redo() -- C/C++ avulso: recompila antes de rodar
  elseif M.last and M.destructive(M.last.cmd) then
    local last = M.last
    require("custom.base.avisos_e_perguntas").ask_yes(
      ("Repetir “%s”? Este comando apaga coisas"):format(last.cmd),
      function()
        M.exec(last.cmd, last.cwd, last.opts)
      end,
      true
    )
  elseif M.last then
    M.exec(M.last.cmd, M.last.cwd, M.last.opts)
  else
    M.action("run")
  end
end

return M
