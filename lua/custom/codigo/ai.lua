------------------------------------------------------------------
-- Pedidos prontos para o Claude Code (claudecode.nvim).
-- Monta o texto com a referência @arquivo#Lx-y do trecho atual e envia ao
-- terminal do Claude (abre e espera conectar se ainda não estiver rodando).
------------------------------------------------------------------
local M = {}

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

local function ref(range)
  local file = vim.api.nvim_buf_get_name(0)
  if file == "" then
    return "(buffer sem arquivo)"
  end
  return range and ("@%s#L%d-%d"):format(file, range[1], range[2]) or ("@" .. file)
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
      if require("claudecode").is_claude_connected() or tries > 40 then
        timer:stop()
        timer:close()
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
  M.send(prompts[kind]:format(ref(selection())))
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
  M.send(("Corrija estes problemas em %s:\n%s"):format(ref(range), table.concat(diags, "\n")))
end

--- Pergunta livre sobre a seleção / o arquivo
function M.prompt()
  local r = ref(selection())
  Snacks.input({ prompt = "Pedir ao Claude (sobre " .. vim.fn.fnamemodify(r:sub(2), ":t") .. ")" }, function(text)
    if text and text ~= "" then
      M.send(text .. "\n\n" .. r)
    end
  end)
end

return M
