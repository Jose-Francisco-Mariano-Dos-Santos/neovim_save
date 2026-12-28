------------------------------------------------------------------
-- PAINÉIS DE IDE: as janelas de ferramenta com a posição e as teclas do
-- JetBrains, usando o que a config já tem. A mesma tecla abre e fecha.
--
--   Alt+1    <leader>ip   projeto (esquerda)     Alt+7    <leader>is   estrutura (direita)
--   Alt+4    <leader>ir   executar               Alt+9    <leader>ig   git (lazygit)
--   Alt+5    <leader>id   depurar                Alt+F12  <leader>it   terminal (embaixo)
--   Alt+6    <leader>ix   problemas (embaixo)
--
-- As duas formas existem porque alguns terminais (o do XFCE, por exemplo) usam
-- Alt+número para trocar de aba, e a tecla nem chega ao Neovim.
------------------------------------------------------------------
local M = {}

--- abre a busca `source` do snacks num lado da tela; se já estiver aberta, fecha
local function toggle_picker(source, opts)
  local open = Snacks.picker.get({ source = source })[1]
  if open then
    return open:close()
  end
  Snacks.picker.pick(source, opts)
end

function M.project()
  toggle_picker("explorer")
end

function M.problems()
  toggle_picker("diagnostics", {
    title = "Problemas",
    show_empty = true,
    focus = "list",
    auto_close = false,
    jump = { close = false },
    layout = { preset = "ivy_split", preview = false, layout = { height = 0.28 } },
  })
end

function M.structure()
  if #vim.lsp.get_clients({ bufnr = 0, method = "textDocument/documentSymbol" }) == 0 then
    local open = Snacks.picker.get({ source = "lsp_symbols" })[1]
    if not open then
      vim.notify(
        "Este arquivo não tem servidor de linguagem (LSP) ativo.",
        vim.log.levels.WARN,
        { title = "Estrutura" }
      )
      return
    end
  end
  toggle_picker("lsp_symbols", {
    title = "Estrutura",
    focus = "list",
    auto_close = false,
    jump = { close = false },
    layout = { preset = "right", preview = false },
  })
end

function M.run()
  require("custom.codigo.painel_do_projeto").open()
end

function M.debug()
  require("dapui").toggle()
end

function M.git()
  Snacks.lazygit()
end

function M.terminal()
  Snacks.terminal.toggle(nil, { win = { position = "bottom", height = 0.28 } })
end

--- { função, tecla do JetBrains, tecla em <leader>i, descrição }
M.list = {
  { "project", "<A-1>", "p", "Projeto (arquivos)" },
  { "run", "<A-4>", "r", "Executar" },
  { "debug", "<A-5>", "d", "Depurar" },
  { "problems", "<A-6>", "x", "Problemas" },
  { "structure", "<A-7>", "s", "Estrutura do Arquivo" },
  { "git", "<A-9>", "g", "Git (lazygit)" },
  { "terminal", "<A-F12>", "t", "Terminal" },
}

--- atalhos no formato do lazy.nvim (lua/plugins/aparencia.lua)
function M.keys()
  local out = {}
  for _, e in ipairs(M.list) do
    local fn, alt, key, desc = unpack(e)
    local function call()
      require("custom.interface.paineis_ide")[fn]()
    end
    out[#out + 1] = { "<leader>i" .. key, call, desc = desc }
    out[#out + 1] = { alt, call, desc = "Painel: " .. desc, mode = fn == "terminal" and { "n", "t" } or "n" }
  end
  return out
end

return M
