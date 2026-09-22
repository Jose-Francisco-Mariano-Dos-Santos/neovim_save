------------------------------------------------------------------
-- Setup antecipado (chamado de lua/config/options.lua, antes dos plugins).
--
-- Fica aqui, e não em `init = function()` de specs, porque o lazy.nvim NÃO
-- mescla `init`: o último spec de um plugin substitui os anteriores.
-- Tudo aqui é barato: só registra comandos/autocmds; os módulos pesados
-- são carregados (require) apenas quando usados.
------------------------------------------------------------------
local api = vim.api

---------------------------------------------------------------
-- Busca: contador [atual/total] flutuando em cima do resultado
-- (lua/custom/searchcount.lua)
---------------------------------------------------------------
require("custom.searchcount").setup()

---------------------------------------------------------------
-- Tree-sitter: queries de injeção enxutas (ts/*.scm)
-- Compilar as originais custa ~180ms no C++ e ~300ms em JS/TS/TSX.
-- Para restaurar as originais: apague este bloco.
---------------------------------------------------------------
do
  local ts_dir = vim.fn.stdpath("config") .. "/ts/"
  local function read(path)
    local f = path and io.open(path, "r")
    if not f then
      return nil
    end
    local s = f:read("*a")
    f:close()
    return s
  end

  -- lang -> arquivos concatenados (sem "/" = arquivo em ts/; com "/" = query do runtime)
  local overrides = {
    cpp = { "cpp_injections.scm" },
    typescript = { "ecma_injections.scm" },
    javascript = { "ecma_injections.scm", "queries/jsx/injections.scm" },
    tsx = { "ecma_injections.scm", "queries/jsx/injections.scm" },
  }

  -- Registrado antes do autocmd do nvim-treesitter, então roda primeiro.
  api.nvim_create_autocmd("FileType", {
    group = api.nvim_create_augroup("custom_ts_queries", { clear = true }),
    pattern = { "cpp", "javascript", "javascriptreact", "typescript", "typescriptreact" },
    callback = function(ev)
      local lang = vim.treesitter.language.get_lang(ev.match)
      local files = lang and overrides[lang]
      if not files then
        return
      end
      overrides[lang] = nil
      local parts = {}
      for _, file in ipairs(files) do
        local text = file:find("/") and read(api.nvim_get_runtime_file(file, false)[1]) or read(ts_dir .. file)
        if not text then
          return -- arquivo sumiu: mantém a query original
        end
        parts[#parts + 1] = text
      end
      vim.treesitter.query.set(lang, "injections", table.concat(parts, "\n"))
    end,
  })
end

---------------------------------------------------------------
-- Laravel: Blade
---------------------------------------------------------------
if vim.fn.executable("php") == 1 then
  vim.filetype.add({ pattern = { [".*%.blade%.php"] = "blade" } })
end

---------------------------------------------------------------
-- Comandos
---------------------------------------------------------------
local cmd = api.nvim_create_user_command
local function call(mod, fn)
  return function()
    require("custom." .. mod)[fn]()
  end
end

cmd("Template", call("templates", "new"), { desc = "Novo a partir de template" })
cmd("TemplateApply", call("templates", "apply"), { desc = "Aplicar template no buffer" })
cmd("TemplateExport", function(o)
  require("custom.templates").export(o.args ~= "" and vim.fn.fnamemodify(o.args, ":p") or nil)
end, { nargs = "?", complete = "dir", desc = "Exportar pastas/arquivos para template" })

cmd("SnippetNew", function(o)
  local snippets = require("custom.snippets")
  if o.range > 0 then
    snippets.new(api.nvim_buf_get_lines(0, o.line1 - 1, o.line2, false))
  else
    snippets.new()
  end
end, { range = true, desc = "Novo snippet (com range = seleção)" })
cmd("Snippets", call("snippets", "list"), { desc = "Listar snippets personalizados" })

cmd("DevCheck", call("devcheck", "open"), { desc = "Ferramentas instaladas / como instalar" })
cmd("Requests", call("requests", "open"), { desc = "Coleção de requisições HTTP" })
cmd("RequestsFromRoutes", call("requests", "generate"), { desc = "Gerar requisições das rotas" })

cmd("LiveServer", call("liveserver", "toggle"), { desc = "Live Server liga/desliga" })
cmd("LiveServerOpen", call("liveserver", "open"), { desc = "Abrir no navegador" })

cmd("Servers", function(o)
  require("custom.servers").open(o.args ~= "" and o.args or nil)
end, {
  nargs = "?",
  complete = function()
    return { "portas", "rede", "remoto", "checks", "tuneis", "servicos", "docker", "firewall", "monitor", "editar" }
  end,
  desc = "Portas, rede, servidores SSH, checagens, túneis, serviços",
})
