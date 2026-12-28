------------------------------------------------------------------
-- Contador de busca [atual/total] numa etiqueta flutuante logo acima
-- do resultado encontrado (em vez do canto da tela / fim da linha).
--
-- Aparece depois de /, ?, n, N, * e #; some ao mover o cursor, entrar
-- no modo inserção, trocar de janela ou limpar o destaque (<Esc>/:noh).
-- Acompanha a rolagem da tela (fica ancorado na posição do texto).
-- O contador do noice (virtualtext) é desligado em plugins/mensagens.lua.
------------------------------------------------------------------
local M = {}
local api = vim.api

local search_keys = { n = true, N = true, ["*"] = true, ["#"] = true }
local buf, win, pos ---@type integer?, integer?, integer[]?

function M.close()
  if win and api.nvim_win_is_valid(win) then
    api.nvim_win_close(win, true)
  end
  win, pos = nil, nil
end

function M.show()
  if vim.v.hlsearch == 0 then
    return M.close()
  end
  local cursor = api.nvim_win_get_cursor(0)
  -- Só mostra se o cursor está mesmo no início de um resultado
  -- (evita falsos positivos como "fn", "tN"...)
  -- timeout de 100ms: em arquivo gigante (log, JSON minificado) não trava
  local ok, match = pcall(vim.fn.searchpos, vim.fn.getreg("/"), "cnW", 0, 100)
  if not ok or match[1] ~= cursor[1] or match[2] ~= cursor[2] + 1 then
    return M.close()
  end
  local ok2, sc = pcall(vim.fn.searchcount, { maxcount = 9999, timeout = 100 })
  if not ok2 or not sc.total or sc.total == 0 then
    return M.close()
  end

  local total = sc.incomplete == 2 and (">" .. sc.maxcount) or tostring(sc.total)
  local current = sc.incomplete == 1 and "?" or tostring(sc.current)
  local text = (" %s/%s "):format(current, total)

  if not (buf and api.nvim_buf_is_valid(buf)) then
    buf = api.nvim_create_buf(false, true)
    vim.bo[buf].bufhidden = "hide"
  end
  api.nvim_buf_set_lines(buf, 0, -1, false, { text })

  local config = {
    relative = "win",
    win = api.nvim_get_current_win(),
    bufpos = { cursor[1] - 1, cursor[2] },
    -- em cima do texto; na 1ª linha visível vai para baixo
    row = vim.fn.winline() > 1 and -1 or 1,
    col = 0,
    width = api.nvim_strwidth(text),
    height = 1,
    style = "minimal",
    border = "none",
    focusable = false,
    zindex = 45,
  }
  if win and api.nvim_win_is_valid(win) then
    api.nvim_win_set_config(win, config)
  else
    config.noautocmd = true
    win = api.nvim_open_win(buf, false, config)
    vim.wo[win].winhighlight = "Normal:SearchCountFloat"
  end
  pos = cursor
end

--- Fecha se o cursor saiu do resultado ou o destaque foi limpo
local function check()
  if not win then
    return
  end
  local cursor = api.nvim_win_get_cursor(0)
  if vim.v.hlsearch == 0 or not pos or cursor[1] ~= pos[1] or cursor[2] ~= pos[2] then
    M.close()
  end
end

function M.setup()
  api.nvim_set_hl(0, "SearchCountFloat", { default = true, link = "CurSearch" })

  -- on_key não depende dos mapeamentos de n/N do LazyVim (que ficam intactos)
  vim.on_key(function(_, typed)
    if typed == nil or typed == "" then
      return
    end
    local mode = api.nvim_get_mode().mode
    if mode == "n" and search_keys[typed] then
      vim.schedule(M.show)
    elseif win then
      vim.schedule(check)
    end
  end, api.nvim_create_namespace("custom_searchcount"))

  local group = api.nvim_create_augroup("custom_searchcount", { clear = true })
  api.nvim_create_autocmd("CmdlineLeave", {
    group = group,
    pattern = { "/", "?" },
    callback = function()
      if not vim.v.event.abort then
        vim.schedule(M.show)
      end
    end,
  })
  api.nvim_create_autocmd({ "InsertEnter", "WinLeave", "BufLeave" }, { group = group, callback = M.close })
end

return M
