------------------------------------------------------------------
-- Tabelas markdown dentro de comentários (e docstrings) de qualquer
-- linguagem, desenhadas com bordas e colunas alinhadas:
--
--   // | Tipo | Bytes |          // ╭──────┬───────╮
--   // |------|------:|   →      // │ Tipo │ Bytes │
--   // | int | 4 |                // ├──────┼───────┤
--                                 // │ int  │     4 │
--                                 // ╰──────┴───────╯
--
-- Só muda a tela (extmarks): o arquivo continua igual. A tabela onde
-- está o cursor volta ao texto cru, para editar. Precisa da linha
-- separadora (|---|); sem ela não é tabela. Nos .md quem desenha é o
-- render-markdown (lua/plugins/markdown.lua), por isso eles ficam de fora.
------------------------------------------------------------------
local M = {}
local api = vim.api

local ns = api.nvim_create_namespace("custom_tabelas")
M.max_lines = 20000 -- arquivo maior que isso não é varrido
M.skip_ft = { markdown = true, ["markdown.mdx"] = true, help = true }

--- Divide "| a | b \| c |" em { "a", "b \| c" } (a barra escapada não divide)
function M.cells(s)
  s = s:gsub("^%s*|", ""):gsub("|%s*$", "")
  local out, cur, i = {}, {}, 1
  while i <= #s do
    local c = s:sub(i, i)
    if c == "\\" and s:sub(i + 1, i + 1) == "|" then
      cur[#cur + 1] = "\\|"
      i = i + 2
    else
      if c == "|" then
        out[#out + 1] = vim.trim(table.concat(cur))
        cur = {}
      else
        cur[#cur + 1] = c
      end
      i = i + 1
    end
  end
  out[#out + 1] = vim.trim(table.concat(cur))
  return out
end

--- Alinhamento de cada coluna pela linha separadora, ou nil se não for uma
function M.delimiter(s)
  local aligns = {}
  for _, c in ipairs(M.cells(s)) do
    if not c:match("^:?%-+:?$") then
      return nil
    end
    local l, r = c:sub(1, 1) == ":", c:sub(-1) == ":"
    aligns[#aligns + 1] = (l and r) and "center" or r and "right" or "left"
  end
  return #aligns > 0 and aligns or nil
end

--- "  // | a |" → "  // ", "| a |". O que vem antes da barra precisa parecer
--- prefixo de comentário (// # -- * ; %): `let f = |x|` não é tabela.
function M.split(line)
  local pre, rest = line:match("^(%s*[^%w%s|\"'`]*%s*)(|.*)$")
  if rest and rest:find("|", 2, true) then
    return pre, rest
  end
end

--- Acha as tabelas em `lines` (0-based nas linhas devolvidas).
--- `is_comment(row, col)` confirma que a posição está num comentário/string.
function M.find(lines, is_comment)
  local blocks, i = {}, 1
  while i < #lines do
    local pre, head, pre2, delim
    -- filtro barato: só vale dividir se a linha de baixo parece separadora (|--, | :-)
    if lines[i + 1]:find("|[%s:]*%-") then
      pre, head = M.split(lines[i])
      pre2, delim = M.split(lines[i + 1])
    end
    local aligns = pre and pre == pre2 and M.delimiter(delim)
    if aligns and is_comment(i - 1, #pre) then
      local b = { first = i - 1, prefix = pre, aligns = aligns, rows = { M.cells(head) } }
      local j = i + 2
      while j <= #lines do
        local p, r = M.split(lines[j])
        if p ~= pre then
          break
        end
        b.rows[#b.rows + 1] = M.cells(r)
        j = j + 1
      end
      b.last = j - 2 -- j é 1-based e já passou da última linha
      blocks[#blocks + 1] = b
      i = j
    else
      i = i + 1
    end
  end
  return blocks
end

local function pad(s, w, align)
  local gap = w - vim.fn.strdisplaywidth(s)
  if align == "right" then
    return (" "):rep(gap) .. s
  elseif align == "center" then
    local l = math.floor(gap / 2)
    return (" "):rep(l) .. s .. (" "):rep(gap - l)
  end
  return s .. (" "):rep(gap)
end

--- Linhas desenhadas de uma tabela: { top, header, sep, row..., bottom },
--- cada uma lista de { texto, grupo } (formato de virt_text)
function M.layout(b)
  local ncol = #b.aligns
  local widths = {}
  for c = 1, ncol do
    widths[c] = 1
    for _, row in ipairs(b.rows) do
      widths[c] = math.max(widths[c], vim.fn.strdisplaywidth(row[c] or ""))
    end
  end
  local function border(l, m, r)
    local parts = {}
    for c = 1, ncol do
      parts[c] = ("─"):rep(widths[c] + 2)
    end
    return { { l .. table.concat(parts, m) .. r, "ComentarioTabelaBorda" } }
  end
  local function row(cells, hl)
    local out = { { "│", "ComentarioTabelaBorda" } }
    for c = 1, ncol do
      out[#out + 1] = { " " .. pad(cells[c] or "", widths[c], b.aligns[c]) .. " ", hl }
      out[#out + 1] = { "│", "ComentarioTabelaBorda" }
    end
    return out
  end
  local lines = { border("╭", "┬", "╮"), row(b.rows[1], "ComentarioTabelaTitulo"), border("├", "┼", "┤") }
  for r = 2, #b.rows do
    lines[#lines + 1] = row(b.rows[r], "ComentarioTabelaTexto")
  end
  lines[#lines + 1] = border("╰", "┴", "╯")
  return lines
end

local function new_checker(buf)
  local parser = vim.treesitter.get_parser(buf, nil, { error = false })
  if not parser then
    -- sem tree-sitter: o prefixo precisa ter algo além de espaços
    return function(row, col)
      local line = api.nvim_buf_get_lines(buf, row, row + 1, false)[1] or ""
      return line:sub(1, col):find("%S") ~= nil
    end
  end
  parser:parse(true)
  return function(row, col)
    local ok, node = pcall(vim.treesitter.get_node, { bufnr = buf, pos = { row, col }, ignore_injections = false })
    while ok and node do
      local t = node:type()
      if t:find("comment") or t:find("string") then
        return true
      end
      node = node:parent()
    end
    return false
  end
end

--- O parse do arquivo inteiro (com as linguagens embutidas) é caro e roda a cada
--- mudança: só acontece se M.find achar mesmo uma linha separadora (|---|).
--- Ter "|" no texto (tipos, "a || b") não basta.
local function comment_checker(buf)
  local check
  return function(row, col)
    check = check or new_checker(buf)
    return check(row, col)
  end
end

local state = {} -- buf -> { blocks, active }

local function active_block(blocks, row)
  for k, b in ipairs(blocks) do
    if row >= b.first and row <= b.last then
      return k
    end
  end
end

local function draw(buf, active)
  api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  local st = state[buf]
  for k, b in ipairs(st.blocks) do
    if k ~= active then
      local lay = M.layout(b)
      local indent = { { b.prefix:gsub("\t", (" "):rep(vim.bo[buf].tabstop)), "@comment" } }
      local function vline(chunks)
        return { vim.list_extend(vim.deepcopy(indent), chunks) }
      end
      local col = #b.prefix
      api.nvim_buf_set_extmark(buf, ns, b.first, 0, { virt_lines = vline(lay[1]), virt_lines_above = true })
      for r = b.first, b.last do
        local line = api.nvim_buf_get_lines(buf, r, r + 1, false)[1]
        local idx = r - b.first + 2 -- lay[2] = cabeçalho, lay[3] = separador...
        api.nvim_buf_set_extmark(buf, ns, r, col, { end_col = #line, conceal = "" })
        api.nvim_buf_set_extmark(buf, ns, r, col, { virt_text = lay[idx], virt_text_pos = "inline" })
      end
      api.nvim_buf_set_extmark(buf, ns, b.last, 0, { virt_lines = vline(lay[#lay]) })
    end
  end
  st.active = active
end

local function eligible(buf)
  return api.nvim_buf_is_valid(buf)
    and vim.bo[buf].buftype == ""
    and not M.skip_ft[vim.bo[buf].filetype]
    and api.nvim_buf_line_count(buf) <= M.max_lines
end

local function cursor_row(buf)
  local win = api.nvim_get_current_win()
  if api.nvim_win_get_buf(win) == buf then
    return api.nvim_win_get_cursor(win)[1] - 1
  end
end

function M.update(buf)
  buf = buf or api.nvim_get_current_buf()
  if not eligible(buf) then
    if api.nvim_buf_is_valid(buf) then
      api.nvim_buf_clear_namespace(buf, ns, 0, -1)
    end
    state[buf] = nil
    return
  end
  local lines = api.nvim_buf_get_lines(buf, 0, -1, false)
  local has = false
  for _, l in ipairs(lines) do
    if l:find("|", 1, true) then
      has = true
      break
    end
  end
  state[buf] = { blocks = has and M.find(lines, comment_checker(buf)) or {} }
  local row = cursor_row(buf)
  draw(buf, row and active_block(state[buf].blocks, row))
end

--- Cursor entrou/saiu de uma tabela: redesenha só se mudou
local function on_cursor(buf)
  local st = state[buf]
  local row = st and #st.blocks > 0 and cursor_row(buf)
  if row then
    local a = active_block(st.blocks, row)
    if a ~= st.active then
      draw(buf, a)
    end
  end
end

function M.setup()
  api.nvim_set_hl(0, "ComentarioTabelaBorda", { link = "@punctuation.special", default = true })
  api.nvim_set_hl(0, "ComentarioTabelaTitulo", { link = "Title", default = true })
  api.nvim_set_hl(0, "ComentarioTabelaTexto", { link = "@comment", default = true })
  local group = api.nvim_create_augroup("custom_tabelas", { clear = true })
  local pending = {}
  api.nvim_create_autocmd({ "BufWinEnter", "TextChanged", "InsertLeave", "FileType" }, {
    group = group,
    callback = function(ev)
      if pending[ev.buf] then
        return
      end
      pending[ev.buf] = true
      -- depois do tree-sitter/filetype assentarem, e uma vez só por rajada de mudanças
      vim.defer_fn(function()
        pending[ev.buf] = nil
        M.update(ev.buf)
      end, 80)
    end,
  })
  api.nvim_create_autocmd({ "CursorMoved", "InsertEnter" }, {
    group = group,
    callback = function(ev)
      on_cursor(ev.buf)
    end,
  })
  api.nvim_create_autocmd("BufWipeout", {
    group = group,
    callback = function(ev)
      state[ev.buf] = nil
    end,
  })
end

return M
