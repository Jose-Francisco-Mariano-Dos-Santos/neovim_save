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
---@field refresh_key? string|false tecla de atualizar (padrão "r"; false = nenhuma)

local ns = api.nvim_create_namespace("custom_lista")

function M.view(opts)
  local buf = api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].filetype = "servers"
  local width = math.min(opts.width or 120, vim.o.columns - 4)
  local height = math.min(32, vim.o.lines - 6)
  -- refresh_key = false: a letra "r" fica livre para os atalhos da tela
  local refresh_key = opts.refresh_key == nil and "r" or opts.refresh_key
  local help = { "q sair" }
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
    footer = " " .. table.concat(help, " · ") .. " ",
    footer_pos = "center",
  })
  vim.wo[win].cursorline = true
  vim.wo[win].wrap = false

  local v = { buf = buf, win = win, items = {} }
  local timer, placed
  local function set(lines, items, hl)
    if not api.nvim_buf_is_valid(buf) then
      return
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
    for _, h in ipairs(hl or {}) do
      if h[1] < #lines then
        api.nvim_buf_set_extmark(buf, ns, h[1], 0, { line_hl_group = h[2] })
      end
    end
    v.items = items or {}
    -- na primeira carga, o cursor vai para o primeiro item (pula o cabeçalho)
    if not placed and next(v.items) and api.nvim_win_is_valid(win) then
      placed = true
      local first = math.huge
      for l in pairs(v.items) do
        first = math.min(first, l)
      end
      api.nvim_win_set_cursor(win, { first, 0 })
    end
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
