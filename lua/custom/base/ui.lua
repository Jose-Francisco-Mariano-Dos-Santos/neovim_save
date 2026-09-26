------------------------------------------------------------------
-- UI: peças de tela usadas por vários módulos (avisos, perguntas, janela
-- flutuante). Sem plugins: com o snacks.nvim, vim.ui.input/select já ficam
-- iguais aos outros menus.
--
--   local ui = require("custom.base.ui")
--   local notify = ui.notifier("Servidores")   notify("texto"[, nível])
--   ui.input("Porta: ", "22", function(v) ... end)   (Esc = não chama)
--   ui.select(itens, "Escolha", formatar, function(item) ... end)
--   ui.ask_yes("Remover?", function() ... end[, padrão_não])
--   local buf, close = ui.float("Título", linhas, "markdown", " q fecha ")
------------------------------------------------------------------
local M = {}
local api = vim.api

--- função notify(msg, nível) com o título da área
---@param title string
---@param extra? table opções extras do vim.notify (ex.: {id=...} para substituir o aviso anterior)
function M.notifier(title, extra)
  local opts = vim.tbl_extend("force", { title = title }, extra or {})
  return function(msg, level)
    vim.notify(msg, level or vim.log.levels.INFO, opts)
  end
end

--- pede um texto; cb(texto sem espaços nas pontas). Esc não chama cb.
function M.input(prompt, default, cb)
  vim.ui.input({ prompt = prompt, default = default }, function(v)
    if v ~= nil then
      cb(vim.trim(v))
    end
  end)
end

--- escolhe um item; cb(item). Esc não chama cb.
function M.select(items, prompt, format, cb)
  vim.ui.select(items, { prompt = prompt, format_item = format }, function(item)
    if item then
      cb(item)
    end
  end)
end

--- pergunta sim/não; cb() só no "Sim". default_no: "Não" vem primeiro (Enter = não)
function M.ask_yes(prompt, cb, default_no)
  local opts = default_no and { "Não", "Sim" } or { "Sim", "Não" }
  vim.ui.select(opts, { prompt = prompt }, function(choice)
    if choice == "Sim" then
      cb()
    end
  end)
end

--- janela flutuante centralizada (q/Esc fecham) → buf, close
function M.float(title, lines, ft, footer)
  local buf = api.nvim_create_buf(false, true)
  api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].filetype = ft
  vim.bo[buf].bufhidden = "wipe"
  local width = math.min(math.max(70, math.floor(vim.o.columns * 0.75)), vim.o.columns - 4)
  local height = math.min(math.max(10, #lines + 1), vim.o.lines - 6)
  local win = api.nvim_open_win(buf, true, {
    relative = "editor",
    width = width,
    height = height,
    row = math.floor((vim.o.lines - height) / 2) - 1,
    col = math.floor((vim.o.columns - width) / 2),
    border = "rounded",
    title = " " .. title .. " ",
    title_pos = "center",
    footer = footer,
    footer_pos = "center",
    style = "minimal",
  })
  vim.wo[win].wrap = true
  vim.wo[win].cursorline = true
  local function close()
    if api.nvim_win_is_valid(win) then
      api.nvim_win_close(win, true)
    end
  end
  vim.keymap.set("n", "q", close, { buffer = buf, nowait = true })
  vim.keymap.set("n", "<Esc>", close, { buffer = buf, nowait = true })
  return buf, close
end

return M
