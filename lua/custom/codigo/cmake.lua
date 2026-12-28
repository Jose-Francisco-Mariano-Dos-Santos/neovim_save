------------------------------------------------------------------
-- CMAKE: configurar / compilar / executar / depurar / testar sem plugin.
-- (substitui o cmake-tools.nvim)
--
-- Raiz = o CMakeLists.txt mais externo acima do arquivo atual.
-- Pasta de build = <raiz>/build (o clangd acha o compile_commands.json lá),
-- ou a binaryDir do preset escolhido (CMakePresets.json).
-- Os alvos vêm da CMake File API (<build>/.cmake/api/v1/reply), então
-- <leader>ms lista os executáveis de verdade (add_executable), com o caminho.
--
-- Kit    = compilador usado (g++, g++-13, clang++, cross...), <leader>mk.
--          Trocar exige apagar a pasta de build (o CMake fixa o compilador).
-- Preset = configuração nomeada do CMakePresets.json/CMakeUserPresets.json
--          (cmake --preset X), <leader>mp. Com preset, o gerador, o tipo de
--          build, a pasta e o compilador vêm dele (kit e <leader>mB ficam de fora).
--
-- Tipo de build, kit, preset, alvo e argumentos ficam salvos por projeto em
-- stdpath("state")/cmake.json.
------------------------------------------------------------------
local M = {}
local uv = vim.uv
local esc = vim.fn.shellescape

M.build_types = { "Debug", "Release", "RelWithDebInfo", "MinSizeRel" }

local function exists(p)
  return uv.fs_stat(p) ~= nil
end

local function read_json(path)
  local f = io.open(path, "r")
  if not f then
    return nil
  end
  local ok, data = pcall(vim.json.decode, f:read("*a"))
  f:close()
  return ok and data or nil
end

local notify = require("custom.base.avisos_e_perguntas").notifier("CMake", { id = "custom_cmake" })

local function jobs()
  return require("custom.base.nucleos_cpu").jobs()
end

---------------------------------------------------------------
-- Projeto e estado salvo
---------------------------------------------------------------
--- CMakeLists.txt mais externo acima do buffer (ou do cwd)
---@return string?
function M.root(buf)
  local name = vim.bo[buf or 0].buftype == "" and vim.api.nvim_buf_get_name(buf or 0) or "" -- terminal/quickfix: usa o cwd
  local start = name ~= "" and name or (vim.fn.getcwd() .. "/_")
  local root
  local home = vim.fs.normalize(vim.uv.os_homedir() or "~") -- $HOME não existe no Windows
  for dir in vim.fs.parents(start) do
    if exists(dir .. "/CMakeLists.txt") then
      root = dir
    end
    if vim.fs.normalize(dir) == home then
      break
    end
  end
  return root
end

---@class CMakeKit
---@field name string
---@field cxx string
---@field cc? string
---@field version string

---@class CMakeState
---@field build_type string
---@field args string
---@field target? string
---@field kit? CMakeKit
---@field preset? string
---@field preset_dir? string pasta de build real do preset (lida da saída do cmake)

local saved = require("custom.base.ajustes_salvos").abrir(vim.fn.stdpath("state") .. "/cmake.json")

local function save()
  saved.salvar()
end

---@return CMakeState
function M.state(root)
  local st = saved.pegar(root) ---@type CMakeState
  st.build_type = st.build_type or "Debug"
  st.args = st.args or ""
  return st
end

---------------------------------------------------------------
-- Presets (CMakePresets.json / CMakeUserPresets.json)
---------------------------------------------------------------
function M.has_presets(root)
  return exists(root .. "/CMakePresets.json") or exists(root .. "/CMakeUserPresets.json")
end

--- Presets de configuração visíveis: {name, desc}. Usa o próprio cmake
--- (resolve include/condition); se falhar, lê os JSON. Sem travar a tela → cb(lista)
function M.presets(root, cb)
  local function parse(out)
    local list = {}
    for line in out:gmatch("[^\r\n]+") do
      local name, desc = line:match('^%s+"(.-)"%s*%-?%s*(.*)$')
      if name then
        list[#list + 1] = { name = name, desc = desc }
      end
    end
    if #list == 0 then
      for _, file in ipairs({ "CMakePresets.json", "CMakeUserPresets.json" }) do
        for _, p in ipairs((read_json(root .. "/" .. file) or {}).configurePresets or {}) do
          if not p.hidden then
            list[#list + 1] = { name = p.name, desc = p.displayName or "" }
          end
        end
      end
    end
    cb(list)
  end
  local ok = pcall(
    vim.system,
    { "cmake", "--list-presets=configure" },
    { text = true, cwd = root, timeout = 10000 },
    vim.schedule_wrap(function(res)
      parse(res.stdout or "")
    end)
  )
  if not ok then
    parse("")
  end
end

--- binaryDir do preset (segue "inherits" e expande as macros mais comuns)
local function preset_binary_dir(root, name)
  local by = {}
  for _, file in ipairs({ "CMakePresets.json", "CMakeUserPresets.json" }) do
    for _, p in ipairs((read_json(root .. "/" .. file) or {}).configurePresets or {}) do
      by[p.name] = p
    end
  end
  local function find(n, seen)
    local p = by[n]
    if not p or seen[n] then
      return nil
    end
    seen[n] = true
    if p.binaryDir then
      return p.binaryDir
    end
    local parents = type(p.inherits) == "string" and { p.inherits } or p.inherits or {}
    for _, parent in ipairs(parents) do
      local dir = find(parent, seen)
      if dir then
        return dir
      end
    end
  end
  local dir = find(name, {})
  if not dir then
    return nil
  end
  local macros = {
    sourceDir = root,
    presetName = name,
    sourceParentDir = vim.fs.dirname(root),
    sourceDirName = vim.fs.basename(root),
  }
  dir = dir
    :gsub("%${(%w+)}", function(k)
      return macros[k]
    end)
    :gsub("%$env{([%w_]+)}", function(k)
      return vim.env[k] or ""
    end)
  if vim.fn.isabsolutepath(dir) == 0 then -- "/..." ou "C:/..." (Windows)
    dir = root .. "/" .. dir
  end
  return vim.fs.normalize(dir)
end

function M.build_dir(root)
  local st = M.state(root)
  if st.preset then
    return st.preset_dir or preset_binary_dir(root, st.preset) or (root .. "/build")
  end
  return root .. "/build"
end

--- pasta de build relativa à raiz (os comandos rodam na raiz), já escapada
local function bdir(root)
  local dir = M.build_dir(root)
  return esc(vim.fs.relpath(root, dir) or dir)
end

local function cache_value(root, key)
  local f = io.open(M.build_dir(root) .. "/CMakeCache.txt", "r")
  if not f then
    return nil
  end
  local text = f:read("*a")
  f:close()
  return text:match("\n" .. key .. ":[%w_]+=([^\n]*)")
end

---------------------------------------------------------------
-- Kits (compiladores encontrados no PATH)
---------------------------------------------------------------
local function is_cxx(name)
  name = name:gsub("%.exe$", "") -- Windows: g++.exe, clang++.exe
  return name:match("^g%+%+%-?%d*$") or name:match("^clang%+%+%-?%d*$") or name:match("^[%w_]+%-[%w_%-]*g%+%+%-?%d*$")
end

--- compiladores do PATH com a versão de cada um, sem travar a tela
---@param cb fun(kits: CMakeKit[])
function M.kits(cb)
  local best = {} ---@type table<string, string> realpath -> caminho com o menor nome
  -- o PATH é separado por ";" no Windows e ":" no resto
  local sep = vim.fn.has("win32") == 1 and ";" or ":"
  for dir in (vim.env.PATH or ""):gmatch("[^" .. sep .. "]+") do
    local handle = uv.fs_scandir(dir)
    while handle do
      local name = uv.fs_scandir_next(handle)
      if not name then
        break
      end
      if is_cxx(name) then
        local path = dir .. "/" .. name
        local real = uv.fs_realpath(path)
        if real and vim.fn.executable(path) == 1 and (not best[real] or #name < #vim.fs.basename(best[real])) then
          best[real] = path
        end
      end
    end
  end
  local kits, left = {}, vim.tbl_count(best)
  local function done()
    table.sort(kits, function(a, b)
      return a.name < b.name
    end)
    cb(kits)
  end
  if left == 0 then
    return done()
  end
  for _, cxx in pairs(best) do
    local name = vim.fs.basename(cxx)
    local cc = vim.fs.dirname(cxx) .. "/" .. name:gsub("clang%+%+", "clang"):gsub("g%+%+", "gcc")
    local kit = { name = name, cxx = cxx, cc = vim.fn.executable(cc) == 1 and cc or nil, version = "" }
    kits[#kits + 1] = kit
    local function got(res)
      kit.version = ((res and res.stdout or ""):match("^[^\r\n]*") or "")
      left = left - 1
      if left == 0 then
        done()
      end
    end
    local ok = pcall(vim.system, { cxx, "--version" }, { text = true, timeout = 5000 }, vim.schedule_wrap(got))
    if not ok then
      vim.schedule(got)
    end
  end
end

---------------------------------------------------------------
-- Alvos (CMake File API)
---------------------------------------------------------------
local function reply_index(root)
  local dir = M.build_dir(root) .. "/.cmake/api/v1/reply"
  local latest
  if exists(dir) then
    for name in vim.fs.dir(dir) do
      if name:match("^index%-.+%.json$") and (not latest or name > latest) then
        latest = name
      end
    end
  end
  return latest and (dir .. "/" .. latest)
end

--- Alvo com janela própria (liga glfw/SDL/raylib/SFML/Qt/OpenGL/Vulkan)? Aí o
--- terminal não pega o teclado: os atalhos continuam funcionando com o jogo aberto.
local gui_libs = { "glfw", "sdl", "raylib", "sfml", "qt%d", "libgl%.", "opengl", "vulkan", "glut", "gtk", "x11" }
function M.is_gui(tj)
  for _, frag in ipairs(tj.link and tj.link.commandFragments or {}) do
    local f = (frag.fragment or ""):lower()
    for _, lib in ipairs(gui_libs) do
      if f:find(lib) then
        return true
      end
    end
  end
  return false
end

---@return {name:string, type:string, path?:string, gui:boolean}[]
function M.targets(root)
  local idx = reply_index(root)
  local index = idx and read_json(idx)
  local ref = index and index.reply and index.reply["codemodel-v2"]
  if not (ref and ref.jsonFile) then
    return {}
  end
  local dir = vim.fs.dirname(idx)
  local model = read_json(dir .. "/" .. ref.jsonFile)
  -- geradores multi-config (Visual Studio, Ninja Multi-Config) têm uma
  -- configuração por tipo de build: usa a do tipo escolhido
  local confs = model and model.configurations or {}
  local conf = confs[1]
  for _, c in ipairs(confs) do
    if c.name == M.state(root).build_type then
      conf = c
    end
  end
  local list = {}
  for _, t in ipairs(conf and conf.targets or {}) do
    local tj = read_json(dir .. "/" .. t.jsonFile) or {}
    local path = tj.artifacts and tj.artifacts[1] and tj.artifacts[1].path
    if path and vim.fn.isabsolutepath(path) == 0 then -- "/..." ou "C:/..." (Windows)
      path = M.build_dir(root) .. "/" .. path
    end
    list[#list + 1] = { name = t.name, type = tj.type or "?", path = path, gui = M.is_gui(tj) }
  end
  table.sort(list, function(a, b)
    return a.name < b.name
  end)
  return list
end

function M.executables(root)
  return vim.tbl_filter(function(t)
    return t.type == "EXECUTABLE" and t.path ~= nil
  end, M.targets(root))
end

---------------------------------------------------------------
-- Configuração (só quando precisa)
---------------------------------------------------------------
local function needs_configure(root)
  local st = M.state(root)
  return not exists(M.build_dir(root) .. "/CMakeCache.txt")
    or not reply_index(root)
    or (not st.preset and cache_value(root, "CMAKE_BUILD_TYPE") ~= st.build_type)
end

function M.configure_cmd(root)
  local st = M.state(root)
  if st.preset then
    return { "cmake", "--preset", st.preset, "-DCMAKE_EXPORT_COMPILE_COMMANDS=ON" }
  end
  local cmd = {
    "cmake",
    "-S",
    root,
    "-B",
    M.build_dir(root),
    "-DCMAKE_BUILD_TYPE=" .. st.build_type,
    "-DCMAKE_EXPORT_COMPILE_COMMANDS=ON",
  }
  if st.kit then
    cmd[#cmd + 1] = "-DCMAKE_CXX_COMPILER=" .. st.kit.cxx
    if st.kit.cc then
      cmd[#cmd + 1] = "-DCMAKE_C_COMPILER=" .. st.kit.cc
    end
  end
  -- o gerador só pode ser escolhido na primeira configuração
  if not exists(M.build_dir(root) .. "/CMakeCache.txt") and vim.fn.executable("ninja") == 1 then
    vim.list_extend(cmd, { "-G", "Ninja" })
  end
  return cmd
end

local function show_errors(title, res, root)
  -- "CMake Error at CMakeLists.txt:6" vira item com arquivo e linha (relativo à raiz)
  require("custom.codigo.executar_projeto").quickfix(
    title,
    (res.stdout or "") .. "\n" .. (res.stderr or ""),
    root,
    true
  )
  notify(title .. ": erro (veja a quickfix)", vim.log.levels.ERROR)
end

--- O cache foi criado noutra pasta (projeto copiado/movido)? Aí todo configure/build falha.
function M.cache_moved(root)
  local home = cache_value(root, "CMAKE_HOME_DIRECTORY")
  if not home then
    return false
  end
  local a, b = uv.fs_realpath(home) or vim.fs.normalize(home), uv.fs_realpath(root) or vim.fs.normalize(root)
  return a ~= b
end

--- compile_commands.json na raiz: o clangd procura nela antes de <raiz>/build.
--- Link velho (ex: out/Debug do cmake-tools) → troca. Arquivo comum → não mexe, avisa.
--- Sem nada na raiz e build em <raiz>/build → não cria (o clangd já acha lá).
--- Retorna true se mudou algo (aí o clangd precisa reiniciar).
function M.link_compile_commands(root)
  local dir = M.build_dir(root)
  local src = dir .. "/compile_commands.json"
  local dst = root .. "/compile_commands.json"
  if not exists(src) or vim.fs.normalize(dir) == vim.fs.normalize(root) then
    return false
  end
  local st = M.state(root)
  local lst = uv.fs_lstat(dst)
  if lst and lst.type == "link" then
    local target = uv.fs_readlink(dst)
    if target and vim.fs.normalize(target) == vim.fs.normalize(src) then
      return false
    end
    uv.fs_unlink(dst)
  elseif lst and not st.cc_copy then
    notify(
      "compile_commands.json na raiz não é um link para "
        .. vim.fn.fnamemodify(dir, ":~:.")
        .. ": o clangd pode estar usando flags velhas (apague-o se não for seu)",
      vim.log.levels.WARN
    )
    return false
  elseif not lst and vim.fs.normalize(dir) == vim.fs.normalize(root .. "/build") then
    return false
  end
  if require("custom.base.sistema_operacional").is_win then
    -- link simbólico no Windows exige permissão de admin: copia (e lembra que a cópia é nossa)
    uv.fs_copyfile(src, dst)
    st.cc_copy = true
  else
    uv.fs_symlink(src, dst)
  end
  save()
  return true
end

local function write_query(root)
  local query = M.build_dir(root) .. "/.cmake/api/v1/query"
  vim.fn.mkdir(query, "p")
  io.open(query .. "/codemodel-v2", "w"):close()
end

local function describe(root)
  local st = M.state(root)
  if st.preset then
    return "preset " .. st.preset
  end
  return st.build_type .. (st.kit and (" · " .. st.kit.name) or "")
end

--- Para a statusline: "󱌢 alvo · Debug" quando o buffer está num projeto CMake.
--- A raiz fica guardada no buffer (não refaz a busca a cada redesenho).
function M.status()
  local buf = vim.api.nvim_get_current_buf()
  local root = vim.b[buf].custom_cmake_root
  if root == nil then
    root = M.root(buf) or false
    vim.b[buf].custom_cmake_root = root
  end
  if not root then
    return ""
  end
  return ("󱌢 %s · %s"):format(M.state(root).target or "sem alvo", describe(root))
end

--- O compilador salvo (<leader>mk) foi desinstalado? Volta ao padrão e diz.
--- → true se a pasta de build foi feita com ele (o CMake fixa o compilador nela)
function M.drop_missing_kit(root)
  local st = M.state(root)
  if st.preset or not st.kit or vim.fn.executable(st.kit.cxx) == 1 then
    return false
  end
  local gone = st.kit.cxx
  st.kit = nil
  save()
  notify(
    ("O compilador escolhido (%s) não existe mais: usando o padrão do sistema (<leader>mk escolhe outro)"):format(
      gone
    ),
    vim.log.levels.WARN
  )
  return cache_value(root, "CMAKE_CXX_COMPILER") ~= nil
end

--- Configura se preciso (ou se `force`) e chama `cb` quando estiver pronto
function M.ensure(root, force, cb)
  if M.drop_missing_kit(root) then
    return M.wipe_and_configure(
      root,
      "A pasta de build foi feita com o compilador que não existe mais: precisa ser refeita.",
      nil,
      cb
    )
  end
  if M.cache_moved(root) then
    return M.wipe_and_configure(
      root,
      "A pasta de build foi criada noutro lugar (projeto copiado ou movido): assim o CMake não compila.",
      function()
        notify("Sem apagar a pasta de build o projeto não configura (<leader>mG apaga e refaz)", vim.log.levels.ERROR)
      end,
      cb
    )
  end
  if not force and not needs_configure(root) then
    return cb()
  end
  local st = M.state(root)
  local old_dir = st.cc_dir
  write_query(root)
  notify(("Configurando (%s)..."):format(describe(root)))
  local function configure(retry)
    vim.system(
      M.configure_cmd(root),
      { text = true, cwd = root },
      vim.schedule_wrap(function(res)
        if res.code ~= 0 then
          return show_errors("CMake configure", res, root)
        end
        -- preset: a pasta real vem da saída do cmake ("Build files have been written to: ...")
        local written = (res.stdout or ""):match("Build files have been written to: ([^\n]+)")
        if st.preset and written and vim.fs.normalize(written) ~= M.build_dir(root) then
          st.preset_dir = vim.fs.normalize(written)
          save()
          if not retry and not reply_index(root) then
            write_query(root)
            return configure(true) -- de novo, agora com a query da File API no lugar certo
          end
        end
        notify(("Configurado: %s · %s"):format(describe(root), vim.fn.fnamemodify(M.build_dir(root), ":~:.")))
        -- o clangd só enxerga um compile_commands.json novo (ou noutra pasta) depois de reiniciar
        local linked = M.link_compile_commands(root)
        st.cc_dir = M.build_dir(root)
        save()
        if (linked or old_dir ~= st.cc_dir) and #vim.lsp.get_clients({ name = "clangd" }) > 0 then
          pcall(vim.cmd, "LspRestart clangd")
        end
        cb()
      end)
    )
  end
  configure(false)
end

local function with_root(fn)
  return function(...)
    local root = M.root()
    if not root then
      notify(
        "Nenhum CMakeLists.txt acima deste arquivo (abra um arquivo do projeto; projeto novo: <leader>Tn → cpp/projeto-cmake)",
        vim.log.levels.WARN
      )
      return
    end
    if vim.fn.executable("cmake") == 0 then
      return notify(
        "cmake não está instalado (ou não está no PATH): :DevCheck mostra como instalar",
        vim.log.levels.ERROR
      )
    end
    return fn(root, ...)
  end
end

--- roda na raiz do projeto, então a pasta de build é relativa a ela
--- --config/-C: escolhe o tipo nos geradores multi-config (os outros ignoram)
local function config_flag(root, flag)
  local st = M.state(root)
  return st.preset and "" or (" %s %s"):format(flag, st.build_type)
end

local function build_cmd(root, target)
  local cmd = ("cmake --build %s -j %d%s"):format(bdir(root), jobs(), config_flag(root, "--config"))
  return target and (cmd .. " --target " .. esc(target)) or cmd
end

--- o mesmo build como lista (vim.system, sem shell)
function M.build_args(root, target)
  local st = M.state(root)
  local cmd = { "cmake", "--build", M.build_dir(root), "-j", tostring(jobs()) }
  if not st.preset then
    vim.list_extend(cmd, { "--config", st.build_type })
  end
  if target then
    vim.list_extend(cmd, { "--target", target })
  end
  return cmd
end

--- compila fora do terminal: erros vão para a quickfix; depois chama on_ok
local function compile(root, target, on_ok)
  require("custom.codigo.executar_projeto").compile(
    M.build_args(root, target),
    root,
    "CMake build" .. (target and (" (" .. target .. ")") or ""),
    on_ok
  )
end

--- Apaga a pasta de build só se for mesmo uma pasta de build separada:
--- tem CMakeCache.txt e não é a raiz nem fica acima dela (preset com
--- binaryDir = ${sourceDir} apagaria o projeto inteiro)
local function delete_build_dir(root, dir)
  local r, d = vim.fs.normalize(root), vim.fs.normalize(dir)
  if d == r or vim.startswith(r .. "/", d .. "/") or not exists(d .. "/CMakeCache.txt") then
    notify(
      "Não apago " .. vim.fn.fnamemodify(d, ":~") .. ": não é uma pasta de build separada do código",
      vim.log.levels.ERROR
    )
    return false
  end
  vim.fn.delete(d, "rf")
  return true
end

--- Apaga a pasta de build atual (pede confirmação) e configura do zero; depois chama `cb`
function M.wipe_and_configure(root, question, on_cancel, cb)
  local dir = M.build_dir(root)
  if exists(dir .. "/CMakeCache.txt") then
    if vim.fn.confirm(question .. "\nApagar " .. vim.fn.fnamemodify(dir, ":~:.") .. "?", "&Sim\n&Não", 2) ~= 1 then
      return on_cancel and on_cancel()
    end
    if not delete_build_dir(root, dir) then
      return on_cancel and on_cancel()
    end
  end
  M.ensure(root, true, cb or function() end)
end
local wipe_and_configure = M.wipe_and_configure

--- Separa argumentos como o shell: respeita "aspas duplas", 'simples' e \
--- (assim o debug recebe os mesmos argumentos que o <leader>mr). No Windows a \ é
--- parte do caminho (C:\dados\x): lá só \" vale como escape, e ' é uma letra comum
---@param win? boolean para testes
function M.split_args(s, win)
  if win == nil then
    win = require("custom.base.sistema_operacional").is_win
  end
  local function escape(i)
    return i < #s and (not win or s:sub(i + 1, i + 1) == '"')
  end
  local args, cur, quote, has = {}, {}, nil, false
  local i = 1
  while i <= #s do
    local c = s:sub(i, i)
    if quote then
      if c == quote then
        quote = nil
      elseif c == "\\" and quote == '"' and escape(i) then
        i = i + 1
        cur[#cur + 1] = s:sub(i, i)
      else
        cur[#cur + 1] = c
      end
    elseif c == '"' or (c == "'" and not win) then
      quote, has = c, true
    elseif c == "\\" and escape(i) then
      i = i + 1
      cur[#cur + 1], has = s:sub(i, i), true
    elseif c:match("%s") then
      if has or #cur > 0 then
        args[#args + 1] = table.concat(cur)
      end
      cur, has = {}, false
    else
      cur[#cur + 1] = c
    end
    i = i + 1
  end
  if has or #cur > 0 then
    args[#args + 1] = table.concat(cur)
  end
  return args
end

---------------------------------------------------------------
-- Alvo escolhido
---------------------------------------------------------------
local function choose(root, cb)
  local exes = M.executables(root)
  if #exes == 0 then
    notify("Nenhum executável no projeto (falta add_executable?)", vim.log.levels.WARN)
    return
  end
  vim.ui.select(exes, {
    prompt = "Alvo para executar/depurar",
    format_item = function(t)
      local mark = t.name == M.state(root).target and "● " or "  "
      return mark .. t.name .. "  →  " .. vim.fn.fnamemodify(t.path, ":~:.")
    end,
  }, function(t)
    if t then
      M.state(root).target = t.name
      save()
      notify("Alvo: " .. t.name)
      if cb then
        cb(t)
      end
    end
  end)
end

--- Alvo salvo; se não houver, usa o único executável ou pergunta
local function current_target(root, cb)
  local exes = M.executables(root)
  local st = M.state(root)
  for _, t in ipairs(exes) do
    if t.name == st.target then
      return cb(t)
    end
  end
  if #exes == 1 then
    st.target = exes[1].name
    save()
    return cb(exes[1])
  end
  choose(root, cb)
end

---------------------------------------------------------------
-- Ações
---------------------------------------------------------------
M.select_target = with_root(function(root)
  M.ensure(root, false, function()
    choose(root)
  end)
end)

M.configure = with_root(function(root)
  M.ensure(root, true, function() end)
end)

M.reset = with_root(function(root)
  local dir = M.build_dir(root)
  if not exists(dir .. "/CMakeCache.txt") then
    return M.ensure(root, true, function() end) -- nada para apagar
  end
  if
    vim.fn.confirm("Apagar " .. vim.fn.fnamemodify(dir, ":~:.") .. " e configurar do zero?", "&Sim\n&Não", 2) == 1
  then
    if delete_build_dir(root, dir) then
      M.ensure(root, true, function() end)
    end
  end
end)

M.build = with_root(function(root)
  M.ensure(root, false, function()
    compile(root, nil)
  end)
end)

--- Linha que roda o executável do alvo (na raiz): argumentos + entrada do painel.
--- Linux/macOS: './build/app' · Windows (cmd.exe não aceita "./" nem "/"): "build\app.exe"
function M.run_cmd(root, t)
  local O = require("custom.base.sistema_operacional")
  local R = require("custom.codigo.executar_projeto")
  local rel = vim.fs.relpath(root, t.path)
  local exe = rel and ("./" .. rel) or t.path
  if O.is_win then
    exe = (rel or t.path):gsub("/", "\\")
  end
  local args = M.state(root).args
  local cmd = O.quote(exe) .. (args ~= "" and (" " .. args) or "")
  return R.apply_io(cmd, { input = R.settings(root).input })
end

local function run(root)
  M.ensure(root, false, function()
    current_target(root, function(t)
      compile(root, t.name, function()
        -- no terminal só o programa (a compilação já passou)
        local R = require("custom.codigo.executar_projeto")
        R.exec(M.run_cmd(root, t), root, { focus = not t.gui })
        -- <leader>rl recompila antes de rodar, e o mesmo projeto (não o do arquivo aberto depois)
        R.last.redo = function()
          run(root)
        end
      end)
    end)
  end)
end
M.run = with_root(run)

local function test(root)
  M.ensure(root, false, function()
    compile(root, nil, function()
      local cmd = ("ctest --test-dir %s --output-on-failure -j %d%s"):format(
        bdir(root),
        jobs(),
        config_flag(root, "-C")
      )
      local R = require("custom.codigo.executar_projeto")
      R.exec(cmd, root)
      R.last.redo = function()
        test(root)
      end
    end)
  end)
end
M.test = with_root(test)

M.clean = with_root(function(root)
  if not exists(M.build_dir(root) .. "/CMakeCache.txt") then
    return notify("Nada para limpar (projeto não configurado)")
  end
  compile(root, "clean")
end)

M.debug = with_root(function(root)
  local st = M.state(root)
  if not st.preset and (st.build_type == "Release" or st.build_type == "MinSizeRel") then
    st.build_type = "Debug"
    save()
    notify("Debug precisa de símbolos: tipo de build trocado para Debug", vim.log.levels.WARN)
  end
  M.ensure(root, false, function()
    current_target(root, function(t)
      compile(root, t.name, function()
        notify("Iniciando debugger: " .. t.name)
        require("dap").run({
          type = "codelldb",
          request = "launch",
          name = "CMake: " .. t.name,
          program = t.path,
          args = M.split_args(st.args),
          cwd = root,
          stopOnEntry = false,
        })
      end)
    end)
  end)
end)

M.select_build_type = with_root(function(root)
  local st = M.state(root)
  if st.preset then
    return notify("O tipo de build vem do preset '" .. st.preset .. "' (troque em <leader>mp)", vim.log.levels.WARN)
  end
  vim.ui.select(M.build_types, {
    prompt = "Tipo de build",
    format_item = function(t)
      return (t == st.build_type and "● " or "  ") .. t
    end,
  }, function(t)
    if t and t ~= st.build_type then
      st.build_type = t
      save()
      M.ensure(root, true, function() end)
    end
  end)
end)

M.select_kit = with_root(function(root)
  local st = M.state(root)
  if st.preset then
    return notify("O compilador vem do preset '" .. st.preset .. "' (troque em <leader>mp)", vim.log.levels.WARN)
  end
  local items = { { name = "(padrão do sistema)", version = "o CMake escolhe (normalmente c++/cc)" } }
  M.kits(function(found)
    vim.list_extend(items, found)
    vim.ui.select(items, {
      prompt = "Kit (compilador)",
      format_item = function(k)
        local current = (st.kit and st.kit.cxx == k.cxx) or (not st.kit and not k.cxx)
        return (current and "● " or "  ") .. k.name .. "  " .. k.version
      end,
    }, function(k)
      if not k or (st.kit and st.kit.cxx == k.cxx) or (not st.kit and not k.cxx) then
        return
      end
      local old = st.kit
      st.kit = k.cxx and k or nil
      save()
      wipe_and_configure(root, "Trocar o compilador exige configurar do zero.", function()
        st.kit = old
        save()
      end)
    end)
  end)
end)

M.select_preset = with_root(function(root)
  local st = M.state(root)
  if not M.has_presets(root) then
    return notify("Este projeto não tem CMakePresets.json nem CMakeUserPresets.json", vim.log.levels.WARN)
  end
  local items = { { name = "(sem preset)", desc = "build/ com tipo, kit e -B escolhidos aqui" } }
  M.presets(root, function(found)
    vim.list_extend(items, found)
    vim.ui.select(items, {
      prompt = "Preset de configuração",
      format_item = function(p)
        local current = (st.preset == p.name) or (not st.preset and p.name == "(sem preset)")
        return (current and "● " or "  ") .. p.name .. (p.desc ~= "" and ("  — " .. p.desc) or "")
      end,
    }, function(p)
      if not p then
        return
      end
      local name = p.name ~= "(sem preset)" and p.name or nil
      if name == st.preset then
        return
      end
      st.preset, st.preset_dir, st.target = name, nil, nil
      save()
      M.ensure(root, true, function() end)
    end)
  end)
end)

M.set_args = with_root(function(root)
  local st = M.state(root)
  Snacks.input({ prompt = "Argumentos do programa", default = st.args }, function(args)
    if args then
      st.args = args
      save()
      notify(args == "" and "Sem argumentos" or ("Argumentos: " .. args))
    end
  end)
end)

M.info = with_root(function(root)
  local st = M.state(root)
  local lines = {
    "Raiz:       " .. vim.fn.fnamemodify(root, ":~"),
    "Build:      " .. vim.fn.fnamemodify(M.build_dir(root), ":~"),
    "Preset:     "
      .. (st.preset or (M.has_presets(root) and "(nenhum; <leader>mp escolhe)" or "(projeto sem presets)")),
    "Gerador:    " .. (cache_value(root, "CMAKE_GENERATOR") or "(não configurado)"),
    "Kit:        " .. (st.preset and "(do preset)" or st.kit and st.kit.name or "(padrão do sistema)"),
    "Compilador: " .. (cache_value(root, "CMAKE_CXX_COMPILER") or "?"),
    "Tipo:       " .. (st.preset and (cache_value(root, "CMAKE_BUILD_TYPE") or "?") .. " (do preset)" or st.build_type),
    "Alvo:       " .. (st.target or "(nenhum escolhido)"),
    "Argumentos: " .. (st.args ~= "" and st.args or "(nenhum)"),
    "Núcleos:    " .. require("custom.base.nucleos_cpu").describe(),
  }
  notify(table.concat(lines, "\n"))
end)

--- Tarefas para <leader>rs (comandos de shell, rodam na raiz)
function M.tasks(root)
  local st = M.state(root)
  local dir = bdir(root)
  local tasks = {
    st.preset and ("cmake --preset " .. esc(st.preset))
      or ("cmake -S . -B %s -DCMAKE_BUILD_TYPE=%s -DCMAKE_EXPORT_COMPILE_COMMANDS=ON"):format(dir, st.build_type),
    build_cmd(root),
    ("ctest --test-dir %s --output-on-failure -j %d%s"):format(dir, jobs(), config_flag(root, "-C")),
    build_cmd(root, "clean"),
  }
  for _, t in ipairs(M.targets(root)) do
    if t.type ~= "UTILITY" then
      tasks[#tasks + 1] = build_cmd(root, t.name)
    end
  end
  return tasks
end

return M
