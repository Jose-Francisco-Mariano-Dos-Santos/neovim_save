------------------------------------------------------------------
-- C++: gerar a implementação de uma função declarada no header.
--
-- Com o cursor numa declaração (ex: dentro da classe, no .hpp):
--     int soma(int a, int b = 0) const override;
-- <leader>ci cria no .cpp correspondente (achado pelo clangd, ou
-- <nome>.cpp ao lado do header, criado com o #include se não existir):
--     int Classe::soma(int a, int b) const {
--     }
-- Tira virtual/static/explicit/override/valores padrão e qualifica
-- com namespace::Classe::. Se a definição já existe, só pula até ela.
------------------------------------------------------------------
local M = {}
local api = vim.api

local header_ext = { h = true, hh = true, hpp = true, hxx = true, ["h++"] = true }
local source_ext = { "cpp", "cc", "cxx", "c" }

local function text(node, buf)
  return vim.treesitter.get_node_text(node, buf)
end

--- texto entre o início de `a` e o início de `b`
local function text_between(buf, a, b)
  local sr, sc = a:start()
  local er, ec = b:start()
  return table.concat(api.nvim_buf_get_text(buf, sr, sc, er, ec, {}), " ")
end

local function find_function_declarator(decl)
  local d = decl:field("declarator")[1]
  while d and d:type() ~= "function_declarator" do
    local nxt = d:field("declarator")[1]
    if not nxt then -- reference_declarator não usa o campo "declarator"
      for child in d:iter_children() do
        if child:named() and child:type():find("declarator") then
          nxt = child
          break
        end
      end
    end
    d = nxt
  end
  return d
end

--- Monta a assinatura da definição a partir da declaração sob o cursor
---@return string? signature, string? err, string? qualified, string[]? params
function M.definition_signature(buf)
  buf = buf or 0
  local node = vim.treesitter.get_node({ bufnr = buf })
  while node and not vim.tbl_contains({ "field_declaration", "declaration" }, node:type()) do
    if node:type() == "function_definition" then
      return nil, "Esta função já tem corpo"
    elseif node:type() == "template_declaration" then
      return nil, "Templates devem ser definidos no próprio header"
    end
    node = node:parent()
  end
  if not node then
    return nil, "Coloque o cursor numa declaração de função"
  end
  local fd = find_function_declarator(node)
  if not fd then
    return nil, "Isto não é uma declaração de função"
  end
  local decl_text = text(node, buf)
  if decl_text:match("=%s*0%s*;?%s*$") or decl_text:match("=%s*default") or decl_text:match("=%s*delete") then
    return nil, "Função pura/default/delete não tem implementação"
  end

  -- qualificação: namespace::Classe:: (de fora para dentro) e templates
  local quals, parent = {}, node:parent()
  while parent do
    local t = parent:type()
    if t == "template_declaration" then
      return nil, "Templates devem ser definidos no próprio header"
    elseif t == "class_specifier" or t == "struct_specifier" or t == "namespace_definition" then
      local name = parent:field("name")[1]
      if name then
        table.insert(quals, 1, text(name, buf) .. "::")
      end
    end
    parent = parent:parent()
  end

  -- tipo de retorno (sem especificadores que só valem na declaração)
  local top = node:field("declarator")[1]
  local ret = text_between(buf, node, top)
  for _, kw in ipairs({ "virtual", "static", "explicit", "friend", "inline" }) do
    ret = ret:gsub("%f[%w_]" .. kw .. "%f[^%w_]", "")
  end
  ret = vim.trim(ret:gsub("%[%[.-%]%]", ""):gsub("%s+", " "))
  -- tipos da própria classe/namespace no retorno: Conta* -> banco::Conta*
  for i = #quals, 1, -1 do
    local name = quals[i]:sub(1, -3)
    local full = table.concat(quals, "", 1, i):sub(1, -3)
    ret = ret:gsub("()%f[%w_]" .. vim.pesc(name) .. "%f[^%w_]", function(pos)
      if ret:sub(pos - 1, pos - 1) ~= ":" then
        return full
      end
    end)
  end

  -- * ou & entre o tipo e o nome (ex: "Foo& operator=(...)")
  local prefix = vim.trim(text_between(buf, top, fd))

  -- parâmetros sem valores padrão
  local params = {}
  local plist = fd:field("parameters")[1]
  for child in plist:iter_children() do
    if child:named() and child:type() ~= "comment" then
      local default = child:field("default_value")[1]
      local p = default and text_between(buf, child, default):gsub("%s*=%s*$", "") or text(child, buf)
      params[#params + 1] = vim.trim(p:gsub("%s+", " "))
    end
  end

  -- const, noexcept, &, -> retorno... (sem override/final)
  local suffix = {}
  local after_params = false
  for child in fd:iter_children() do
    if after_params and child:named() and child:type() ~= "virtual_specifier" then
      suffix[#suffix + 1] = text(child, buf)
    end
    if child:id() == plist:id() then
      after_params = true
    end
  end

  local name = text(fd:field("declarator")[1], buf)
  local sig = ("%s%s%s(%s)"):format(prefix, table.concat(quals), name, table.concat(params, ", "))
  if #suffix > 0 then
    sig = sig .. " " .. table.concat(suffix, " ")
  end
  return vim.trim((ret ~= "" and ret .. " " or "") .. sig), nil, table.concat(quals) .. name, params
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

--- Separa "a, b<c, d>, e" pelas vírgulas de fora (ignora as de <>/()/{})
local function split_params(s)
  local list, depth, cur = {}, 0, {}
  for c in s:gmatch(".") do
    if c:match("[<%({]") then
      depth = depth + 1
    elseif c:match("[>%)}]") then
      depth = depth - 1
    end
    if c == "," and depth == 0 then
      list[#list + 1] = table.concat(cur)
      cur = {}
    else
      cur[#cur + 1] = c
    end
  end
  if vim.trim(table.concat(cur)) ~= "" then
    list[#list + 1] = table.concat(cur)
  end
  return list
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
  local sig, err, qualified, params = M.definition_signature(buf)
  if not sig then
    vim.notify(err, vim.log.levels.WARN, { title = "C++" })
    return
  end

  local src, is_new = source_for(buf, file)
  vim.cmd("silent! write")
  vim.cmd.edit(vim.fn.fnameescape(src))
  local sbuf = api.nvim_get_current_buf()

  if is_new and api.nvim_buf_line_count(sbuf) == 1 and api.nvim_buf_get_lines(sbuf, 0, 1, false)[1] == "" then
    local rel = vim.fs.relpath(vim.fs.dirname(src), file) or vim.fn.fnamemodify(file, ":t")
    api.nvim_buf_set_lines(sbuf, 0, -1, false, { ('#include "%s"'):format(rel) })
  end

  -- já existe (mesmo nome E mesmos tipos de parâmetros)? só pula até ela.
  -- Só o nome não basta: com sobrecarga, soma(int) não é soma(double).
  local lines = api.nvim_buf_get_lines(sbuf, 0, -1, false)
  local needle = qualified:gsub("%s+", "") .. "("
  local want = M.param_shape(params)
  for i, l in ipairs(lines) do
    local found = l:gsub("%s+", ""):find(needle, 1, true)
    -- o "(" logo depois do nome; os parâmetros podem seguir nas próximas linhas
    local _, name_end = l:find(qualified, 1, true)
    local open = found and l:find("(", name_end or 1, true)
    local args = open
      and (l:sub(open) .. " " .. table.concat(lines, " ", i + 1, math.min(#lines, i + 10))):match("^%b()")
    if args and M.param_shape(split_params(args:sub(2, -2))) == want then
      api.nvim_win_set_cursor(0, { i, 0 })
      vim.notify("A implementação já existe", vim.log.levels.INFO, { title = "C++" })
      return
    end
  end

  local new = { sig .. " {", "    ", "}" }
  if lines[#lines] ~= "" then
    table.insert(new, 1, "")
  end
  api.nvim_buf_set_lines(sbuf, -1, -1, false, new)
  local last = api.nvim_buf_line_count(sbuf)
  api.nvim_win_set_cursor(0, { last - 1, 4 })
  vim.cmd("startinsert!")
end

return M
