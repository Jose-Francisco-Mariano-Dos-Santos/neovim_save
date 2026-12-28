------------------------------------------------------------------
-- C++: gerar a implementação de uma função declarada no header.
--
-- Com o cursor numa declaração (ex: dentro da classe, no .hpp):
--     int soma(int a, int b = 0) const override;
-- <leader>ci cria no .cpp correspondente (achado pelo clangd, ou
-- <nome>.cpp ao lado do header, criado com o #include se não existir):
--     int Classe::soma(int a, int b) const {
--     }
-- Tira virtual/static/explicit/friend/override/valores padrão e qualifica com
-- namespace::Classe:: (também os tipos de dentro da classe: Item* → Conta::Item*).
-- Se o .cpp já abre o mesmo `namespace x { }`, escreve lá dentro, sem repetir o
-- namespace. Se a definição já existe, só pula até ela.
--
-- M.declaration(buf) lê a declaração sob o cursor; M.signature(info, dentro)
-- monta o texto; M.scan(texto, linguagem) lista o que o .cpp já define.
------------------------------------------------------------------
local M = {}
local api = vim.api

local header_ext = { h = true, hh = true, hpp = true, hxx = true, ["h++"] = true }
local source_ext = { "cpp", "cc", "cxx", "c" }

--- texto do nó (src = o arquivo inteiro, linhas separadas por "\n")
local function text(node, src)
  local _, _, from = node:start()
  local _, _, to = node:end_()
  return src:sub(from + 1, to)
end

--- texto entre dois bytes, numa linha só
local function between(src, from, to)
  return vim.trim((src:sub(from + 1, to):gsub("%s+", " ")))
end

local function first_byte(node)
  return (select(3, node:start()))
end

local function last_byte(node)
  return (select(3, node:end_()))
end

--- A função dentro de um declarador, por mais embrulhada que esteja: `*f()`, `&f()`,
--- `(*f(int))(double)` (devolve ponteiro para função), `operator bool()`.
--- `int (*cb)(double)` é uma variável: devolve nil.
---@return TSNode? fd nó que tem os parâmetros, TSNode? name onde começa o nome
local function find_function(d)
  if not d then
    return nil
  end
  local t = d:type()
  if t == "operator_cast" then
    local fd = d:field("declarator")[1]
    while fd and fd:type() ~= "abstract_function_declarator" do
      fd = fd:field("declarator")[1]
    end
    return fd, d
  elseif t == "qualified_identifier" then -- no .cpp: Conta::operator bool()
    local fd = find_function(d:field("name")[1])
    return fd, fd and d
  elseif t == "function_declarator" then
    local name = d:field("declarator")[1]
    if name and name:type() ~= "parenthesized_declarator" then
      return d, name
    end
    return find_function(name)
  end
  local nxt = d:field("declarator")[1]
  if not nxt then -- reference_declarator e parenthesized_declarator não usam o campo
    for child in d:iter_children() do
      if child:named() and child:type():find("declarator$") then
        nxt = child
        break
      end
    end
  end
  return find_function(nxt)
end

--- parâmetros sem os valores padrão
local function params_of(plist, src)
  local params = {}
  for child in plist:iter_children() do
    if child:type() == "..." then
      params[#params + 1] = "..."
    elseif child:named() and child:type() ~= "comment" then
      local default = child:field("default_value")[1]
      local to = default and first_byte(default) or last_byte(child)
      local p = between(src, first_byte(child), to)
      params[#params + 1] = default and (p:gsub("%s*=$", "")) or p
    end
  end
  return params
end

--- const, noexcept, &, -> retorno... (sem override/final). `quals`: só o que diferencia
--- sobrecargas (f() const não é f())
---@return string suffix, string quals
local function suffix_of(fd, plist, src)
  local all, quals = {}, {}
  for child in fd:iter_children() do
    if child:named() and first_byte(child) >= last_byte(plist) and child:type() ~= "virtual_specifier" then
      all[#all + 1] = between(src, first_byte(child), last_byte(child))
      if child:type() == "type_qualifier" or child:type() == "ref_qualifier" then
        quals[#quals + 1] = all[#all]
      end
    end
  end
  return table.concat(all, " "), table.concat(quals, " ")
end

local type_nodes = { class_specifier = true, struct_specifier = true, union_specifier = true, enum_specifier = true }

--- Nomes de tipos declarados direto num corpo de classe/namespace (sem entrar em outras classes)
local function types_in(body, src, out)
  out = out or {}
  for node in body:iter_children() do
    local t = node:type()
    if type_nodes[t] or t == "alias_declaration" then
      local name = node:field("name")[1]
      if name and name:type() == "type_identifier" then
        out[text(name, src)] = true
      end
    elseif t == "type_definition" then
      for _, d in ipairs(node:field("declarator")) do
        if d:type() == "type_identifier" then
          out[text(d, src)] = true
        end
      end
    elseif t == "field_declaration" or t == "declaration" then
      -- `struct Item { ... };` declara o tipo; `struct stat s;` só usa um que já existe
      local typ = node:field("type")[1]
      local name = typ and type_nodes[typ:type()] and typ:field("name")[1]
      if name and name:type() == "type_identifier" and (typ:field("body")[1] or not node:field("declarator")[1]) then
        out[text(name, src)] = true
      end
    elseif
      t == "template_declaration"
      or t == "linkage_specification"
      or t == "declaration_list"
      or t:find("^preproc_")
    then
      types_in(node, src, out)
    end
  end
  return out
end

---@class CppDecl
---@field levels {name:string, class:boolean, types:table<string,boolean>}[] de fora para dentro
---@field ns string namespace completo ("" = nenhum)
---@field friend boolean função livre declarada dentro da classe
---@field ret string
---@field prefix string entre o tipo e o nome: "*", "&", "(*"
---@field name string
---@field params string[]
---@field suffix string
---@field quals string
---@field after string o que fecha um retorno embrulhado: ")(double)"

--- Lê a declaração sob o cursor
---@return CppDecl? info, string? err
function M.declaration(buf)
  buf = buf or 0
  local parser = vim.treesitter.get_parser(buf, nil, { error = false })
  if not parser then
    return nil, "Falta o tree-sitter de C/C++ (:TSInstall cpp)"
  end
  parser:parse()
  local src = table.concat(api.nvim_buf_get_lines(buf, 0, -1, false), "\n")
  local node = vim.treesitter.get_node({ bufnr = buf })
  while node and node:type() ~= "field_declaration" and node:type() ~= "declaration" do
    local t = node:type()
    if t == "friend_declaration" then -- cursor na palavra "friend"
      for child in node:iter_children() do
        if child:type() == "declaration" or child:type() == "function_definition" then
          node = child
        end
      end
      if node:type() == "declaration" then
        break
      end
    end
    if node:type() == "function_definition" then
      return nil, "Esta função já tem corpo"
    elseif t == "template_declaration" then
      return nil, "Templates devem ser definidos no próprio header"
    end
    node = node:parent()
  end
  if not node then
    return nil, "Coloque o cursor numa declaração de função"
  end
  local top = node:field("declarator")[1]
  local fd, name = find_function(top)
  if not (fd and name) then
    return nil, "Isto não é uma declaração de função"
  end
  -- só o que vem depois da função: `int x = default_valor` num parâmetro não conta
  local tail = src:sub(last_byte(fd) + 1, last_byte(node))
  if tail:match("=%s*0%s*;?%s*$") or tail:match("=%s*default%s*;?%s*$") or tail:match("=%s*delete%f[^%w_]") then
    return nil, "Função pura/default/delete não tem implementação"
  end

  -- onde ela está: namespace::Classe (de fora para dentro)
  local levels, ns, friend = {}, {}, false
  local parent = node:parent()
  while parent do
    local t = parent:type()
    if t == "template_declaration" then
      return nil, "Templates devem ser definidos no próprio header"
    elseif t == "friend_declaration" then
      friend = true
    elseif type_nodes[t] or t == "namespace_definition" then
      local n, body = parent:field("name")[1], parent:field("body")[1]
      if n then
        local level = { name = text(n, src), class = type_nodes[t] == true, types = body and types_in(body, src) or {} }
        table.insert(levels, 1, level)
        if not level.class then
          table.insert(ns, 1, level.name)
        end
      end
    end
    parent = parent:parent()
  end

  -- tipo de retorno (sem especificadores que só valem na declaração)
  local ret = between(src, first_byte(node), first_byte(top))
  for _, kw in ipairs({ "virtual", "static", "explicit", "friend", "inline" }) do
    ret = ret:gsub("%f[%w_]" .. kw .. "%f[^%w_]", "")
  end
  ret = vim.trim((ret:gsub("%[%[.-%]%]", ""):gsub("%s+", " ")))

  local plist = fd:field("parameters")[1]
  local suffix, quals = suffix_of(fd, plist, src)
  return {
    levels = levels,
    ns = table.concat(ns, "::"),
    friend = friend,
    ret = ret,
    prefix = between(src, first_byte(top), first_byte(name)),
    name = between(src, first_byte(name), first_byte(plist)),
    params = params_of(plist, src),
    suffix = suffix,
    quals = quals,
    after = between(src, last_byte(fd), math.max(last_byte(fd), last_byte(top))),
  }
end

--- nome completo: banco::Conta::soma (uma friend é do namespace, não da classe)
function M.full_name(info)
  local out = {}
  for _, l in ipairs(info.levels) do
    if not (l.class and info.friend) then
      out[#out + 1] = l.name
    end
  end
  out[#out + 1] = info.name
  return table.concat(out, "::")
end

--- A assinatura da definição. `inside` = vai ser escrita dentro de `namespace x { }`
---@param info CppDecl
---@param inside? boolean
function M.signature(info, inside)
  --- Item → banco::Conta::Item: antes do nome da função, os tipos da classe ainda não valem
  local function qualify(s)
    return (
      s:gsub("()([%a_][%w_]*)", function(pos, id)
        if s:sub(pos - 1, pos - 1) == ":" then
          return nil
        end
        for i = #info.levels, 1, -1 do
          if info.levels[i].types[id] then
            local path = {}
            for k = 1, i do
              if info.levels[k].class or not inside then
                path[#path + 1] = info.levels[k].name
              end
            end
            path[#path + 1] = id
            return table.concat(path, "::")
          end
        end
      end)
    )
  end
  local params, suffix = table.concat(info.params, ", "), info.suffix
  if info.friend then -- fora da classe, nem nos parâmetros os tipos dela valem
    params, suffix = qualify(params), qualify(suffix)
  end
  local name = M.full_name(info)
  if inside and info.ns ~= "" then
    name = name:sub(#info.ns + 3)
  end
  return (info.ret ~= "" and qualify(info.ret) .. " " or "")
    .. ("%s%s(%s)"):format(info.prefix, name, params)
    .. (suffix ~= "" and " " .. suffix or "")
    .. info.after
end

--- Tipos dos parâmetros, sem nomes/espaços: {"int a", "const T& b = x"} → "int,constT&"
--- (compara declaração e definição mesmo com nomes diferentes)
function M.param_shape(params)
  local out = {}
  for _, p in ipairs(params) do
    p = vim.trim(p:gsub("=.*$", ""):gsub("%[.-%]%s*$", ""))
    -- tira o nome do parâmetro (último identificador), se houver tipo antes dele
    local typ = p:match("^(.-[%*&>%s])[%a_][%w_]*$")
    if typ and vim.trim(typ) ~= "" and not vim.trim(typ):match("^const$") then
      p = typ
    end
    out[#out + 1] = (p:gsub("%s+", ""))
  end
  return table.concat(out, ",")
end

--- O que um arquivo já define: funções (com o namespace em volta), blocos de namespace
--- e os `using namespace`. Linhas 0-based.
---@return {defs:{name:string, shape:string, row:integer, ns:string}[], namespaces:{name:string, first:integer, last:integer}[], using:string[]}
function M.scan(src, lang)
  local out = { defs = {}, namespaces = {}, using = {} }
  local function walk(node, ns)
    for child in node:iter_children() do
      local t = child:type()
      if t == "namespace_definition" then
        local name, body = child:field("name")[1], child:field("body")[1]
        local full = name and (ns ~= "" and ns .. "::" or "") .. text(name, src) or ns
        if name and body then
          out.namespaces[#out.namespaces + 1] = { name = full, first = (body:start()), last = (body:end_()) }
        end
        if body then
          walk(body, full)
        end
      elseif t == "function_definition" then
        local fd, name = find_function(child:field("declarator")[1])
        if fd and name then
          local plist = fd:field("parameters")[1]
          local _, quals = suffix_of(fd, plist, src)
          out.defs[#out.defs + 1] = {
            name = (ns ~= "" and ns .. "::" or "") .. between(src, first_byte(name), first_byte(plist)):gsub("^::", ""),
            shape = M.param_shape(params_of(plist, src)) .. " " .. quals,
            row = (child:start()),
            ns = ns,
          }
        end
      elseif t == "using_declaration" then
        out.using[#out.using + 1] = text(child, src):match("^using%s+namespace%s+([%w_:]+)")
      elseif t == "declaration_list" or t == "linkage_specification" or t:find("^preproc_") then
        walk(child, ns)
      end
    end
  end
  walk(vim.treesitter.get_string_parser(src, lang):parse()[1]:root(), "")
  return out
end

--- A definição de `info` que já existe no arquivo lido por M.scan (mesmo nome E mesmos
--- parâmetros: com sobrecarga, soma(int) não é soma(double) e f() const não é f())
function M.find_definition(info, scan)
  local function squeeze(s)
    return (s:gsub("%s+", ""))
  end
  --- banco::Conta::Item e Item são o mesmo tipo, escrito de fora ou de dentro da classe
  local function relative(shape)
    for _, l in ipairs(info.levels) do
      shape = shape:gsub("%f[%w_]" .. vim.pesc(l.name) .. "::", "")
    end
    return shape
  end
  local want = squeeze(M.full_name(info))
  local shape = relative(M.param_shape(info.params) .. " " .. info.quals)
  for _, d in ipairs(scan.defs) do
    if relative(d.shape) == shape then
      local name = squeeze(d.name)
      local same = name == want
      for _, u in ipairs(scan.using) do -- using namespace banco; void Conta::soma(...)
        same = same or u .. "::" .. name == want
      end
      if same then
        return d
      end
    end
  end
end

--- Onde escrever e o que escrever: `at` = linha (0-based) antes da qual entra
---@return integer at, string[] lines, integer body qual das linhas é o corpo (1-based)
function M.plan(info, scan, lines)
  local block
  for _, n in ipairs(scan.namespaces) do
    if info.ns ~= "" and n.name == info.ns and n.last > n.first then
      block = n
    end
  end
  local new, body = {}, 0
  local function add(sig, indent)
    vim.list_extend(new, { indent .. sig .. " {", indent .. "    ", indent .. "}" })
    body = #new - 1
  end
  if block then
    local indent = ""
    for _, d in ipairs(scan.defs) do
      if d.ns == info.ns then
        indent = lines[d.row + 1]:match("^%s*")
      end
    end
    -- depois da última linha com algo: `}` do namespace costuma vir logo após uma linha vazia
    local at = block.last
    while at - 1 > block.first and not lines[at]:find("%S") do
      at = at - 1
    end
    if at - 1 > block.first then
      new[1] = ""
    end
    add(M.signature(info, true), indent)
    return at, new, body
  end
  if #lines > 0 and lines[#lines] ~= "" then
    new[1] = ""
  end
  if info.friend and info.ns ~= "" then
    -- só declarada como friend: `banco::f` fora do namespace não compila
    new[#new + 1] = "namespace " .. info.ns .. " {"
    add(M.signature(info, true), "")
    new[#new + 1] = "}"
  else
    add(M.signature(info), "")
  end
  return #lines, new, body
end

--- Arquivo fonte do header atual: clangd (switchSourceHeader) ou <nome>.cpp ao lado
local function source_for(buf, header)
  local client = vim.lsp.get_clients({ bufnr = buf, name = "clangd" })[1]
  if client then
    local res =
      client:request_sync("textDocument/switchSourceHeader", vim.lsp.util.make_text_document_params(buf), 1000, buf)
    if res and res.result then
      return vim.uri_to_fname(res.result)
    end
  end
  local base = vim.fn.fnamemodify(header, ":r")
  for _, ext in ipairs(source_ext) do
    if vim.uv.fs_stat(base .. "." .. ext) then
      return base .. "." .. ext
    end
  end
  -- include/foo.hpp -> src/foo.cpp
  local src = header:gsub("/include/", "/src/"):gsub("%.[^.]+$", ".cpp")
  if src ~= header and vim.uv.fs_stat(vim.fs.dirname(src)) then
    return src, true
  end
  return base .. ".cpp", true
end

function M.implement()
  local buf = api.nvim_get_current_buf()
  local file = api.nvim_buf_get_name(buf)
  if not header_ext[vim.fn.fnamemodify(file, ":e")] then
    vim.notify("Use num header (.h/.hpp) com o cursor na declaração", vim.log.levels.WARN, { title = "C++" })
    return
  end
  local info, err = M.declaration(buf)
  if not info then
    vim.notify(err or "?", vim.log.levels.WARN, { title = "C++" })
    return
  end
  local lang = vim.treesitter.get_parser(buf):lang()

  local src, is_new = source_for(buf, file)
  vim.cmd("silent! write")
  vim.cmd.edit(vim.fn.fnameescape(src))
  local sbuf = api.nvim_get_current_buf()

  if is_new and api.nvim_buf_line_count(sbuf) == 1 and api.nvim_buf_get_lines(sbuf, 0, 1, false)[1] == "" then
    local rel = vim.fs.relpath(vim.fs.dirname(src), file) or vim.fn.fnamemodify(file, ":t")
    api.nvim_buf_set_lines(sbuf, 0, -1, false, { ('#include "%s"'):format(rel) })
  end

  local lines = api.nvim_buf_get_lines(sbuf, 0, -1, false)
  local scan = M.scan(table.concat(lines, "\n"), lang)
  local found = M.find_definition(info, scan)
  if found then
    api.nvim_win_set_cursor(0, { found.row + 1, 0 })
    vim.notify("A implementação já existe", vim.log.levels.INFO, { title = "C++" })
    return
  end

  local at, new, body = M.plan(info, scan, lines)
  api.nvim_buf_set_lines(sbuf, at, at, false, new)
  api.nvim_win_set_cursor(0, { at + body, #new[body] })
  vim.cmd("startinsert!")
end

return M
