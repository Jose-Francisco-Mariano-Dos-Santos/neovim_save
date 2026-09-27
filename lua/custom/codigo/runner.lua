------------------------------------------------------------------
-- RUNNER: executar / compilar / testar o projeto ou o arquivo atual.
--
-- Detecta o projeto pela raiz mais próxima (CMake, Maven, Gradle, Laravel,
-- Go, Node, Make). Sem projeto, roda o arquivo sozinho conforme o filetype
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

local O = require("custom.base.os") -- Linux / macOS / Windows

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
---@field run fun(root:string):string?
---@field build fun(root:string):string?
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

---@type RunnerProject[]
M.projects = {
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
    run = function(root)
      local mvn = wrapper(root, "mvnw", "mvn")
      if read(root .. "/pom.xml"):find("spring%-boot") then
        return mvn .. " spring-boot:run"
      end
      return mvn .. " compile exec:java"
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
    run = function(root)
      local gradle = wrapper(root, "gradlew", "gradle")
      local build = read(root .. "/build.gradle") .. read(root .. "/build.gradle.kts")
      return gradle .. (build:find("org.springframework.boot") and " bootRun" or " run")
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
    run = function()
      return "go run ."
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
    name = "node",
    markers = { "package.json" },
    run = function(root)
      return node_script(root, { "dev", "start", "serve" })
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

local function out_path(f)
  return tmpbin .. "/" .. vim.fn.fnamemodify(f, ":t:r") .. (O.is_win and ".exe" or "")
end

--- Compiladores de arquivo avulso (C/C++)
M.compilers = {
  cpp = { "g++", "-std=c++20", "-Wall", "-Wextra" },
  c = { "gcc", "-std=c17", "-Wall", "-Wextra" },
}
-- ASan (memória, vazamentos) + UBSan + STL com checagem (v[i] fora do vector, iterador inválido)
M.sanitize_flags = { "-g", "-O1", "-fno-omit-frame-pointer", "-fsanitize=address,undefined", "-D_GLIBCXX_DEBUG" }
-- ThreadSanitizer (condições de corrida entre threads); não combina com ASan
M.thread_flags = { "-g", "-O1", "-fno-omit-frame-pointer", "-fsanitize=thread" }

--- `launcher` (opcional) vai antes do executável, ex: "setarch x86_64 -R"
local function compile_cmd(ft, f, flags, launcher)
  local parts = vim.list_extend(vim.deepcopy(M.compilers[ft]), flags)
  local out = vim.fn.shellescape(out_path(f))
  vim.list_extend(parts, { vim.fn.shellescape(f), "-o", out })
  return table.concat(parts, " ") .. " && " .. (launcher and (launcher .. " ") or "") .. out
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
}

---------------------------------------------------------------
-- Execução
---------------------------------------------------------------
M.last = nil ---@type {cmd:string, cwd:string}?

--- `cwd` pode vir com o motivo de não haver comando (de file_cmd): é mostrado
function M.exec(cmd, cwd)
  if not cmd or cmd == "" then
    vim.notify(cwd or "Nada para executar aqui", vim.log.levels.WARN, { title = "Runner" })
    return
  end
  M.last = { cmd = cmd, cwd = cwd }
  pcall(vim.cmd, "silent! wall")
  if cmd:sub(1, 1) == ":" then
    vim.cmd(cmd:sub(2))
    return
  end
  vim.fn.mkdir(tmpbin, "p")
  Snacks.terminal.open(cmd, {
    cwd = cwd,
    auto_close = false,
    win = { position = "bottom", height = 0.35, title = " " .. cmd .. " " },
  })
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
function M.action(action)
  local project, root = M.detect()
  if project and project[action] then
    M.exec(project[action](root), root)
  elseif action == "run" then
    M.exec(file_cmd())
  else
    vim.notify("Nenhum projeto detectado para '" .. action .. "'", vim.log.levels.WARN)
  end
end

function M.run_file()
  M.exec(file_cmd())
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
  if input then
    M.exec(cmd .. " < " .. vim.fn.shellescape(input), cwd)
  end
end

--- C/C++: compila com AddressSanitizer + UBSan + STL de debug (vazamentos, acesso inválido,
--- overflow, índice fora do vector...). `thread` = ThreadSanitizer (data races).
function M.run_file_sanitize(thread)
  local ft, file = vim.bo.filetype, vim.api.nvim_buf_get_name(0)
  if not M.compilers[ft] or file == "" then
    vim.notify("Sanitizers: só para arquivos C/C++ salvos", vim.log.levels.WARN, { title = "Runner" })
    return
  end
  local _, why = file_cmd()
  if why then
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
  local cmd = compile_cmd(ft, file, flags, launcher)
  local input = M.input_file(file, false)
  M.exec(cmd .. (input and (" < " .. vim.fn.shellescape(input)) or ""), vim.fs.dirname(file))
end

--- C/C++: compila com -g -O0 e abre o debugger (codelldb) no arquivo atual.
--- Usa input.txt (se existir) como entrada do programa.
function M.debug_file()
  local ft, file = vim.bo.filetype, vim.api.nvim_buf_get_name(0)
  if not M.compilers[ft] or file == "" then
    vim.notify("Debug do arquivo: só C/C++ (outras linguagens: <leader>dc)", vim.log.levels.WARN, { title = "Runner" })
    return
  end
  local _, why = file_cmd()
  if why then
    return vim.notify(why, vim.log.levels.WARN, { title = "Runner" })
  end
  pcall(vim.cmd, "silent! wall")
  vim.fn.mkdir(tmpbin, "p")
  local out = out_path(file)
  local cmd = vim.list_extend(vim.deepcopy(M.compilers[ft]), { "-g", "-O0", file, "-o", out })
  vim.notify("Compilando para debug...", vim.log.levels.INFO, { title = "Runner", id = "runner_debug" })
  vim.system(
    cmd,
    { text = true },
    vim.schedule_wrap(function(res)
      if res.code ~= 0 then
        vim.fn.setqflist(
          {},
          " ",
          { title = "Compilação", lines = vim.split(res.stderr or "", "\n", { trimempty = true }) }
        )
        vim.cmd("botright copen")
        vim.notify(
          "Erro de compilação (veja a quickfix)",
          vim.log.levels.ERROR,
          { title = "Runner", id = "runner_debug" }
        )
        return
      end
      vim.notify("Iniciando debugger", vim.log.levels.INFO, { title = "Runner", id = "runner_debug" })
      local input = M.input_file(file, false)
      require("dap").run({
        type = "codelldb",
        request = "launch",
        name = "Debug: " .. vim.fn.fnamemodify(file, ":t"),
        program = out,
        cwd = vim.fs.dirname(file),
        stopOnEntry = false,
        stdio = input and { input } or nil,
      })
    end)
  )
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

function M.rerun()
  if M.last then
    M.exec(M.last.cmd, M.last.cwd)
  else
    M.action("run")
  end
end

return M
