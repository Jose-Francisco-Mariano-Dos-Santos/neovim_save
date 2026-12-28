------------------------------------------------------------------
-- TEMPLATES
--
-- Pasta: ~/.config/nvim/templates/<categoria>/<nome>
--   * arquivo comum (ex: cpp/main_hello.cpp) -> template de ARQUIVO
--   * arquivo .tree (ex: projects/react.tree) -> template de ESTRUTURA (manifesto)
--
-- Uso (nada depende de um arquivo base aberto):
--   :Template        escolhe um template e cria arquivo/estrutura onde você quiser
--                    (se o buffer atual for um arquivo novo e vazio, aplica nele)
--   :TemplateApply   aplica um template de arquivo no buffer atual
--   :TemplateExport  seleciona pastas/arquivos e gera um .tree com eles
--
-- Variáveis no conteúdo:
--   {{_date_}} {{_author_}} {{_email_}} {{_file_name_}} {{_upper_file_}}
--   {{_camel_file_}} {{_cursor_}} (posição final do cursor)
--   {{_senha_}}             (.tree) senha aleatória, igual no projeto todo
--   {{_variable_}}          pergunta toda vez
--   {{_ask:Nome_}}          pergunta uma vez por nome
--   {{_lua:expressão_}}     avalia Lua (ambiente isolado)
--
-- Manifesto (.tree):
--   # @no-header                 (opcional) não gera cabeçalho de autor
--   # @escolha nome "Título": a=Opção A | b=Opção B   (ver resolve_choices)
--   pasta(
--     arquivo.ext,               arquivo vazio (+ cabeçalho)
--     outro.ext: <<<EOF
--     conteúdo literal
--     EOF,
--     sub( ... ),
--     !npm install,              executa comando na pasta atual
--     ?bin:git                   verifica dependência (bin/npm/pip/cargo/apt/plugin)
--   )
------------------------------------------------------------------
local uteis = require("custom.projetos.executar_e_compactar")
local trim = uteis.trim

local M = {}
M.dir = vim.fn.stdpath("config") .. "/templates"

local CURSOR = "\2CURSOR\2"
local unpack = unpack or table.unpack

---------------------------------------------------------------
-- 1) Motor de expansão de variáveis
---------------------------------------------------------------
local named_var_cache = {}

local function to_camel(str)
  local parts = {}
  local up = true
  for idx = 1, #str do
    local c = str:sub(idx, idx)
    if c == "_" or c == "-" then
      up = true
    else
      parts[#parts + 1] = up and c:upper() or c
      up = false
    end
  end
  return table.concat(parts)
end

-- {{_ask:Nome_}} -> pergunta UMA vez por nome distinto
-- (o nome pode ter espaços/acentos/dicas: {{_ask:Módulo (ex: github.com/voce/api)_}})
-- Todos são nomes (pasta, projeto, classe, pacote...): vazio ou com espaço
-- pergunta de novo explicando; Esc cancela a criação → nil.
local CANCEL = "\27cancelado"
local function ask_value(var_name)
  local prompt = "Valor para '" .. var_name .. "': "
  while true do
    local ok_input, answer = pcall(vim.fn.input, { prompt = prompt, cancelreturn = CANCEL })
    if not ok_input or answer == CANCEL then
      return nil
    end
    answer = vim.trim(answer)
    if answer ~= "" and not answer:find("%s") then
      return answer
    end
    prompt = ("✗ %s · Valor para '%s' (Esc cancela): "):format(
      answer == "" and "vazio" or "sem espaços (use - ou _)",
      var_name
    )
  end
end

local function expand_asks(content)
  local cancelled = false
  local out = content:gsub("{{_ask:([^\n{}]-)_}}", function(var_name)
    if cancelled then
      return ""
    end
    if named_var_cache[var_name] == nil then
      local answer = ask_value(var_name)
      if not answer then
        cancelled = true
        return ""
      end
      named_var_cache[var_name] = answer
    end
    return named_var_cache[var_name]
  end)
  if cancelled then
    return nil
  end
  return out
end

local function expand_template_vars(content, file_name)
  local cfg = uteis.get_author_config()
  local base_name = vim.fn.fnamemodify(file_name, ":t:r")
  local camel_name = to_camel(base_name)

  -- sem autor (nem lua/uteis.lua nem git): a linha de comentário só com ele sai fora
  for key, value in pairs({ author = cfg.author or false, email = cfg.email or false }) do
    if not value then
      content = ("\n" .. content):gsub("\n[ \t]*[/#%-<!*]+[^\n]*{{_" .. key .. "_}}[^\n]*", ""):gsub("^\n", "")
    end
  end

  local vars = {
    date_ = os.date("%Y-%m-%d %H:%M:%S"),
    author_ = cfg.author or "",
    email_ = cfg.email or "",
    file_name_ = base_name,
    upper_file_ = string.upper(base_name),
    camel_file_ = camel_name,
    camel_case_file_ = camel_name,
    cursor_ = CURSOR,
  }

  -- Uma única varredura para todas as variáveis estáticas
  content = content:gsub("{{_([%w_]+_)}}", function(key)
    local value = vars[key]
    if value ~= nil then
      return value
    end
    return "{{_" .. key .. "}}"
  end)

  -- {{_variable_}} -> pergunta TODA vez
  content = content:gsub("{{_variable_}}", function()
    return vim.fn.input("Nome da variável: ", "")
  end)

  content = expand_asks(content)
  if not content then
    return nil -- Esc numa pergunta
  end

  -- {{_lua:expressão_}} com ambiente isolado
  content = content:gsub("{{_lua:(.-)_}}", function(expr)
    local fn = load("return " .. expr, "template_lua", "t", {})
    if not fn then
      return "{{_lua:" .. expr .. "_}}"
    end
    local success, result = pcall(fn)
    return success and tostring(result) or ("{{_lua:" .. expr .. "_}}")
  end)

  return content
end

local function read(path)
  local f = io.open(path, "r")
  if not f then
    return nil
  end
  local s = f:read("*a")
  f:close()
  return s
end

-- Escolhas do .tree: uma pergunta de múltipla escolha muda o que é gerado.
--   # @escolha banco "Banco de dados": postgres=PostgreSQL 18 | mysql=MySQL 8.4
--   {{_banco_}} → postgres · {{_banco_nome_}} → PostgreSQL 18
--   #@se banco=mysql,oracle   (ou banco!=mysql) ... #@fim    linhas só nesses casos
--   #@incluir servidor/_bancos/{{_banco_}}.frag servico      parte "#@parte servico" do arquivo
-- Pastas que começam com "_" guardam esses pedaços e não aparecem no seletor.
-- Esc na pergunta → nil; arquivo ou parte que não existe → nil, mensagem
local function resolve_choices(input)
  local values = {}
  for key, title, list in input:gmatch('# @escolha (%w+) "([^"\n]+)": ([^\n]+)') do
    local ids, labels = {}, {}
    for id, label in list:gmatch("([%w_-]+)=([^|]+)") do
      ids[#ids + 1] = id
      labels[id] = vim.trim(label)
    end
    local cache_key = "\1escolha:" .. key
    if named_var_cache[cache_key] == nil then
      local buttons = {}
      for n, id in ipairs(ids) do
        buttons[n] = ("&%d %s"):format(n, labels[id])
      end
      local n = vim.fn.confirm(title .. ":", table.concat(buttons, "\n"), 1)
      if not ids[n] then
        return nil
      end
      named_var_cache[cache_key] = ids[n]
    end
    values[key] = named_var_cache[cache_key]
    local id = values[key]
    input = input
      :gsub("{{_" .. key .. "_}}", function()
        return id
      end)
      :gsub("{{_" .. key .. "_nome_}}", function()
        return labels[id]
      end)
  end
  if not next(values) then
    return input
  end

  local missing
  input = input:gsub("[ \t]*#@incluir ([^%s]+) ([%w_-]+)[ \t]*\n", function(file, part)
    local text = read(M.dir .. "/" .. file)
    local found = text
      and ("\n" .. text:gsub("%s+$", "") .. "\n#@parte"):match(
        "\n#@parte " .. vim.pesc(part) .. "[ \t]*\n(.-)\n#@parte"
      )
    if not found then
      missing = missing or (file .. " (parte " .. part .. ")")
      return ""
    end
    return found .. "\n"
  end)
  if missing then
    return nil, "não achei " .. missing
  end

  -- #@se pode ficar dentro de outro: a linha entra se todos os que estão abertos valem
  local out, open, keep = {}, {}, true
  local function refresh()
    keep = not vim.tbl_contains(open, false)
  end
  for line in (input .. "\n"):gmatch("(.-)\n") do
    local key, op, list = line:match("^%s*#@se (%w+)(!?=)([%w,_-]+)%s*$")
    if key then
      open[#open + 1] = vim.tbl_contains(vim.split(list, ","), values[key]) == (op == "=")
      refresh()
    elseif line:match("^%s*#@fim%s*$") then
      open[#open] = nil
      refresh()
    elseif keep then
      out[#out + 1] = line
    end
  end
  return table.concat(out, "\n")
end

--- Remove o marcador de cursor e devolve {linha, coluna} (1-based linha, 0-based coluna)
local function take_cursor(lines)
  for i, line in ipairs(lines) do
    local s = line:find(CURSOR, 1, true)
    if s then
      lines[i] = line:sub(1, s - 1) .. line:sub(s + #CURSOR)
      return { i, s - 1 }
    end
  end
end

---------------------------------------------------------------
-- 2) Header por extensão
---------------------------------------------------------------
local header_styles = {
  c = { "// ", "" },
  cpp = { "// ", "" },
  h = { "// ", "" },
  hpp = { "// ", "" },
  java = { "// ", "" },
  js = { "// ", "" },
  ts = { "// ", "" },
  rs = { "// ", "" },
  go = { "// ", "" },
  py = { "# ", "" },
  lua = { "-- ", "" },
  sh = { "# ", "" },
  bash = { "# ", "" },
  md = { "<!-- ", " -->" },
  html = { "<!-- ", " -->" },
}

local function make_header(file_name)
  local ext = vim.fn.fnamemodify(file_name, ":e"):lower()
  local style = header_styles[ext]
  if not style then
    return "" -- json, xml, yaml, etc.: comentário quebraria o arquivo
  end
  local cfg = uteis.get_author_config()
  if not cfg.author then
    return "" -- sem nome no lua/uteis.lua nem no git: fica sem cabeçalho
  end
  local prefix, suffix = unpack(style)
  local lines = { prefix .. "Autor: " .. cfg.author .. suffix }
  if cfg.email then
    lines[#lines + 1] = prefix .. "Email: " .. cfg.email .. suffix
  end
  vim.list_extend(lines, {
    prefix .. "Data: " .. os.date("%Y-%m-%d") .. suffix,
    prefix .. "Arquivo: " .. file_name .. suffix,
    "",
    "",
  })
  return table.concat(lines, "\n")
end

--- cabeçalho + corpo; o "#!" (interpretador do script) continua na primeira linha
local function with_author(file_name, body)
  local shebang, rest = body:match("^(#![^\n]*\n)(.*)$")
  if not shebang then
    return make_header(file_name) .. body
  end
  return shebang .. make_header(file_name) .. rest
end

local function write_file(path, text)
  vim.fn.mkdir(vim.fs.dirname(path), "p")
  local out = io.open(path, "w")
  if not out then
    vim.notify("Falha ao criar: " .. path, vim.log.levels.ERROR)
    return false
  end
  out:write(text)
  out:close()
  return true
end

---------------------------------------------------------------
-- 3) Parser do manifesto (.tree)
---------------------------------------------------------------
--- @return string[]? created arquivos criados (nil em erro)
--- opts.dry: só lista os caminhos (não cria nada, não roda comandos)
--- opts.keep: caminhos que já existem e devem ficar como estão
--- opts.reuse: usa as respostas das perguntas {{_ask}} da rodada anterior
---@param opts? {dry?:boolean, keep?:table<string, boolean>, reuse?:boolean}
local function process_structure(input, base_path, opts)
  opts = opts or {}
  if not opts.reuse then
    named_var_cache = {}
  end
  local created = {}
  local with_header = not input:find("@no-header", 1, true)

  local function create_file(dir, name, raw_body)
    local path = dir .. "/" .. name
    local body = expand_template_vars(raw_body or "", name)
    if not body then
      error("cancelado", 0)
    end
    if opts.dry or (opts.keep or {})[path] then
      created[#created + 1] = opts.dry and path or nil
      return
    end
    body = body:gsub(CURSOR, "")
    if write_file(path, (with_header and with_author(name, body) or body) .. "\n") then
      created[#created + 1] = path
    end
  end

  local why
  input, why = resolve_choices(input)
  if why then
    vim.notify("Erro no template: " .. why, vim.log.levels.ERROR, { title = "Template" })
    return nil
  end
  -- {{_ask:...}} vale também em nomes de pastas/arquivos
  input = input and expand_asks(input)
  if not input then
    vim.notify("Criação cancelada", vim.log.levels.INFO, { title = "Template" })
    return nil
  end
  -- {{_senha_}}: senha aleatória forte, a MESMA no projeto inteiro (o .env da
  -- app e o do banco precisam bater); nova a cada projeto criado
  if input:find("{{_senha_}}", 1, true) then
    local senha = require("custom.base.sistema_operacional").random_hex(16)
    input = input:gsub("{{_senha_}}", senha)
  end

  -- Protege blocos <<<TAG ... TAG antes de normalizar espaços
  local content_store = {}
  local block_id = 0
  -- %f[^%w_]: a tag só fecha o bloco como palavra inteira (EOFError não fecha EOF)
  input = input:gsub("<<<([%w_]+)[ \t]*\r?\n(.-)\r?\n[ \t]*%1%f[^%w_][ \t]*", function(_, inner)
    block_id = block_id + 1
    local key = "\1C" .. block_id .. "\1"
    content_store[key] = inner
    return key
  end)

  local i = 1
  local len = #input

  local function skip_whitespace()
    local _, e = input:find("^%s+", i)
    if e then
      i = e + 1
    end
  end

  -- Aceita qualquer nome sem espaço/vírgula/parênteses/dois-pontos
  -- (ex: [id].tsx, +page.svelte, @types, .env.example)
  local function parse_name()
    skip_whitespace()
    local s, e = input:find("^[^%s,():\1]+", i)
    if not s then
      return nil
    end
    i = e + 1
    return input:sub(s, e)
  end

  local BYTE_LPAREN, BYTE_RPAREN, BYTE_COMMA = 40, 41, 44

  local function parse_until_delim()
    skip_whitespace()
    local start = i
    local depth = 0
    while i <= len do
      local b = string.byte(input, i)
      if b == BYTE_LPAREN then
        depth = depth + 1
      elseif b == BYTE_RPAREN then
        if depth == 0 then
          break
        end
        depth = depth - 1
      elseif b == BYTE_COMMA and depth == 0 then
        break
      end
      i = i + 1
    end
    return trim(input:sub(start, i - 1))
  end

  local function parse_content_ref()
    local m = input:match("^\1C%d+\1", i)
    if m then
      i = i + #m
      return content_store[m]
    end
    return nil
  end

  local function parse_node(current_path)
    skip_whitespace()
    if i > len then
      return
    end

    local sigil = input:sub(i, i)

    if sigil == "!" then
      i = i + 1
      local cmd = parse_until_delim()
      if cmd ~= "" and not opts.dry then
        uteis.run_async(cmd, current_path, cmd)
      end
      return
    end

    if sigil == "?" then
      i = i + 1
      local spec = parse_until_delim()
      if spec ~= "" and not opts.dry then
        uteis.check_dependency(spec) -- em segundo plano; avisa numa notificação
      end
      return
    end

    local name = parse_name()
    if not name then
      error("Nome esperado na posição " .. i)
    end

    skip_whitespace()

    if i <= len and input:sub(i, i) == "(" then
      i = i + 1
      local new_path = current_path .. "/" .. name
      if not opts.dry then
        vim.fn.mkdir(new_path, "p")
      end

      while true do
        skip_whitespace()
        if i > len then
          error("Parêntese de fechamento esperado")
        end
        if input:sub(i, i) == ")" then
          i = i + 1
          break
        end
        if input:sub(i, i) == "," then
          i = i + 1
          skip_whitespace()
          if i <= len and input:sub(i, i) == ")" then
            i = i + 1
            break
          end
        end
        parse_node(new_path)
      end
      return
    end

    if i <= len and input:sub(i, i) == ":" then
      i = i + 1
      skip_whitespace()
      create_file(current_path, name, parse_content_ref() or "")
      return
    end

    create_file(current_path, name, "")
  end

  -- Remove comentários de linha inteira e normaliza espaços
  input = input
    :gsub("\r\n", "\n")
    :gsub("^%s*//[^\n]*", "")
    :gsub("^%s*#[^\n]*", "")
    :gsub("^%s*%-%-[^\n]*", "")
    :gsub("\n%s*//[^\n]*", "")
    :gsub("\n%s*#[^\n]*", "")
    :gsub("\n%s*%-%-[^\n]*", "")
    :gsub("%s+", " ")
    :gsub("^%s+", "")
    :gsub("%s+$", "")
  i = 1
  len = #input

  local ok, err = pcall(function()
    while i <= len do
      skip_whitespace()
      if i > len then
        break
      end
      parse_node(base_path)
      skip_whitespace()
      if i <= len and input:sub(i, i) == "," then
        i = i + 1
      end
    end
  end)

  if not ok then
    if err == "cancelado" then
      vim.notify("Criação cancelada", vim.log.levels.INFO, { title = "Template" })
    else
      vim.notify("Erro no parsing da estrutura: " .. tostring(err), vim.log.levels.ERROR)
    end
    return nil
  end
  return created
end

M.process_structure = process_structure

---------------------------------------------------------------
-- 4) Catálogo de templates
---------------------------------------------------------------
---@class TemplateItem
---@field name string
---@field category string
---@field file string
---@field kind "file"|"tree"

--- Categorias extras que sobem no seletor para cada filetype
M.ft_categories = {
  typescriptreact = { "react", "node" },
  javascriptreact = { "react", "node" },
  typescript = { "node", "angular" },
  javascript = { "node" },
  htmlangular = { "angular" },
  css = { "html" },
  blade = { "php" },
  dockerfile = { "docker" },
  yaml = { "k8s", "docker" },
  hcl = { "terraform" },
  c = { "cpp" },
  python = { "ia", "dados", "simulacao" },
  julia = { "simulacao" },
  r = { "dados" },
  nasm = { "asm" },
}

---@return TemplateItem[]
function M.list()
  local items = {}
  for name, t in vim.fs.dir(M.dir, { depth = 4 }) do
    if t == "file" and not ("/" .. name):find("/_") then
      local category = name:match("^([^/]+)/") or "geral"
      items[#items + 1] = {
        name = name:match("[^/]+$"),
        category = category,
        file = M.dir .. "/" .. name,
        kind = name:match("%.tree$") and "tree" or "file",
      }
    end
  end
  -- categorias do filetype atual primeiro
  local ft = vim.bo.filetype
  local first = { [ft] = true }
  for _, cat in ipairs(M.ft_categories[ft] or {}) do
    first[cat] = true
  end
  table.sort(items, function(a, b)
    local ra, rb = first[a.category] and 0 or 1, first[b.category] and 0 or 1
    if ra ~= rb then
      return ra < rb
    end
    return a.category .. a.name < b.category .. b.name
  end)
  return items
end

local function buffer_is_blank(buf)
  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  return #lines <= 1 and (lines[1] or "") == ""
end

--- Seletor de templates com preview
---@param filter? fun(item: TemplateItem): boolean
---@param on_choice fun(item: TemplateItem)
function M.pick(filter, on_choice)
  local items = {}
  for _, it in ipairs(M.list()) do
    if not filter or filter(it) then
      items[#items + 1] = {
        text = it.category .. "/" .. it.name,
        file = it.file,
        template = it,
      }
    end
  end
  if #items == 0 then
    vim.notify("Nenhum template em " .. M.dir, vim.log.levels.WARN)
    return
  end
  Snacks.picker.pick({
    title = "Templates",
    items = items,
    format = function(item)
      local t = item.template
      return {
        { t.kind == "tree" and "󰙅 " or "󰈔 ", t.kind == "tree" and "Directory" or "Special" },
        { t.category .. "/", "Comment" },
        { t.name },
      }
    end,
    preview = "file",
    confirm = function(picker, item)
      picker:close()
      if item then
        vim.schedule(function()
          on_choice(item.template)
        end)
      end
    end,
  })
end

---------------------------------------------------------------
-- 5) Aplicar / criar
---------------------------------------------------------------
local function set_buffer(buf, text)
  local lines = vim.split(text, "\n")
  local cursor = take_cursor(lines)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  if cursor and vim.api.nvim_get_current_buf() == buf then
    pcall(vim.api.nvim_win_set_cursor, 0, cursor)
  end
end

--- Aplica template de arquivo no buffer atual
function M.apply_to_buffer(item, buf)
  buf = buf or vim.api.nvim_get_current_buf()
  local name = vim.api.nvim_buf_get_name(buf)
  local content = read(item.file) or ""
  named_var_cache = {}
  local text = expand_template_vars(content, name ~= "" and name or item.name)
  if not text then
    return vim.notify("Template cancelado", vim.log.levels.INFO)
  end
  set_buffer(buf, text)
  vim.notify("Template '" .. item.name .. "' aplicado", vim.log.levels.INFO)
end

--- Cria um arquivo novo a partir do template (sem precisar de arquivo base)
local function create_from_file_template(item)
  local base = vim.fn.getcwd()
  Snacks.input({ prompt = "Criar arquivo", default = base .. "/" .. item.name, completion = "file" }, function(path)
    if not path or path == "" then
      return
    end
    path = vim.fs.normalize(vim.fn.fnamemodify(path, ":p"))
    if vim.uv.fs_stat(path) then
      local choice = vim.fn.confirm("'" .. path .. "' já existe. Sobrescrever?", "&Sim\n&Não", 2)
      if choice ~= 1 then
        return
      end
    end
    named_var_cache = {}
    local text = expand_template_vars(read(item.file) or "", path)
    if not text then
      return vim.notify("Template cancelado", vim.log.levels.INFO)
    end
    local lines = vim.split(text, "\n")
    local cursor = take_cursor(lines)
    if write_file(path, table.concat(lines, "\n")) then
      vim.cmd.edit(vim.fn.fnameescape(path))
      if cursor then
        pcall(vim.api.nvim_win_set_cursor, 0, cursor)
      end
    end
  end)
end

--- Cria estrutura (.tree) numa pasta escolhida
local function create_from_tree(item)
  local base = vim.fn.getcwd()
  Snacks.input({ prompt = "Criar estrutura em", default = base, completion = "dir" }, function(dir)
    if not dir or dir == "" then
      return
    end
    dir = vim.fs.normalize(vim.fn.fnamemodify(dir, ":p")):gsub("/$", "")
    named_var_cache = {}
    M.create_tree(read(item.file) or "", dir, function(created)
      vim.notify(
        ("%d arquivo(s) criado(s) em %s"):format(#created, vim.fn.fnamemodify(dir, ":~")),
        vim.log.levels.INFO,
        { title = "Template" }
      )
      if created[1] then
        vim.cmd.edit(vim.fn.fnameescape(created[1]))
      end
    end)
  end)
end

--- Cria a estrutura em `dir`. Se algum arquivo já existe (ex: projeto com o
--- mesmo nome), pergunta: manter os existentes, sobrescrever ou cancelar.
--- As perguntas {{_ask}} são feitas uma vez só. → cb(criados)
function M.create_tree(text, dir, cb)
  local planned = process_structure(text, dir, { dry = true })
  if not planned then
    return
  end
  local existing = vim.tbl_filter(function(p)
    return vim.uv.fs_stat(p) ~= nil
  end, planned)
  local function go(keep)
    vim.fn.mkdir(dir, "p")
    local created = process_structure(text, dir, { keep = keep, reuse = true })
    if created then
      if keep and next(keep) then
        vim.notify(
          ("%d arquivo(s) que já existiam foram mantidos"):format(vim.tbl_count(keep)),
          vim.log.levels.INFO,
          { title = "Template" }
        )
      end
      cb(created)
    end
  end
  if #existing == 0 then
    return go(nil)
  end
  local shown = vim.tbl_map(function(p)
    return vim.fn.fnamemodify(p, ":~:.")
  end, vim.list_slice(existing, 1, 3))
  vim.ui.select({
    "Manter os que já existem (criar só os que faltam)",
    ("Sobrescrever %d arquivo(s)"):format(#existing),
    "Cancelar",
  }, {
    prompt = ("%d arquivo(s) já existem: %s%s"):format(
      #existing,
      table.concat(shown, ", "),
      #existing > 3 and ", …" or ""
    ),
  }, function(choice, idx)
    if idx == 1 then
      local keep = {}
      for _, p in ipairs(existing) do
        keep[p] = true
      end
      go(keep)
    elseif idx == 2 then
      go(nil)
    end
  end)
end

--- Ponto de entrada principal (:Template / <leader>Tn)
function M.new()
  local buf = vim.api.nvim_get_current_buf()
  local name = vim.api.nvim_buf_get_name(buf)
  local fresh = name ~= "" and vim.bo[buf].buftype == "" and buffer_is_blank(buf)
  M.pick(nil, function(item)
    if item.kind == "tree" then
      create_from_tree(item)
    elseif fresh then
      M.apply_to_buffer(item, buf) -- arquivo novo e vazio: aplica direto nele
    else
      create_from_file_template(item)
    end
  end)
end

--- :TemplateApply / <leader>Ta. O modelo toma o lugar do texto inteiro: se já há
--- alguma coisa escrita, pergunta antes
function M.apply()
  require("custom.codigo.executar_projeto").focus_code()
  local buf = vim.api.nvim_get_current_buf()
  M.pick(function(it)
    return it.kind == "file"
  end, function(item)
    if not vim.api.nvim_buf_is_valid(buf) then
      return
    elseif buffer_is_blank(buf) then
      return M.apply_to_buffer(item, buf)
    end
    local name = vim.fs.basename(vim.api.nvim_buf_get_name(buf))
    require("custom.base.avisos_e_perguntas").ask_yes(
      ("O modelo “%s” troca TODO o texto de %s (%d linhas). Continuar?"):format(
        item.name,
        name ~= "" and name or "este buffer",
        vim.api.nvim_buf_line_count(buf)
      ),
      function()
        M.apply_to_buffer(item, buf)
      end,
      true
    )
  end)
end

---------------------------------------------------------------
-- 6) Exportar pastas/arquivos -> manifesto (.tree)
---------------------------------------------------------------
local IGNORE = {
  [".git"] = true,
  node_modules = true,
  build = true,
  dist = true,
  target = true,
  out = true,
  [".cache"] = true,
  vendor = true,
  [".idea"] = true,
  [".vscode"] = true,
  [".gradle"] = true,
  __pycache__ = true,
  [".next"] = true,
  [".angular"] = true,
  [".svelte-kit"] = true,
  [".venv"] = true,
  venv = true,
  [".terraform"] = true,
}

--- arquivo que costuma guardar senha ou chave: nunca vai para um modelo.
--- Os de exemplo (.env.example, .env.sample…) vão: os modelos usam.
local function is_secret(name)
  name = name:lower()
  if name:match("%.example$") or name:match("%.sample$") or name:match("%.template$") or name:match("%.pub$") then
    return false
  end
  return name:match("^%.env") ~= nil
    or name:match("%.env$") ~= nil
    or name:match("^id_[%w]+$") ~= nil
    or vim.tbl_contains({ "pem", "key", "p12", "pfx", "jks", "keystore", "ppk" }, name:match("%.(%w+)$"))
    or vim.tbl_contains({ ".netrc", ".pgpass", ".npmrc", ".pypirc", "credentials.json" }, name)
end
local MAX_SIZE = 512 * 1024

local function heredoc_tag(content)
  local tag, n = "EOF", 1
  local function clashes(t)
    for line in (content .. "\n"):gmatch("(.-)\n") do
      if line:match("^[ \t]*" .. t .. "%f[^%w_]") then
        return true
      end
    end
  end
  while clashes(tag) do
    n = n + 1
    tag = "EOF_" .. n
  end
  return tag
end

--- Serializa um caminho (arquivo ou pasta) no formato do manifesto
---@param path string
---@param indent string
---@param out string[]
---@param skipped string[]
local function serialize(path, indent, out, skipped)
  local name = vim.fn.fnamemodify(path, ":t")
  if name:find("[%s,():]") then
    skipped[#skipped + 1] = path .. " (nome com espaço/vírgula/parênteses)"
    return
  end
  local stat = vim.uv.fs_stat(path)
  if not stat then
    return
  end
  if stat.type == "directory" then
    local children = {}
    for child, t in vim.fs.dir(path) do
      if not IGNORE[child] then
        children[#children + 1] = { name = child, dir = t == "directory" }
      end
    end
    table.sort(children, function(a, b)
      if a.dir ~= b.dir then
        return a.dir
      end
      return a.name < b.name
    end)
    out[#out + 1] = indent .. name .. "("
    for _, c in ipairs(children) do
      serialize(path .. "/" .. c.name, indent .. "  ", out, skipped)
    end
    out[#out + 1] = indent .. "),"
    return
  end
  if is_secret(name) then
    skipped[#skipped + 1] = path .. " (pode ter senha ou chave)"
    return
  end
  if stat.size > MAX_SIZE then
    skipped[#skipped + 1] = path .. " (maior que 512KB)"
    return
  end
  local content = read(path) or ""
  if content:find("\0", 1, true) then
    skipped[#skipped + 1] = path .. " (binário)"
    return
  end
  content = content:gsub("\n$", "") -- create_file acrescenta a quebra final
  if content == "" then
    out[#out + 1] = indent .. name .. ","
    return
  end
  local tag = heredoc_tag(content)
  out[#out + 1] = indent .. name .. ": <<<" .. tag
  out[#out + 1] = content
  out[#out + 1] = tag .. ","
end

--- Gera o texto do manifesto para uma lista de caminhos
---@param paths string[]
---@return string text, string[] skipped
function M.to_manifest(paths)
  local out = {
    "# Gerado por :TemplateExport em " .. os.date("%Y-%m-%d %H:%M"),
    "# @no-header",
    "",
  }
  local skipped = {}
  for _, p in ipairs(paths) do
    serialize(vim.fs.normalize(p):gsub("/$", ""), "", out, skipped)
  end
  return table.concat(out, "\n") .. "\n", skipped
end

--- Salva o manifesto: no buffer atual (se vazio) ou em templates/<categoria>/<nome>.tree
function M.save_manifest(paths)
  if #paths == 0 then
    return
  end
  local text, skipped = M.to_manifest(paths)
  if #skipped > 0 then
    vim.notify("Ignorados:\n" .. table.concat(skipped, "\n"), vim.log.levels.WARN, { title = "Exportar template" })
  end

  local buf = vim.api.nvim_get_current_buf()
  if vim.bo[buf].buftype == "" and vim.bo[buf].modifiable and buffer_is_blank(buf) then
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, vim.split(text, "\n"))
    vim.notify("Manifesto escrito no buffer atual", vim.log.levels.INFO, { title = "Exportar template" })
    return
  end

  local default_name = vim.fn.fnamemodify(paths[1], ":t:r")
  Snacks.input({ prompt = "Categoria (pasta em templates/)", default = "projects" }, function(category)
    if not category or category == "" then
      return
    end
    Snacks.input({ prompt = "Nome do template", default = default_name }, function(name)
      if not name or name == "" then
        return
      end
      local dest = ("%s/%s/%s.tree"):format(M.dir, category, name:gsub("%.tree$", ""))
      if
        vim.uv.fs_stat(dest) and vim.fn.confirm("'" .. dest .. "' já existe. Sobrescrever?", "&Sim\n&Não", 2) ~= 1
      then
        return
      end
      if write_file(dest, text) then
        vim.cmd.edit(vim.fn.fnameescape(dest))
        vim.notify(
          "Template salvo: " .. vim.fn.fnamemodify(dest, ":~"),
          vim.log.levels.INFO,
          { title = "Exportar template" }
        )
      end
    end)
  end)
end

--- :TemplateExport — seletor de pastas e arquivos (Tab marca vários)
function M.export(root)
  root = root or vim.fn.getcwd()
  local items = {}
  for name, t in
    vim.fs.dir(root, {
      depth = 8,
      skip = function(dir)
        return not IGNORE[vim.fn.fnamemodify(dir, ":t")]
      end,
    })
  do
    local base = vim.fn.fnamemodify(name, ":t")
    if not IGNORE[base] then
      items[#items + 1] =
        { text = name .. (t == "directory" and "/" or ""), file = root .. "/" .. name, dir = t == "directory" }
    end
  end
  table.sort(items, function(a, b)
    return a.text < b.text
  end)
  Snacks.picker.pick({
    title = "Exportar para template (Tab = marcar vários)",
    items = items,
    format = function(item)
      return { { item.dir and "󰉋 " or "󰈔 ", item.dir and "Directory" or "Special" }, { item.text } }
    end,
    preview = "file",
    confirm = function(picker)
      local paths = vim.tbl_map(function(it)
        return it.file
      end, picker:selected({ fallback = true }))
      picker:close()
      vim.schedule(function()
        M.save_manifest(paths)
      end)
    end,
  })
end

return M
