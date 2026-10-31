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
local function all_maps(mode)
  local maps = api.nvim_get_keymap(mode)
  vim.list_extend(maps, api.nvim_buf_get_keymap(0, mode))
  return maps
end

--- itens no nível `prefix` (bytes). Devolve lista ordenada + o atalho exato
--- (aquele cujo lhs == prefix), se existir.
local function collect(prefix, mode)
  local direct, subgroups, exact = {}, {}, nil
  for _, m in ipairs(all_maps(mode)) do
    local lhs = tc(m.lhs)
    if lhs == prefix then
      exact = m
    elseif vim.startswith(lhs, prefix) and #lhs > #prefix then
      local nextk = lhs:sub(#prefix + 1, #prefix + 1) -- próxima tecla (1 byte)
      local rest = lhs:sub(#prefix + 2)
      if rest == "" then
        if not direct[nextk] then
          direct[nextk] = { kind = "action", key = nextk, desc = Grupos.label(m.desc or m.rhs or ""), map = m }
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

local function render(items, exact, typed)
  local COLS = 3
  local colw = 30
  local rows = math.ceil(#items / COLS)
  local lines, hls = {}, {}
  for r = 1, rows do
    local parts, col = {}, 0
    for c = 0, COLS - 1 do
      local it = items[r + c * rows]
      if it then
        local icon = it.kind == "group" and ((it.icon or "+") .. " ") or "  "
        local arrow = it.kind == "group" and " ▸ " or " → "
        local text = ("%s%s%s%s"):format(icon, keylabel(it.key), arrow, it.desc)
        text = vim.fn.strcharpart(text, 0, colw - 1)
        -- destaque da tecla e, para grupo, da cor
        local base = #table.concat(parts, "")
        hls[#hls + 1] = { r - 1, base + #icon, base + #icon + #it.key, "AtalhosKey" }
        if it.kind == "group" then
          hls[#hls + 1] = { r - 1, base, base + #icon, Grupos.hl(it.color) }
        end
        parts[#parts + 1] = text .. string.rep(" ", math.max(1, colw - vim.fn.strdisplaywidth(text)))
        col = col + 1
      end
    end
    lines[r] = " " .. table.concat(parts, "")
  end
  if #items == 0 then
    lines = { exact and "  <CR> executa este atalho" or "  (sem atalhos aqui)" }
  end
  local title = (" atalhos › %s%s "):format(
    (typed:gsub(leader(), "␣", 1):gsub("%s", "␣")),
    exact and " · <CR> executa" or ""
  )
  local width = math.min(COLS * colw + 2, vim.o.columns - 4)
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
      api.nvim_feedkeys(tc("gv"), "n", false) -- devolve a seleção visual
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
function M.open(opts)
  opts = opts or {}
  local mode = opts.mode or "n"
  local prefix = opts.prefix and norm(opts.prefix) or leader()
  local root = #prefix
  while true do
    local items, exact = collect(prefix, mode)
    if #items == 0 and not exact then
      close()
      return
    end
    render(items, exact, prefix)
    local ok, ch = pcall(vim.fn.getcharstr)
    if not ok then
      close()
      return
    end
    if ch == ESC or ch == tc("<C-c>") then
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
      local nitems, nexact = collect(np, mode)
      if #nitems > 0 then
        prefix = np -- ainda há para onde descer
      elseif nexact then
        return exec(nexact, mode) -- casou um atalho exato
      end
      -- tecla sem destino: ignora e mantém o nível
    end
  end
end

-- expostos para os testes (tests/atalhos.lua)
M._collect = collect
M._norm = norm

---------------------------------------------------------------
-- Setup
---------------------------------------------------------------
function M.setup()
  Grupos.setup_highlights()
  local function opener(mode)
    return function()
      M.open({ mode = mode })
    end
  end
  -- só o menu do <leader> em normal (visual segue nativo); g/z/[/] seguem nativos
  vim.keymap.set("n", "<leader>", opener("n"), { silent = true, desc = "Atalhos (painel)" })
end

return M
