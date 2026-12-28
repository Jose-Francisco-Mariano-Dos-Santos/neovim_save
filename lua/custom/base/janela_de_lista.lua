------------------------------------------------------------------
-- LISTA: janela flutuante genérica com itens, teclas e atualização.
-- Usada pelas telas de servidores, painel, segurança e chaves.
--
--   local v = require("custom.base.janela_de_lista").view({
--     title = "Título",
--     render = function(set) set(linhas, itens_por_linha, destaques) end,
--     keys = { { "d", function(item, view) ... end, "remover" } },
--     every = 10,   -- tecla "a" liga atualização automática
--     fit = true,   -- altura acompanha o conteúdo
--   })
--   v.refresh() · v.item() · v.close()
--
-- Aparência (igual em todas as telas, a partir do destaque que cada uma já dá):
--   "Title"         seção, com uma régua até a borda
--   "Diagnostic*"   a cor vai só no sinal de estado (● ○ ◐ ◌ ✓ ✗) quando a linha
--                   começa por um; sem sinal, na linha toda
--   "PainelAcoes"   linha de ações: { linha, "PainelAcoes", colunas = {2, 34} }
--                   põe a tecla que começa em cada coluna (em bytes) em destaque
--   direita = "2/7" num "Title": texto no fim da régua
--   partes = { { início, fim, grupo } }   cor por trecho (colunas em bytes),
--                   somada ao destaque da linha
--   hint = function(item)   texto à direita, só na linha do cursor
--   accent = "Grupo"        cor do título da janela
--   "]" e "["       seção seguinte e anterior
--   "?"             lista todas as teclas (se a tela não usar "?" para ajuda)
------------------------------------------------------------------
local M = {}
local api, uv = vim.api, vim.uv
---------------------------------------------------------------
-- Janela de lista genérica (flutuante, com atalhos e atualização)
---------------------------------------------------------------
---@class ListaView
---@field title string
---@field render fun(cb: fun(lines: string[], items?: table<integer, any>, hl?: {[1]:integer, [2]:string}[]))
---@field keys? {[1]:string, [2]:fun(item:any, view:table), [3]:string}[]
---@field every? integer auto-atualização em segundos (tecla "a" liga/desliga)
---@field footer? string[] itens do rodapé (padrão: todas as teclas)
---@field fit? boolean altura acompanha o conteúdo
---@field width? integer largura máxima (padrão 120)
---@field hint? fun(item:any): string? texto à direita na linha do cursor
---@field accent? string grupo de cor do título
---@field refresh_key? string|false tecla de atualizar (padrão "r"; false = nenhuma)

local ns = api.nvim_create_namespace("custom_lista")
local ns_hint = api.nvim_create_namespace("custom_lista_dica")

-- cores: o tema define (interface/tema_jetbrains.lua); com outro tema valem estas
local links = {
  PainelSecao = "Title",
  PainelRegua = "WinSeparator",
  PainelTexto = "NormalFloat",
  PainelNome = "Normal",
  PainelDica = "Special",
  PainelApagado = "Comment",
  PainelTecla = "Special",
  PainelCursor = "CursorLine",
  PainelOk = "DiagnosticOk",
  PainelAviso = "DiagnosticWarn",
  PainelErro = "DiagnosticError",
}
local state_hl = { DiagnosticOk = "PainelOk", DiagnosticWarn = "PainelAviso", DiagnosticError = "PainelErro" }
local signs = {}
for _, c in ipairs({ "●", "○", "◐", "◌", "✓", "✗", "✔", "✘", "⚠", "󰄬", "󰅖" }) do
  signs[c] = true
end

--- pinta a linha `row` (0-based) conforme o destaque pedido pela tela
local function paint(buf, row, line, h, width)
  local group = h[2]
  for _, p in ipairs(h.partes or {}) do
    local from, to = math.min(p[1], #line), math.min(p[2], #line)
    if from < to then
      api.nvim_buf_set_extmark(buf, ns, row, from, { end_col = to, hl_group = p[3] })
    end
  end
  if not group then
    return
  end
  if group == "PainelAcoes" then
    for _, col in ipairs(h.colunas or {}) do
      local key = line:sub(col + 1):match("^%S+")
      if key then
        api.nvim_buf_set_extmark(buf, ns, row, col, { end_col = col + #key, hl_group = "PainelTecla" })
      end
    end
    return
  end
  if group == "Title" then
    local right = h.direita and (" " .. h.direita) or ""
    local fill = width - vim.fn.strdisplaywidth(line) - vim.fn.strdisplaywidth(right) - 3
    api.nvim_buf_set_extmark(buf, ns, row, 0, {
      end_col = #line,
      hl_group = "PainelSecao",
      virt_text = fill > 3 and { { ("─"):rep(fill), "PainelRegua" }, { right, "PainelApagado" } } or nil,
      virt_text_pos = "eol",
      hl_mode = "combine",
    })
    return
  end
  if line:find("^%s*─+%s*$") then
    group = "PainelRegua"
  elseif group == "Comment" then
    group = "PainelApagado"
  elseif state_hl[group] then
    local indent, sign = line:match("^(%s*)([^%s\128-\191][\128-\191]*)")
    group = state_hl[group]
    if signs[sign] then
      api.nvim_buf_set_extmark(buf, ns, row, #indent, { end_col = #indent + #sign, hl_group = group })
      return
    end
  end
  api.nvim_buf_set_extmark(buf, ns, row, 0, { line_hl_group = group })
end

--- rodapé com a tecla em destaque: { "d remover", ... } → { {" d ", tecla}, {"remover ", texto} }
local function footer_chunks(help)
  local out = { { " ", "FloatFooter" } }
  for _, h in ipairs(help) do
    local key, text = h:match("^(%S+) ([^=].*)$")
    if key then
      out[#out + 1] = { key, "PainelTecla" }
      out[#out + 1] = { " " .. text .. "  ", "FloatFooter" }
    else
      out[#out + 1] = { h .. "  ", "FloatFooter" }
    end
  end
  return out
end

-- campos que dizem QUAL é o item (os outros mudam a cada atualização: idade, acessos…)
local ID_FIELDS = {
  "kind",
  "id",
  "name",
  "nome",
  "label",
  "unit",
  "server",
  "proto",
  "port",
  "pid",
  "host",
  "target",
  "local",
  "remote",
  "path",
  "file",
  "line",
  "fingerprint",
}

--- assinatura do item, igual entre duas atualizações; "" = não dá para saber
local function identity(item, depth)
  if type(item) ~= "table" then
    return tostring(item)
  end
  local out = {}
  for _, f in ipairs(ID_FIELDS) do
    local value = item[f]
    if type(value) == "string" or type(value) == "number" then
      out[#out + 1] = f .. "=" .. value
    end
  end
  if (depth or 0) < 2 then
    local nested = {}
    for k, value in pairs(item) do
      if type(k) == "string" and type(value) == "table" then
        local id = identity(value, (depth or 0) + 1)
        if id ~= "" then
          nested[#nested + 1] = k .. "{" .. id .. "}"
        end
      end
    end
    table.sort(nested)
    vim.list_extend(out, nested)
  end
  return table.concat(out, "\1")
end

function M.view(opts)
  for name, link in pairs(links) do
    api.nvim_set_hl(0, name, { link = link, default = true })
  end
  local buf = api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].filetype = "servers"
  local width = math.min(opts.width or 120, vim.o.columns - 4)
  local height = math.min(32, vim.o.lines - 6)
  -- refresh_key = false: a letra "r" fica livre para os atalhos da tela
  local refresh_key = opts.refresh_key == nil and "r" or opts.refresh_key
  local own_help = false
  for _, k in ipairs(opts.keys or {}) do
    own_help = own_help or k[1] == "?"
  end
  local help = { "q sair" }
  if not own_help and #(opts.keys or {}) > 0 and not opts.footer then
    help[2] = "? teclas"
  end
  if refresh_key then
    help[#help + 1] = refresh_key .. " atualizar"
  end
  if opts.every then
    help[#help + 1] = "a auto"
  end
  if opts.footer then
    vim.list_extend(help, opts.footer)
  else
    for _, k in ipairs(opts.keys or {}) do
      help[#help + 1] = k[1] .. " " .. k[3]
    end
  end
  -- o rodapé nunca passa da borda: tira itens do fim e indica com "…"
  while #help > 2 and vim.fn.strdisplaywidth(" " .. table.concat(help, " · ") .. " ") > width - 4 do
    help[#help] = nil
    help[#help] = help[#help] and (help[#help]:gsub(" …$", "") .. " …") or nil
  end
  local win = api.nvim_open_win(buf, true, {
    relative = "editor",
    width = width,
    height = height,
    row = math.floor((vim.o.lines - height) / 2) - 1,
    col = math.floor((vim.o.columns - width) / 2),
    border = "rounded",
    style = "minimal",
    title = " " .. opts.title .. " ",
    title_pos = "center",
    footer = footer_chunks(help),
    footer_pos = "center",
  })
  vim.wo[win].cursorline = true
  vim.wo[win].wrap = false
  vim.wo[win].winhl = "CursorLine:PainelCursor" .. (opts.accent and ",FloatTitle:" .. opts.accent or "")

  local v = { buf = buf, win = win, items = {} }
  local sections = {} -- linhas (1-based) dos títulos, para "]" e "["
  --- escreve a dica do item sob o cursor (uma marca só: não redesenha a lista)
  local function show_hint()
    if not (opts.hint and api.nvim_win_is_valid(win)) then
      return
    end
    api.nvim_buf_clear_namespace(buf, ns_hint, 0, -1)
    local row = api.nvim_win_get_cursor(win)[1]
    local text = v.items[row] and opts.hint(v.items[row])
    if text and text ~= "" then
      api.nvim_buf_set_extmark(buf, ns_hint, row - 1, 0, {
        virt_text = { { text .. "  ", "PainelDica" } },
        virt_text_pos = "right_align",
        hl_mode = "combine",
      })
    end
  end
  local timer, placed
  -- item sob o cursor que sumiu numa atualização (a tela pode desenhar em duas etapas):
  -- se voltar e a pessoa não tiver saído da linha, o cursor volta para ele
  local lost ---@type { id: string, row: integer }?
  --- depois de redesenhar: o cursor segue o item, não a linha. Item sumiu = fica na linha
  local function follow(id, row)
    local best
    for line, item in pairs(v.items) do
      if identity(item) == id and (not best or math.abs(line - row) < math.abs(best - row)) then
        best = line
      end
    end
    if best then
      lost = nil
      api.nvim_win_set_cursor(win, { best, 0 })
    else
      lost = { id = id, row = api.nvim_win_get_cursor(win)[1] }
    end
  end
  local function set(lines, items, hl)
    if not api.nvim_buf_is_valid(buf) then
      return
    end
    local row = api.nvim_win_is_valid(win) and api.nvim_win_get_cursor(win)[1] or 1
    local id = v.items[row] and identity(v.items[row]) or ""
    if lost and lost.row == row then
      id = lost.id
    end
    -- nenhuma linha passa da borda: corta com "…" deixando a mesma margem
    -- da esquerda (2) do lado direito (o texto nunca "vaza" da caixa)
    local max = width - 2
    lines = vim.tbl_map(function(l)
      if vim.fn.strdisplaywidth(l) <= max then
        return l
      end
      local n = vim.fn.strchars(l)
      while n > 0 and vim.fn.strdisplaywidth(vim.fn.strcharpart(l, 0, n)) > max - 1 do
        n = n - 1
      end
      return vim.fn.strcharpart(l, 0, n) .. "…"
    end, lines)
    vim.bo[buf].modifiable = true
    api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    vim.bo[buf].modifiable = false
    if opts.fit and api.nvim_win_is_valid(win) then
      local h = math.max(8, math.min(#lines, vim.o.lines - 6))
      api.nvim_win_set_config(win, {
        relative = "editor",
        row = math.floor((vim.o.lines - h) / 2) - 1,
        col = math.floor((vim.o.columns - width) / 2),
        height = h,
      })
    end
    api.nvim_buf_clear_namespace(buf, ns, 0, -1)
    sections = {}
    for _, h in ipairs(hl or {}) do
      if h[1] < #lines then
        if h[2] == "Title" then
          sections[#sections + 1] = h[1] + 1
        end
        paint(buf, h[1], lines[h[1] + 1], h, width)
      end
    end
    v.items = items or {}
    if api.nvim_win_is_valid(win) then
      vim.wo[win].cursorline = next(v.items) ~= nil -- sem itens não há o que escolher
    end
    -- na primeira carga, o cursor vai para o primeiro item (pula o cabeçalho)
    if not placed and next(v.items) and api.nvim_win_is_valid(win) then
      placed = true
      local first = math.huge
      for l in pairs(v.items) do
        first = math.min(first, l)
      end
      api.nvim_win_set_cursor(win, { first, 0 })
    elseif id ~= "" and api.nvim_win_is_valid(win) then
      follow(id, row)
    end
    show_hint()
  end
  function v.refresh()
    opts.render(set)
  end
  function v.item()
    return v.items[api.nvim_win_get_cursor(win)[1]]
  end
  function v.close()
    if api.nvim_win_is_valid(win) then
      api.nvim_win_close(win, true)
    end
  end

  local function map(lhs, fn)
    vim.keymap.set("n", lhs, fn, { buffer = buf, nowait = true })
  end
  --- põe o cursor no primeiro item da seção seguinte (step = 1) ou anterior (-1)
  local function jump(step)
    local row, current = api.nvim_win_get_cursor(win)[1], 0
    for i, line in ipairs(sections) do
      current = line <= row and i or current
    end
    local target = sections[current + step]
    if target then
      local line = target
      while line < api.nvim_buf_line_count(buf) and not v.items[line] do
        line = line + 1
      end
      api.nvim_win_set_cursor(win, { v.items[line] and line or target, 0 })
      show_hint()
    end
  end
  map("]", function()
    jump(1)
  end)
  map("[", function()
    jump(-1)
  end)
  map("q", v.close)
  map("<Esc>", v.close)
  if refresh_key then
    map(refresh_key, v.refresh)
  end
  for _, k in ipairs(opts.keys or {}) do
    map(k[1], function()
      k[2](v.item(), v)
    end)
  end
  if not own_help then
    map("?", function()
      local all = { { "q", "sair" } }
      if #sections > 1 then
        all[#all + 1] = { "] [", "seção seguinte / anterior" }
      end
      if refresh_key then
        all[#all + 1] = { refresh_key, "atualizar" }
      end
      if opts.every then
        all[#all + 1] = { "a", "atualizar sozinho (liga/desliga)" }
      end
      for _, k in ipairs(opts.keys or {}) do
        all[#all + 1] = { k[1], k[3] or "" }
      end
      local text = vim.tbl_map(function(k)
        return ("%-6s %s"):format(k[1], k[2])
      end, all)
      vim.notify(table.concat(text, "\n"), vim.log.levels.INFO, { title = opts.title .. " · teclas" })
    end)
  end
  if opts.every then
    map("a", function()
      if timer then
        timer:stop()
        timer:close()
        timer = nil
        vim.notify("Atualização automática desligada", vim.log.levels.INFO, { title = opts.title })
      else
        timer = assert(uv.new_timer())
        timer:start(opts.every * 1000, opts.every * 1000, vim.schedule_wrap(v.refresh))
        vim.notify(("Atualizando a cada %ds"):format(opts.every), vim.log.levels.INFO, { title = opts.title })
      end
    end)
  end
  if opts.hint then
    api.nvim_create_autocmd("CursorMoved", { buffer = buf, callback = show_hint })
  end
  api.nvim_create_autocmd("BufWipeout", {
    buffer = buf,
    once = true,
    callback = function()
      if timer then
        timer:stop()
        timer:close()
      end
    end,
  })
  set({ "  carregando..." })
  v.refresh()
  return v
end

return M
