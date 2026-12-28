------------------------------------------------------------------
-- Pedidos prontos para o Claude Code (claudecode.nvim).
-- Monta o texto com a referência @arquivo#Lx-y do trecho atual e envia ao
-- terminal do Claude (abre e espera conectar se ainda não estiver rodando).
------------------------------------------------------------------
local M = {}
local ui = require("custom.base.avisos_e_perguntas")
local notify = ui.notifier("Claude")

--- Linhas selecionadas (visual) ou nil; sai do modo visual
local function selection()
  local mode = vim.fn.mode()
  if not mode:match("^[vV\22]") then
    return nil
  end
  local a, b = vim.fn.line("v"), vim.fn.line(".")
  vim.cmd("normal! \27")
  return { math.min(a, b), math.max(a, b) }
end

--- @arquivo#L1-9 · com espaço no caminho: @"arquivo#L1-9" (senão a referência acaba no espaço)
local function ref(range)
  local file = vim.api.nvim_buf_get_name(0)
  local target = range and ("%s#L%d-%d"):format(file, range[1], range[2]) or file
  return target:find("%s") and ('@"%s"'):format(target) or ("@" .. target)
end
M._ref = ref -- para testes

--- O Claude lê o arquivo do disco, não o que está na tela. Mudança não salva: pergunta
--- (nunca salva sozinho). Chama cb() quando pode enviar
local function when_on_disk(cb)
  local buf = vim.api.nvim_get_current_buf()
  local file = vim.api.nvim_buf_get_name(buf)
  if file == "" or vim.bo[buf].buftype ~= "" then
    return notify("Salve o arquivo com um nome primeiro (:w nome.ext): o Claude lê do disco", vim.log.levels.WARN)
  end
  local on_disk = vim.uv.fs_stat(file) ~= nil
  if on_disk and not vim.bo[buf].modified then
    return cb()
  end
  local options = { { "Salvar e enviar", save = true } }
  if on_disk then
    options[2] = { "Enviar como está no disco (sem as mudanças da tela)" }
  end
  ui.select(
    options,
    ("%s tem mudanças não salvas: o Claude lê o do disco"):format(vim.fs.basename(file)),
    function(o)
      return o[1]
    end,
    function(o)
      if o.save then
        local ok, err = pcall(vim.api.nvim_buf_call, buf, function()
          vim.cmd("write")
        end)
        if not ok then
          return notify("Não consegui salvar, nada foi enviado: " .. tostring(err), vim.log.levels.ERROR)
        end
      end
      cb()
    end
  )
end

function M.send(text)
  require("claudecode")
  local term = require("claudecode.terminal")
  if term.get_active_terminal_bufnr() then
    term.send_to_terminal(text, { submit = true, focus = true })
    return
  end
  vim.cmd("ClaudeCode")
  local timer, tries = assert(vim.uv.new_timer()), 0
  timer:start(
    500,
    500,
    vim.schedule_wrap(function()
      tries = tries + 1
      if timer:is_closing() then
        return
      end
      local connected = require("claudecode").is_claude_connected()
      if connected or tries > 40 then
        timer:stop()
        timer:close()
        if not connected then
          return notify(
            "O Claude não conectou em 20 s: o pedido NÃO foi enviado. Veja o terminal dele (login?) e peça de novo",
            vim.log.levels.WARN
          )
        end
        -- espera o prompt do Claude aparecer antes de colar
        vim.defer_fn(function()
          term.send_to_terminal(text, { submit = true, focus = true })
        end, 1000)
      end
    end)
  )
end

local prompts = {
  explain = "Explique em português, passo a passo, o que este código faz: %s",
  review = "Revise este código (bugs, casos de borda, desempenho, legibilidade) e liste as melhorias antes de aplicar qualquer mudança: %s",
  tests = "Escreva testes para %s usando o framework de testes que o projeto já usa (ou o padrão da linguagem).",
  doc = "Adicione comentários de documentação (no estilo da linguagem) em %s, sem mudar a lógica.",
}

--- Pedido pronto (explain/review/tests/doc) sobre a seleção ou o arquivo
function M.ask(kind)
  local r = ref(selection())
  when_on_disk(function()
    M.send(prompts[kind]:format(r))
  end)
end

--- Corrigir os diagnósticos da seleção / da linha atual (ou do arquivo, se a linha não tiver)
function M.fix()
  local range = selection() or { vim.fn.line("."), vim.fn.line(".") }
  local function collect(r)
    local out = {}
    for _, d in ipairs(vim.diagnostic.get(0)) do
      if not r or (d.lnum + 1 >= r[1] and d.lnum + 1 <= r[2]) then
        out[#out + 1] = ("- linha %d: %s"):format(d.lnum + 1, d.message:gsub("\n", " "))
      end
    end
    return out
  end
  local diags = collect(range)
  if #diags == 0 then
    diags, range = collect(nil), nil
  end
  if #diags == 0 then
    vim.notify("Nenhum diagnóstico para corrigir", vim.log.levels.INFO, { title = "Claude" })
    return
  end
  local r = ref(range)
  when_on_disk(function()
    M.send(("Corrija estes problemas em %s:\n%s"):format(r, table.concat(diags, "\n")))
  end)
end

--- Pergunta livre sobre a seleção / o arquivo
function M.prompt()
  local r = ref(selection())
  when_on_disk(function()
    local name = vim.fs.basename((r:gsub('^@"?', ""):gsub('"$', "")))
    Snacks.input({ prompt = "Pedir ao Claude (sobre " .. name .. ")" }, function(text)
      if text and text ~= "" then
        M.send(text .. "\n\n" .. r)
      end
    end)
  end)
end

return M
