------------------------------------------------------------------
-- PAINEL DE PROJETO (<leader>r, :Projeto): que projeto é, como vai rodar
-- (argumentos, entrada, classe/alvo), o resultado da última vez e uma letra
-- para cada ação. As letras repetem os atalhos antigos: <leader>r + r =
-- executar (o antigo <leader>rr), + b = compilar, + f = só o arquivo...
-- A lógica fica no executar_projeto.lua (e no cmake.lua); aqui só a tela.
------------------------------------------------------------------
local M = {}
local R = require("custom.codigo.executar_projeto")

M.width = 68

local kinds = {
  platformio = { "󰻠", "Placa (PlatformIO)" },
  cmake = { "󱌢", "CMake" },
  maven = { "󰬷", "Maven" },
  gradle = { "󰬷", "Gradle" },
  laravel = { "󰫐", "Laravel" },
  go = { "󰟓", "Go" },
  cargo = { "󱘗", "Rust (Cargo)" },
  zig = { "", "Zig" },
  julia = { "", "Julia" },
  node = { "󰎙", "Node" },
  terraform = { "󱁢", "Terraform" },
  compose = { "󰡨", "Docker Compose" },
  make = { "󱌣", "Make" },
}

local langs = { cpp = "C++", c = "C", java = "Java", python = "Python", javascript = "JavaScript",
  typescript = "TypeScript", go = "Go", php = "PHP", sh = "Shell", lua = "Lua", julia = "Julia", r = "R",
  rust = "Rust", zig = "Zig", asm = "Assembly", nasm = "Assembly" }

local function home(p)
  return vim.fn.fnamemodify(p, ":~")
end

---@class PainelCtx
---@field project? RunnerProject
---@field root? string
---@field file string
---@field ft string
---@field key? string chave das configurações (raiz do projeto ou o arquivo)

---@return PainelCtx
function M.context()
  local project, root = R.detect()
  local file, ft = vim.api.nvim_buf_get_name(0), vim.bo.filetype
  return { project = project, root = root, file = file, ft = ft, key = root or (file ~= "" and file or nil) }
end

local function cmake_info(root)
  local C = require("custom.codigo.cmake")
  local st = C.state(root)
  return {
    { "Alvo", st.target or "(escolhe ao rodar)" },
    { "Build", st.preset and ("preset " .. st.preset) or (st.build_type .. (st.kit and (" · " .. st.kit.name) or "")) },
  }
end

--- Linhas "Rótulo  valor" do cabeçalho, conforme o tipo
local function info(ctx)
  local rows = {}
  local s = ctx.key and R.settings(ctx.key) or {}
  local name = ctx.project and ctx.project.name
  if ctx.root then
    rows[#rows + 1] = { "Pasta", home(ctx.root) }
  end
  if name == "cmake" then
    vim.list_extend(rows, cmake_info(ctx.root))
    rows[#rows + 1] = { "Argumentos", require("custom.codigo.cmake").state(ctx.root).args ~= ""
      and require("custom.codigo.cmake").state(ctx.root).args or "(nenhum)" }
  elseif name == "maven" then
    local main = R.is_spring(ctx.root) and "Spring Boot (spring-boot:run)"
      or s.main
      or (R.pom_has_main(ctx.root) and "a do pom.xml")
      or "(acha sozinho ao rodar)"
    rows[#rows + 1] = { "Classe", main }
  elseif name == "gradle" then
    rows[#rows + 1] = { "Tarefa", R.is_spring(ctx.root) and "bootRun" or "run" }
  elseif name == "node" then
    local scripts = vim.tbl_keys(R.node_scripts(ctx.root))
    table.sort(scripts)
    rows[#rows + 1] = { "Scripts", R.node_pm(ctx.root) .. " · " .. (#scripts > 0 and table.concat(scripts, ", ") or "(nenhum)") }
  elseif not ctx.project and R.compilers[ctx.ft] then
    rows[#rows + 1] = { "Compilador", table.concat(R.compilers[ctx.ft], " ") }
    rows[#rows + 1] = { "Perfil", R.profile(ctx.file).desc }
  end
  if name ~= "cmake" then
    rows[#rows + 1] = { "Argumentos", (s.args and s.args ~= "") and s.args or "(nenhum)" }
  end
  rows[#rows + 1] = { "Entrada", s.input and home(s.input) or "(nenhuma: teclado)" }
  return rows
end

--- "Última": resultado da última compilação e da última execução
function M.last_line()
  local parts = {}
  local r = R.result
  if r then
    if r.running then
      parts[#parts + 1] = "… compilando"
    elseif r.ok then
      parts[#parts + 1] = ("✓ compilou em %.1f s"):format(r.secs or 0):gsub("%.", ",", 1)
        .. ((r.warnings or 0) > 0 and (" · " .. r.warnings .. " aviso(s)") or "")
    else
      parts[#parts + 1] = "✗ falhou" .. ((r.errors or 0) > 0 and (" · " .. r.errors .. " erro(s), tecla e") or " (tecla e)")
    end
  end
  local x = R.run_result
  if x then
    parts[#parts + 1] = x.running and "rodando" or ("saiu com código " .. tostring(x.code))
  end
  return #parts > 0 and table.concat(parts, "  ·  ") or "(nada ainda)"
end

---@return {[1]:string, [2]:string, [3]:fun(ctx:PainelCtx)}[]
function M.actions(ctx)
  local list = {
    { "r", "Executar", function() R.action("run") end },
    { "b", "Compilar", function() R.action("build") end },
    { "t", "Testar", function() R.action("test") end },
    { "T", "Testar arquivo", function() R.test_file() end },
    { "s", "Tarefas…", function() R.tasks() end },
    { "c", "Comando próprio", function() R.custom() end },
    { "l", "Repetir última", function() R.rerun() end },
    { "e", "Erros (quickfix)", function() vim.cmd("botright copen") end },
    { "a", "Argumentos", M.set_args },
    { "I", "Entrada (arquivo)", M.set_input },
  }
  if R.compilers[ctx.ft] then
    vim.list_extend(list, {
      { "f", "Só este arquivo", function() R.run_file() end },
      { "i", "Arquivo c/ input.txt", function() R.run_file_input() end },
      { "x", "Sanitizers", function() R.run_file_sanitize() end },
      { "X", "ThreadSanitizer", function() R.run_file_sanitize(true) end },
      { "d", "Depurar arquivo", function() R.debug_file() end },
      { "P", "Perfil de compilação…", M.set_profile },
      { "A", "Ver assembly", function() R.show_asm() end },
    })
  else
    list[#list + 1] = { "f", "Só este arquivo", function() R.run_file() end }
  end
  local name = ctx.project and ctx.project.name
  if name == "maven" and not R.is_spring(ctx.root) then
    list[#list + 1] = { "m", "Classe principal…", function(c) R.choose_main(c.root, function() end, true) end }
  elseif name == "cmake" then
    local C = function(fn)
      return function() require("custom.codigo.cmake")[fn]() end
    end
    vim.list_extend(list, {
      { "o", "Alvo…", C("select_target") },
      { "B", "Tipo de build…", C("select_build_type") },
      { "k", "Kit (compilador)…", C("select_kit") },
      { "p", "Preset…", C("select_preset") },
      { "g", "Configurar", C("configure") },
      { "D", "Depurar alvo", C("debug") },
    })
  end
  return list
end

--- Monta as linhas (duas colunas de ações, mesma margem dos dois lados)
---@return string[] lines, {[1]:integer, [2]:string}[] hl
function M.lines(ctx, width)
  width = width or M.width
  local lines, hl = {}, {}
  local function add(l, group)
    -- nada passa da caixa (mesma margem de 2 dos dois lados)
    if vim.fn.strdisplaywidth(l) > width - 2 then
      local n = vim.fn.strchars(l)
      while n > 0 and vim.fn.strdisplaywidth(vim.fn.strcharpart(l, 0, n)) > width - 3 do
        n = n - 1
      end
      l = vim.fn.strcharpart(l, 0, n) .. "…"
    end
    lines[#lines + 1] = l
    if group then
      hl[#hl + 1] = { #lines - 1, group }
    end
  end
  local kind = ctx.project and kinds[ctx.project.name]
  if kind then
    add(("  %s  %s · %s"):format(kind[1], kind[2], vim.fs.basename(ctx.root)), "Title")
  elseif ctx.file ~= "" then
    add(("  󰈔  Arquivo avulso · %s (%s)"):format(vim.fs.basename(ctx.file), langs[ctx.ft] or (ctx.ft ~= "" and ctx.ft or "?")), "Title")
  else
    add("  󰈔  Nenhum projeto nem arquivo", "Title")
  end
  add("")
  if not ctx.project then
    add("  Sem projeto: procurei pom.xml, build.gradle, CMakeLists.txt,", "Comment")
    add("  go.mod, package.json, Makefile… nas pastas acima.", "Comment")
    add("")
  end
  local rows = info(ctx)
  rows[#rows + 1] = { "Última", M.last_line() }
  local label_w = 0
  for _, row in ipairs(rows) do
    label_w = math.max(label_w, vim.fn.strdisplaywidth(row[1]))
  end
  -- valor longo (pasta num tmp do macOS/Windows) é cortado pela esquerda: "…/projeto/app"
  local avail = width - 4 - label_w - 3
  for _, row in ipairs(rows) do
    local value = row[2]
    if vim.fn.strdisplaywidth(value) > avail then
      local n = vim.fn.strchars(value)
      local start = 0
      while start < n and vim.fn.strdisplaywidth(vim.fn.strcharpart(value, start)) > avail - 1 do
        start = start + 1
      end
      value = "…" .. vim.fn.strcharpart(value, start)
    end
    add("  " .. row[1] .. string.rep(" ", label_w - vim.fn.strdisplaywidth(row[1]) + 3) .. value)
  end
  add("  " .. string.rep("─", width - 4), "Comment")
  local acts = M.actions(ctx)
  local col = math.floor((width - 4) / 2)
  local function cell(a)
    local text = a[1] .. "  " .. a[2]
    return text .. string.rep(" ", math.max(1, col - vim.fn.strdisplaywidth(text)))
  end
  for i = 1, #acts, 2 do
    local left = "  " .. cell(acts[i])
    add(left .. (acts[i + 1] and (acts[i + 1][1] .. "  " .. acts[i + 1][2]) or ""))
    hl[#hl + 1] = { #lines - 1, "PainelAcoes", colunas = { 2, acts[i + 1] and #left or nil } }
  end
  return lines, hl
end

--- Argumentos do programa (CMake guarda os dele; o resto fica em projetos.json)
function M.set_args(ctx)
  if ctx.project and ctx.project.name == "cmake" then
    return require("custom.codigo.cmake").set_args()
  end
  if not ctx.key then
    return vim.notify("Salve o arquivo primeiro", vim.log.levels.WARN, { title = "Projeto" })
  end
  local s = R.settings(ctx.key)
  Snacks.input({ prompt = "Argumentos do programa", default = s.args or "" }, function(v)
    if v then
      s.args = vim.trim(v) ~= "" and vim.trim(v) or nil
      R.save_settings()
      vim.notify(s.args and ("Argumentos: " .. s.args) or "Sem argumentos", vim.log.levels.INFO, { title = "Projeto" })
    end
  end)
end

--- Perfil de compilação do arquivo C/C++ avulso (R.profiles); vale para f, i e A
function M.set_profile(ctx)
  if ctx.file == "" then
    return vim.notify("Salve o arquivo primeiro", vim.log.levels.WARN, { title = "Projeto" })
  end
  local s = R.settings(ctx.file)
  local current = R.profile(ctx.file)
  vim.ui.select(R.profiles, {
    prompt = "Perfil de compilação de " .. vim.fs.basename(ctx.file),
    format_item = function(p)
      return (p == current and "● " or "  ") .. p.name .. "  " .. table.concat(p.flags, " ")
    end,
  }, function(p)
    if p then
      s.profile = p.id ~= R.profiles[1].id and p.id or nil
      R.save_settings()
      vim.notify("Perfil: " .. p.desc, vim.log.levels.INFO, { title = "Projeto" })
    end
  end)
end

--- Arquivos candidatos a entrada: *.in e *.txt da pasta do projeto/arquivo
function M.input_candidates(dir)
  local list = {}
  for name, kind in vim.fs.dir(dir, { depth = 2 }) do
    if kind == "file" and (name:match("%.in$") or name:match("%.txt$")) and not name:match("CMakeLists") then
      list[#list + 1] = dir .. "/" .. name
    end
  end
  table.sort(list)
  return list
end

--- Escolhe o arquivo que vira a entrada (stdin) do programa
function M.set_input(ctx)
  if not ctx.key then
    return vim.notify("Salve o arquivo primeiro", vim.log.levels.WARN, { title = "Projeto" })
  end
  local s = R.settings(ctx.key)
  local dir = ctx.root or vim.fs.dirname(ctx.file)
  local items = { "(nenhuma: digitar no terminal)" }
  local is_file = {} -- só os arquivos (no Windows o caminho começa com "C:", não com "/")
  for _, f in ipairs(M.input_candidates(dir)) do
    items[#items + 1] = f
    is_file[f] = true
  end
  items[#items + 1] = "Criar input.txt…"
  vim.ui.select(items, {
    prompt = "Entrada do programa",
    format_item = function(p)
      local cur = (p == s.input) or (not s.input and p == items[1])
      return (cur and "● " or "  ") .. ((is_file[p] and vim.fs.relpath(dir, p)) or p)
    end,
  }, function(p, idx)
    if not p then
      return
    end
    if idx == 1 then
      s.input = nil
    elseif idx == #items then
      local path = dir .. "/input.txt"
      if not vim.uv.fs_stat(path) then
        vim.fn.writefile({}, path)
      end
      s.input = path
      vim.cmd("vsplit " .. vim.fn.fnameescape(path))
    else
      s.input = p
    end
    R.save_settings()
    vim.notify(s.input and ("Entrada: " .. home(s.input)) or "Entrada: teclado", vim.log.levels.INFO, { title = "Projeto" })
  end)
end

function M.open()
  R.focus_code() -- aberto de dentro do terminal/quickfix: age no arquivo de código
  local ctx = M.context()
  local keys = {}
  for _, a in ipairs(M.actions(ctx)) do
    keys[#keys + 1] = {
      a[1],
      function(_, view)
        view.close() -- volta para a janela de código antes de agir
        a[3](ctx)
      end,
      a[2],
    }
  end
  return require("custom.base.janela_de_lista").view({
    title = "Projeto",
    width = M.width,
    fit = true,
    refresh_key = false,
    footer = { "letra = ação" },
    keys = keys,
    render = function(set)
      -- terminal estreito: a janela encolhe (janela_de_lista.lua) e o conteúdo acompanha
      local lines, hl = M.lines(ctx, math.min(M.width, vim.o.columns - 4))
      set(lines, nil, hl)
    end,
  })
end

return M
