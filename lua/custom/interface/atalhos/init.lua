------------------------------------------------------------------
-- ATALHOS · PAINEL PRÓPRIO (substitui o which-key para o menu do <leader>).
-- Em Lua puro: ao apertar <leader>, abre um painel com as continuações; cada
-- tecla vai filtrando até chegar num atalho, que é então executado. Sem
-- plugin, sem binário — roda igual em Linux, macOS e Windows.
--
-- Como funciona (parecido com o which-key, mas nosso):
--   1. mapeia <leader> (normal) para M.open()
--   2. lê os teclados em laço com vim.fn.getcharstr()
--   3. coleta os atalhos reais (nvim_get_keymap) que começam pelo prefixo
--   4. mostra num float; Esc sai, <BS> volta um nível, <CR> executa o exato
--   5. ao casar um atalho, chama o callback dele (ou alimenta o rhs)
-- Grupos/ícones/cores/rótulos vêm de grupos.lua.
------------------------------------------------------------------
local M = {}
local api = vim.api
local Grupos = require("custom.interface.atalhos.grupos")

local function tc(s)
  return api.nvim_replace_termcodes(s, true, true, true)
end

local ESC, CR, BS, BS2 = tc("<Esc>"), tc("<CR>"), tc("<BS>"), "\8"
local CTRLC, GV = tc("<C-c>"), tc("gv")

local function leader()
  local l = vim.g.mapleader
  if l == nil or l == "" then
    return "\\"
  end
  return l == " " and " " or tc(l)
end

--- normaliza uma chave de grupo (notação <leader>) para bytes, como no lhs real
local function norm(key)
  key = key:gsub("<[lL]eader>", (vim.g.mapleader == " " and " ") or (vim.g.mapleader or "\\"))
  key = key:gsub("<[lL]ocalleader>", vim.g.maplocalleader or "\\")
  return tc(key)
end

-- índice (chave normalizada em bytes) -> { nome, ícone, cor }
local group_index
local function groups()
  if not group_index then
    group_index = {}
    for k, v in pairs(Grupos.groups) do
      group_index[norm(k)] = v
    end
  end
  return group_index
end

---------------------------------------------------------------
-- Coleta
---------------------------------------------------------------
--- todos os atalhos (globais + do buffer) do modo
--- Captura todos os atalhos do modo UMA vez (por abertura do painel): os mapas
--- não mudam enquanto se navega, então nada de reconsultar nvim_get_keymap nem
--- rodar nvim_replace_termcodes a cada tecla. Já exclui os nossos gatilhos e já
--- deixa o lhs em bytes.
local function build_snapshot(mode)
  local snap = {}
  for _, src in ipairs({ api.nvim_get_keymap(mode), api.nvim_buf_get_keymap(0, mode) }) do
    for _, m in ipairs(src) do
      if not (m.desc and m.desc:match("^Atalhos %(")) then
        -- tc() (nvim_replace_termcodes) só é preciso quando o lhs tem termcode
        -- (<Tab>, <C-…>); a grande maioria já é literal (" kip") → evita a chamada
        local lhs = m.lhs
        snap[#snap + 1] = { lhs = lhs:find("<", 1, true) and tc(lhs) or lhs, map = m }
      end
    end
  end
  return snap
end

--- itens no nível `prefix` (bytes), a partir do snapshot. Devolve lista ordenada
--- + o atalho exato (aquele cujo lhs == prefix), se existir.
local function collect(prefix, snap)
  local plen = #prefix
  local direct, subgroups, exact = {}, {}, nil
  for _, e in ipairs(snap) do
    local lhs = e.lhs
    if lhs == prefix then
      exact = e.map
    elseif #lhs > plen and lhs:sub(1, plen) == prefix then
      local nextk = lhs:sub(plen + 1, plen + 1) -- próxima tecla (1 byte)
      if #lhs == plen + 1 then
        if not direct[nextk] then
          direct[nextk] =
            { kind = "action", key = nextk, desc = Grupos.label(e.map.desc or e.map.rhs or ""), map = e.map }
        end
      else
        subgroups[nextk] = true
      end
    end
  end
  local items = {}
  for nextk, tbl in pairs(direct) do
    if not subgroups[nextk] then
      items[#items + 1] = tbl
    end
  end
  for nextk in pairs(subgroups) do
    local g = groups()[prefix .. nextk]
    items[#items + 1] = {
      kind = "group",
      key = nextk,
      desc = g and g[1] or "…",
      icon = g and g[2],
      color = g and g[3],
      exact = direct[nextk] and direct[nextk].map, -- atalho que também é prefixo
    }
  end
  table.sort(items, function(a, b)
    if (a.kind == "group") ~= (b.kind == "group") then
      return a.kind == "group" -- grupos primeiro
    end
    return a.key:lower() < b.key:lower()
  end)
  return items, exact
end

---------------------------------------------------------------
-- Render
---------------------------------------------------------------
local state = { buf = nil, win = nil }
local ns = api.nvim_create_namespace("custom_atalhos")

-- nome legível de uma tecla em bytes (" " → "␣", "\t" → "<Tab>")
local function keylabel(b)
  if b == " " then
    return "␣"
  elseif b == "\t" then
    return "⇥"
  end
  return b
end

local function close()
  if state.win and api.nvim_win_is_valid(state.win) then
    api.nvim_win_close(state.win, true)
  end
  state.win, state.buf = nil, nil
end

-- largura de exibição de uma célula "ícone · tecla → rótulo"
-- (ícone = 2 colunas, 1 espaço, tecla, seta de 3, rótulo)
local function cell_width(it)
  return 2 + 1 + vim.fn.strdisplaywidth(keylabel(it.key)) + 3 + vim.fn.strdisplaywidth(it.desc)
end

local function render(items, exact, prefix)
  local n = #items
  local cellw = 20
  for _, it in ipairs(items) do
    cellw = math.max(cellw, cell_width(it))
  end
  cellw = math.min(cellw + 2, 46)
  local avail = vim.o.columns - 6
  local cols = math.max(1, math.min(n > 0 and n or 1, math.floor(avail / cellw)))
  local rows = math.max(1, math.ceil(n / cols))

  local lines, hls = {}, {}
  for r = 1, rows do
    lines[r] = " " -- margem esquerda; os offsets de destaque já contam com ela
  end
  for c = 0, cols - 1 do
    for r = 1, rows do
      local it = items[c * rows + r]
      if it then
        local line = lines[r]
        local startb = #line
        -- ícone com largura fixa de 2 colunas + 1 espaço antes da tecla (grupos
        -- e ações alinham na mesma coluna, com respiro entre ícone e letra)
        local glyph = (it.kind == "group" and (it.icon or "") ~= "") and it.icon or (it.kind == "group" and "+" or "")
        local icon = glyph .. string.rep(" ", math.max(0, 2 - vim.fn.strdisplaywidth(glyph)))
        local gap = " "
        local key = keylabel(it.key)
        local arrow = it.kind == "group" and " ▸ " or " → "
        local cell = icon .. gap .. key .. arrow .. it.desc
        if vim.fn.strdisplaywidth(cell) > cellw - 1 then
          cell = vim.fn.strcharpart(cell, 0, cellw - 2) .. "…"
        end
        local iconend = startb + #icon
        local kb = iconend + #gap
        local ab = kb + #key
        local db = ab + #arrow
        local endb = startb + #cell
        hls[#hls + 1] = { r - 1, kb, ab, "AtalhosKey" }
        hls[#hls + 1] = { r - 1, ab, db, "AtalhosSep" }
        if it.kind == "group" then
          hls[#hls + 1] = { r - 1, startb, iconend, Grupos.hl(it.color) }
          hls[#hls + 1] = { r - 1, db, endb, Grupos.hl(it.color) }
        end
        local pad = cellw - vim.fn.strdisplaywidth(cell)
        lines[r] = line .. cell .. string.rep(" ", math.max(1, pad))
      end
    end
  end
  if n == 0 then
    lines = { exact and "  <CR> executa este atalho · <Esc> fecha" or "  (sem atalhos aqui)" }
  end

  -- trilha: nome do grupo atual (ou ␣ na raiz do <leader>)
  local g = groups()[prefix]
  local crumb = g and g[1] or (prefix:gsub(leader(), "␣", 1):gsub("%s", "␣"))
  local title = (" %s%s "):format(crumb, exact and "  ·  <CR> executa" or "")

  local width = math.min(cols * cellw + 2, vim.o.columns - 4)
  local height = math.min(#lines, vim.o.lines - 6)
  if not (state.buf and api.nvim_buf_is_valid(state.buf)) then
    state.buf = api.nvim_create_buf(false, true)
    vim.bo[state.buf].bufhidden = "wipe"
  end
  api.nvim_buf_set_lines(state.buf, 0, -1, false, lines)
  api.nvim_buf_clear_namespace(state.buf, ns, 0, -1)
  for _, h in ipairs(hls) do
    pcall(api.nvim_buf_set_extmark, state.buf, ns, h[1], h[2], { end_col = h[3], hl_group = h[4] })
  end
  local cfg = {
    relative = "editor",
    row = vim.o.lines - height - 3,
    col = math.floor((vim.o.columns - width) / 2),
    width = width,
    height = math.max(1, height),
    style = "minimal",
    border = "rounded",
    title = title,
    title_pos = "center",
    zindex = 250,
  }
  if state.win and api.nvim_win_is_valid(state.win) then
    api.nvim_win_set_config(state.win, cfg)
  else
    state.win = api.nvim_open_win(state.buf, false, cfg)
    vim.wo[state.win].winhl = "Normal:NormalFloat,FloatBorder:FloatBorder"
  end
  vim.cmd.redraw()
end

---------------------------------------------------------------
-- Execução
---------------------------------------------------------------
local function exec(m, mode)
  close()
  if not m then
    return
  end
  vim.schedule(function()
    if mode == "x" then
      api.nvim_feedkeys(GV, "n", false) -- devolve a seleção visual
    end
    if m.callback then
      pcall(m.callback)
    elseif m.rhs and m.rhs ~= "" then
      api.nvim_feedkeys(tc(m.rhs), m.noremap == 1 and "n" or "m", false)
    end
  end)
end

---------------------------------------------------------------
-- Laço principal
---------------------------------------------------------------
--- devolve teclas ao Neovim (para prefixos nativos g/z/[/]): "n" = sem remap,
--- assim não cai de novo no nosso próprio mapeamento do prefixo
local function passthrough(keys)
  api.nvim_feedkeys(keys, "n", false)
end

function M.open(opts)
  opts = opts or {}
  local mode = opts.mode or "n"
  if mode == "v" or mode == "V" or mode == "\22" then
    mode = "x"
  end
  local prefix = opts.prefix and norm(opts.prefix) or leader()
  local root = #prefix
  local pass = opts.passthrough
  -- snapshot único desta navegação + memo por nível (evita recoletar o mesmo
  -- prefixo no topo do laço e na checagem da próxima tecla)
  local snap = build_snapshot(mode)
  local memo = {}
  local function at(p)
    local c = memo[p]
    if not c then
      c = { collect(p, snap) }
      memo[p] = c
    end
    return c[1], c[2]
  end
  while true do
    local items, exact = at(prefix)
    if #items == 0 and not exact then
      close()
      if pass then
        passthrough(prefix) -- nada nosso aqui: segue o comportamento nativo
      end
      return
    end
    render(items, exact, prefix)
    local ok, ch = pcall(vim.fn.getcharstr)
    if not ok then
      close()
      return
    end
    if ch == ESC or ch == CTRLC then
      close()
      return
    elseif ch == CR then
      if exact then
        return exec(exact, mode)
      end
    elseif ch == BS or ch == BS2 then
      if #prefix > root then
        prefix = prefix:sub(1, #prefix - 1)
      else
        close()
        return
      end
    else
      local np = prefix .. ch
      local nitems, nexact = at(np)
      if #nitems > 0 then
        prefix = np -- ainda há para onde descer
      elseif nexact then
        return exec(nexact, mode) -- casou um atalho exato
      elseif pass then
        -- tecla sem atalho nosso num prefixo nativo: devolve tudo ao Neovim
        -- (gg, gj, ]c, zf... continuam funcionando)
        close()
        passthrough(np)
        return
      end
      -- no <leader>: tecla sem destino é ignorada (mantém o nível)
    end
  end
end

-- expostos para os testes (tests/atalhos.lua)
M._collect = function(prefix, mode)
  return collect(prefix, build_snapshot(mode))
end
M._norm = norm

---------------------------------------------------------------
-- Setup
---------------------------------------------------------------
function M.setup(opts)
  opts = opts or {}
  Grupos.setup_highlights()
  -- menu do <leader> em normal e visual
  vim.keymap.set("n", "<leader>", function()
    M.open({ mode = "n" })
  end, { silent = true, desc = "Atalhos (painel)" })
  vim.keymap.set("x", "<leader>", function()
    M.open({ mode = "x" })
  end, { silent = true, desc = "Atalhos (painel)" })
  -- prefixos nativos (g, z, [, ]) com passthrough: mostram o painel mas os
  -- movimentos embutidos (gg, gj, ]c, zf...) deveriam continuar intactos. Só
  -- normal e visual — operator-pending (dgg, cgg) segue 100% nativo.
  -- OPT-IN (padrão desligado): interceptar g/z/[/] mexe com a navegação básica
  -- e não deu para validar em headless (o Neovim sem TTY não processa as teclas
  -- devolvidas). Ligue com setup({ prefixos_nativos = true }) e teste numa
  -- sessão real; se gg/gj/]c falharem, é só desligar.
  if opts.prefixos_nativos == true then
    for _, p in ipairs({ "g", "z", "[", "]" }) do
      vim.keymap.set({ "n", "x" }, p, function()
        M.open({ prefix = p, passthrough = true, mode = vim.fn.mode() })
      end, { silent = true, desc = "Atalhos (" .. p .. ")" })
    end
  end
end

return M
