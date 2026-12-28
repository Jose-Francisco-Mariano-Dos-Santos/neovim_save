-- A config inteira, com os plugins de verdade: abre um arquivo e confere tema,
-- LSP, painéis e módulos. Roda DENTRO da config (não entra no tests/run.lua):
--
--   nvim --headless "+Lazy! restore" +qa
--   nvim --headless -i NONE init.lua "+luafile tests/config_completa.lua"
--
-- Sai com código 1 se algo falhar. O CI roda no Linux, no macOS e no Windows.
local fails, total = {}, 0
local function ok(cond, name, detail)
  total = total + 1
  io.stdout:write(
    (cond and "  ok    " or "  FALHA ") .. name .. ((cond or detail == nil) and "" or ": " .. tostring(detail)) .. "\n"
  )
  if not cond then
    fails[#fails + 1] = name
  end
end

vim.o.more = false -- sem isto uma mensagem longa espera uma tecla que não vem

local function run()
  local plugins = require("lazy.core.config").plugins
  local broken = {}
  for name, p in pairs(plugins) do
    if not p._.installed then
      broken[#broken + 1] = name
    end
  end
  ok(#broken == 0, "todos os plugins instalados", table.concat(broken, " "))
  ok(tostring(vim.g.colors_name):find("tokyonight", 1, true) == 1, "tema aplicado", vim.g.colors_name)

  local late = {}
  for _, name in ipairs({ "nvim-lspconfig", "gitsigns.nvim", "nvim-lint", "mason.nvim" }) do
    if not (plugins[name] and plugins[name]._.loaded) then
      late[#late + 1] = name
    end
  end
  ok(#late == 0, "LSP, git, lint e Mason carregam depois de o arquivo aparecer", table.concat(late, " "))
  local fmt = require("conform").formatters_by_ft
  ok(
    (fmt.go or {})[2] == "gofumpt" and (fmt.python or {})[1] == "ruff_format",
    "a tabela de ferramentas chega ao conform"
  )
  ok(vim.lsp.config.ty and not vim.lsp.is_enabled("basedpyright"), "e ao LSP: reservas desligadas")
  local java = plugins["nvim-jdtls"]
  if java then -- só existe onde há Java
    ok(vim.tbl_contains(java.dependencies or {}, "mason.nvim"), "Java: o Mason carrega antes de procurar o jdtls")
  end
  local function ft(name)
    return vim.filetype.match({ filename = "/x/" .. name })
  end
  ok(
    ft("compose.yaml") == "yaml.docker-compose"
      and ft("docker-compose.yml") == "yaml.docker-compose"
      and ft("compose.dev.yml") == "yaml.docker-compose"
      and ft("meu-compose-antigo.yaml") == "yaml",
    "arquivos do Compose reconhecidos (servidor próprio)"
  )
  -- num computador limpo o Mason ainda está baixando o servidor: confere a configuração
  ok(((vim.lsp.config.lua_ls or {}).settings or {}).Lua ~= nil, "servidor de Lua configurado")

  -- Carrega os plugins PRÓPRIOS (lua/plugins/*) para pegar erro de spec/opts.
  -- Não força os de linguagem/dap: num PC frio eles mandam o Mason instalar e
  -- travam esperando o download (o teste verificava isso e pendurava no CI).
  local skip =
    { ["nvim-dap"] = true, ["mason.nvim"] = true, ["mason-lspconfig.nvim"] = true, ["nvim-lspconfig"] = true }
  for name, p in pairs(plugins) do
    if not skip[name] and not p._.loaded and (p.dir or ""):find("/lazy/", 1, true) then
      local kind = (p._.module or ""):find("^plugins") -- veio de lua/plugins/
      if kind then
        local good, err = pcall(require("lazy").load, { plugins = { name } })
        if not good then
          ok(false, "carrega " .. name, err)
        end
      end
    end
  end
  ok(true, "os plugins próprios carregam sem erro")

  for _, lhs in ipairs({ " ip", " ix", " is", " it", " uB", " r", "<M-1>" }) do
    ok(
      vim.fn.maparg(lhs, "n") ~= "" or vim.fn.maparg(lhs, "n", false, true).callback ~= nil,
      "atalho" .. lhs:gsub(" ", " <leader>")
    )
  end

  local I = require("custom.interface.paineis_ide")
  for _, name in ipairs({ "project", "problems", "terminal", "run" }) do
    local good, err = pcall(I[name])
    vim.wait(400)
    ok(good, "painel abre: " .. name, err)
    vim.cmd("stopinsert")
    pcall(vim.cmd, "silent! only")
  end

  -- erros que os plugins só avisam. Fora: Mason e tree-sitter (sem rede/compilador, ou
  -- ainda baixando ao forçar todos os plugins de uma vez)
  local errors = {}
  for _, n in ipairs(Snacks.notifier.get_history()) do
    local text = (n.title or "") .. " " .. n.msg
    if n.level == "error" and not text:lower():find("mason") and not text:lower():find("tree%-?sitter") then
      errors[#errors + 1] = text:sub(1, 400)
    end
  end
  ok(#errors == 0, "nenhum aviso de erro", table.concat(errors, " | "))
end

vim.defer_fn(function()
  local good, err = xpcall(run, debug.traceback)
  ok(good, "rodou até o fim", err)
  io.stdout:write(("\n%d ok, %d falha(s)\n"):format(total - #fails, #fails))
  vim.cmd(#fails == 0 and "qa!" or "cquit 1")
end, 4000)
