------------------------------------------------------------------
-- Substituto do noice.nvim sobre a UI nativa do Neovim 0.12
-- (vim._core.ui2) + snacks.notifier.
--
-- 1) Cmdline flutuante no topo/centro (como o preset "command_palette"
--    que o LazyVim usava no noice). Busca (/ ?) continua embaixo.
-- 2) Erros/avisos viram notificações do snacks; todas as outras mensagens
--    vão para o histórico de notificações sem aparecer como popup.
-- 3) <S-Enter> na cmdline: roda o comando e mostra a saída numa janela.
-- 4) Progresso do LSP como notificação (com spinner).
--
-- ui2 é experimental: se a API interna mudar, cada parte falha em
-- silêncio e o Neovim volta ao comportamento padrão.
------------------------------------------------------------------
local M = {}
local api = vim.api

local error_kinds = { emsg = true, echoerr = true, lua_error = true, rpc_error = true }
-- Mensagens que não valem guardar no histórico
local skip_kinds = { search_count = true, return_prompt = true, completion = true }

local function chunks_to_text(content)
  local parts = {}
  for _, chunk in ipairs(content or {}) do
    parts[#parts + 1] = chunk[2]
  end
  return vim.trim(table.concat(parts))
end

---------------------------------------------------------------
-- 1) Cmdline flutuante
---------------------------------------------------------------
local cmdline_titles = {
  [":"] = "  Cmdline ",
  ["="] = " 󰇼 Calculadora ",
  ["@"] = "  Input ",
}

local function float_cmdline(ui, firstc, prompt)
  local win = ui.wins.cmd
  if not api.nvim_win_is_valid(win) or ui.cmd.srow > 0 or vim.fn.getcmdwintype() ~= "" then
    return
  end
  local title = #prompt > 0 and "  Input " or cmdline_titles[firstc]
  if not title then
    return -- busca (/ ?) fica embaixo
  end
  local line = vim.fn.getcmdline()
  if firstc == ":" and line:match("^%s*lua[%s=]") then
    title = "  Lua "
  end
  local text = firstc .. prompt .. line
  local width = math.min(vim.o.columns - 4, math.max(60, api.nvim_strwidth(text) + 4))
  api.nvim_win_set_config(win, {
    relative = "editor",
    row = math.min(5, math.floor(vim.o.lines * 0.2)),
    col = math.floor((vim.o.columns - width) / 2),
    width = width,
    height = 1,
    border = "rounded",
    title = title,
    title_pos = "center",
    hide = false,
  })
  local height = api.nvim_win_text_height(win, {}).all
  if height > 1 then
    api.nvim_win_set_height(win, math.min(height, 10))
  end
  M.floating = true
end

local function restore_cmdline(ui)
  if not M.floating or not api.nvim_win_is_valid(ui.wins.cmd) then
    return
  end
  M.floating = false
  api.nvim_win_set_config(ui.wins.cmd, {
    relative = "laststatus",
    row = 1,
    col = 0,
    width = 10000,
    height = math.max(ui.cmdheight, 1),
    border = "none",
    hide = ui.cmdheight == 0,
  })
end

---------------------------------------------------------------
-- 2) Mensagens -> notificações / histórico
---------------------------------------------------------------
local function route_message(kind, content)
  if skip_kinds[kind] then
    return
  end
  local text = chunks_to_text(content)
  if text == "" then
    return
  end
  vim.schedule(function()
    if error_kinds[kind] then
      Snacks.notifier.notify(text, vim.log.levels.ERROR, { title = "Erro" })
    elseif kind == "wmsg" then
      Snacks.notifier.notify(text, vim.log.levels.WARN, { title = "Aviso" })
    else
      -- Só histórico (o filtro em plugins/ui.lua esconde as "silent")
      Snacks.notifier.notify(text, vim.log.levels.INFO, { title = "Mensagem", silent = true })
    end
  end)
end

---------------------------------------------------------------
-- 3) <S-Enter>: saída do comando numa janela
---------------------------------------------------------------
local function redirect_cmdline()
  if vim.fn.getcmdtype() ~= ":" then
    return "<S-CR>"
  end
  local cmd = vim.fn.getcmdline()
  vim.schedule(function()
    vim.fn.histadd("cmd", cmd)
    local ok, out = pcall(vim.fn.execute, cmd)
    local lines = vim.split(vim.trim(ok and out or tostring(out)), "\n")
    Snacks.win({
      text = lines,
      title = " " .. cmd .. " ",
      title_pos = "center",
      border = "rounded",
      width = 0.7,
      height = math.min(#lines + 1, math.floor(vim.o.lines * 0.7)),
      wo = { wrap = true, conceallevel = 0 },
      bo = { filetype = "noice_redirect", modifiable = false },
      keys = { q = "close", ["<Esc>"] = "close" },
    })
  end)
  return "<C-c>"
end

---------------------------------------------------------------
-- 4) Progresso do LSP
---------------------------------------------------------------
local spinner = { "⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏" }

local function lsp_progress(ev)
  local value = ev.data.params.value
  if type(value) ~= "table" then
    return
  end
  vim.notify(vim.lsp.status(), vim.log.levels.INFO, {
    id = "lsp_progress",
    title = "LSP",
    history = false,
    opts = function(notif)
      notif.icon = value.kind == "end" and " " or spinner[math.floor(vim.uv.hrtime() / (1e6 * 80)) % #spinner + 1]
    end,
  })
end

---------------------------------------------------------------
-- Setup
---------------------------------------------------------------
function M.setup()
  local group = api.nvim_create_augroup("custom_ui", { clear = true })
  api.nvim_create_autocmd("LspProgress", { group = group, callback = lsp_progress })
  vim.keymap.set("c", "<S-CR>", redirect_cmdline, { expr = true, desc = "Redirecionar saída da cmdline" })

  local ok, ui = pcall(require, "vim._core.ui2")
  if not ok then
    return
  end
  pcall(ui.enable, {})
  if not (ui.cmd and ui.msg) then
    return -- sem UI anexada (ex: nvim --headless)
  end

  local cmdline_show, cmdline_hide = ui.cmd.cmdline_show, ui.cmd.cmdline_hide
  ui.cmd.cmdline_show = function(content, pos, firstc, prompt, ...)
    cmdline_show(content, pos, firstc, prompt, ...)
    pcall(float_cmdline, ui, firstc, prompt)
  end
  ui.cmd.cmdline_hide = function(...)
    pcall(restore_cmdline, ui)
    return cmdline_hide(...)
  end

  local msg_show = ui.msg.msg_show
  ui.msg.msg_show = function(kind, content, ...)
    pcall(route_message, kind, content)
    if error_kinds[kind] or kind == "wmsg" then
      return -- já mostrado como notificação
    end
    return msg_show(kind, content, ...)
  end
end

return M
