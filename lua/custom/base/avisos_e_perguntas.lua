------------------------------------------------------------------
-- UI: peças de tela usadas por vários módulos (avisos, perguntas, janela
-- flutuante). Sem plugins: com o snacks.nvim, vim.ui.input/select já ficam
-- iguais aos outros menus.
--
--   local ui = require("custom.base.avisos_e_perguntas")
--   local notify = ui.notifier("Servidores")   notify("texto"[, nível])
--   ui.input("Porta: ", "22", function(v) ... end)   (Esc = não chama)
--   ui.select(itens, "Escolha", formatar, function(item) ... end)
--   ui.ask_yes("Remover?", function() ... end[, padrão_não])
--   ui.marcar({ { texto = "uploads/", marcado = true } }, "Prompt", {}, function(itens) ... end)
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
---@param completion? string "file", "dir"... (Tab completa)
function M.input(prompt, default, cb, completion)
  vim.ui.input({ prompt = prompt, default = default, completion = completion }, function(v)
    if v ~= nil then
      cb(vim.trim(v))
    end
  end)
end

--- número de porta válido (min..65535) ou nil
function M.valid_port(text, min)
  local n = tonumber(vim.trim(tostring(text or "")):match("^%d+$"))
  return n and n >= (min or 1) and n <= 65535 and n or nil
end

--- pede uma porta; se vier errada ("abc", 70000, vazio), explica e pergunta de
--- novo com o que foi digitado. Esc cancela (não chama cb). cb(número)
---@param opts? {min?:integer, why?:string} why: o que é essa porta (entra no aviso)
function M.input_port(prompt, default, cb, opts)
  opts = opts or {}
  M.input_valid(prompt, default and tostring(default) or "", function(v)
    if M.valid_port(v, opts.min) then
      return true
    end
    return false,
      ("Porta inválida: “%s” — use um número de %d a 65535%s"):format(
        v,
        opts.min or 1,
        opts.why and (" (" .. opts.why .. ")") or ""
      )
  end, function(v)
    cb(M.valid_port(v, opts.min))
  end)
end

--- pede um texto que precisa passar em `check(texto) → ok, motivo`; se não
--- passar, avisa o motivo completo e pergunta de novo, com o que foi digitado
--- e o motivo curto no título ("✗ Porta inválida · Porta SSH:"), que continua
--- visível mesmo quando o aviso some ou fica atrás da caixa. Esc cancela.
---@param opts? {completion?:string}
function M.input_valid(prompt, default, check, cb, opts, _retry)
  M.input(_retry or prompt, default, function(v)
    local good, why = check(v)
    if good then
      return cb(v)
    end
    why = why or ("Valor inválido: “" .. v .. "”")
    vim.notify(why, vim.log.levels.WARN, { title = "Valor inválido" })
    local short = why:match("^([^:—]+)") or "inválido"
    M.input_valid(prompt, v, check, cb, opts, "✗ " .. vim.trim(short) .. " · " .. prompt)
  end, opts and opts.completion)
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

--- lista de marcar: cada item troca de estado ao ser escolhido, até "▶ Continuar"
--- (o primeiro da lista: Enter segue com o que já está marcado).
---@param items {texto:string, marcado:boolean}[] alterados no lugar
---@param opts? {sim?:string, nao?:string, cancelar?:fun()} palavras de cada estado; cancelar = Esc
function M.marcar(items, prompt, opts, cb)
  opts = opts or {}
  local sim, nao = opts.sim or "[x]", opts.nao or "[ ]"
  local largura = math.max(vim.fn.strdisplaywidth(sim), vim.fn.strdisplaywidth(nao))
  local function menu()
    local linhas = { { "▶ Continuar" } }
    for _, it in ipairs(items) do
      local estado = it.marcado and sim or nao
      estado = estado .. (" "):rep(largura - vim.fn.strdisplaywidth(estado))
      linhas[#linhas + 1] = { estado .. "  " .. it.texto, it }
    end
    vim.ui.select(linhas, {
      prompt = prompt,
      format_item = function(x)
        return x[1]
      end,
    }, function(x)
      if not x then
        return opts.cancelar and opts.cancelar()
      elseif not x[2] then
        return cb(items)
      end
      x[2].marcado = not x[2].marcado
      menu()
    end)
  end
  menu()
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
