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
-- PATH: programas instalados em ~/.local/bin, /usr/sbin, nvim-tools (Windows)...
-- mesmo quando o terminal/atalho que abriu o Neovim não tem essas pastas
-- (lua/custom/base/sistema_operacional.lua, extend_path)
---------------------------------------------------------------
require("custom.base.sistema_operacional").extend_path()

---------------------------------------------------------------
-- Busca: contador [atual/total] flutuando em cima do resultado
-- (lua/custom/interface/contador_de_busca.lua)
---------------------------------------------------------------
require("custom.interface.contador_de_busca").setup()

---------------------------------------------------------------
-- Tabelas markdown em comentários de código, desenhadas com bordas;
-- links markdown ([x](#secao), [x](outra.md#secao)) seguidos com <CR>/gf/gx
-- (lua/custom/interface/{tabelas_markdown,links_markdown}.lua)
---------------------------------------------------------------
require("custom.interface.tabelas_markdown").setup()
require("custom.interface.links_markdown").setup()

---------------------------------------------------------------
-- Tree-sitter: queries de injeção enxutas (treesitter/*.scm)
-- Compilar as originais custa ~180ms no C++ e ~300ms em JS/TS/TSX.
-- No C++ também enxuga os highlights (ver slim_cpp_highlights).
-- Para restaurar as originais: apague este bloco.
---------------------------------------------------------------
do
  local ts_dir = vim.fn.stdpath("config") .. "/treesitter/"
  local function read(path)
    local f = path and io.open(path, "r")
    if not f then
      return nil
    end
    local s = f:read("*a")
    f:close()
    return s
  end

  -- lang -> arquivos concatenados (sem "/" = arquivo em treesitter/; com "/" = query do runtime)
  local overrides = {
    cpp = { "cpp_injections.scm" },
    typescript = { "ecma_injections.scm" },
    javascript = { "ecma_injections.scm", "queries/jsx/injections.scm" },
    tsx = { "ecma_injections.scm", "queries/jsx/injections.scm" },
  }

  --- Highlights de C++ sem os padrões `a::b::c::f()` aninhados: são 9 padrões
  --- que custam ~280ms dos ~650ms da query. Esses nomes continuam coloridos
  --- pelo clangd (semantic tokens) assim que ele sobe.
  --- Para restaurar a query original: apague a chamada slim_cpp_highlights().
  local function slim_cpp_highlights()
    local text = {}
    for _, file in ipairs(vim.treesitter.query.get_files("cpp", "highlights")) do
      local s = read(file)
      if not s then
        return
      end
      text[#text + 1] = s:gsub("; inherits:[^\n]*\n", "")
    end
    -- um padrão por bloco: começa em "(" ou "[" na coluna 0
    local keep, cur = {}, {}
    local function flush()
      local chunk = table.concat(cur, "\n")
      if select(2, chunk:gsub("%(qualified_identifier", "")) < 2 then
        keep[#keep + 1] = chunk
      end
      cur = {}
    end
    for line in table.concat(text, "\n"):gmatch("[^\n]*") do
      if line:match("^[%(%[]") and #cur > 0 then
        flush()
      end
      cur[#cur + 1] = line
    end
    flush()
    pcall(vim.treesitter.query.set, "cpp", "highlights", table.concat(keep, "\n"))
  end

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
      if lang == "cpp" then
        slim_cpp_highlights()
      end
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
-- Tree-sitter: "existe a query X?" sem compilar a query.
-- O LazyVim compila indents/folds/textobjects só para saber se existem
-- (~500ms em C++, ~340ms em TSX), travando o editor logo após abrir o
-- arquivo. Aqui basta o arquivo existir; a compilação fica para o 1º uso
-- (]f, indentação, dobras). Para voltar ao original: apague este bloco.
---------------------------------------------------------------
do
  local ok, ts = pcall(function()
    return rawget(_G, "LazyVim") and LazyVim.treesitter
  end)
  if ok and type(ts) == "table" and ts.have_query and ts._queries then
    ts.have_query = function(lang, query)
      local key = lang .. ":" .. query
      if ts._queries[key] == nil then
        ts._queries[key] = #vim.treesitter.query.get_files(lang, query) > 0
      end
      return ts._queries[key]
    end
  end
end

---------------------------------------------------------------
-- Laravel: Blade
---------------------------------------------------------------
if vim.fn.executable("php") == 1 then
  vim.filetype.add({ pattern = { [".*%.blade%.php"] = "blade" } })
end
-- o Neovim chama de "yaml" e o servidor do Compose só atende este nome
vim.filetype.add({
  pattern = {
    [".*/compose%.ya?ml"] = "yaml.docker-compose",
    [".*/compose%.[%w_-]+%.ya?ml"] = "yaml.docker-compose",
    [".*/docker%-compose%.ya?ml"] = "yaml.docker-compose",
    [".*/docker%-compose%.[%w_-]+%.ya?ml"] = "yaml.docker-compose",
  },
})

---------------------------------------------------------------
-- Comandos
---------------------------------------------------------------
local cmd = api.nvim_create_user_command
local function call(mod, fn)
  return function()
    require(mod)[fn]()
  end
end

cmd("Template", call("custom.projetos.templates", "new"), { desc = "Novo a partir de template" })
cmd("TemplateApply", call("custom.projetos.templates", "apply"), { desc = "Aplicar template no buffer" })
cmd("TemplateExport", function(o)
  require("custom.projetos.templates").export(o.args ~= "" and vim.fn.fnamemodify(o.args, ":p") or nil)
end, { nargs = "?", complete = "dir", desc = "Exportar pastas/arquivos para template" })

cmd("SnippetNew", function(o)
  local snippets = require("custom.projetos.snippets")
  if o.range > 0 then
    snippets.new(api.nvim_buf_get_lines(0, o.line1 - 1, o.line2, false))
  else
    snippets.new()
  end
end, { range = true, desc = "Novo snippet (com range = seleção)" })
cmd("Snippets", call("custom.projetos.snippets", "list"), { desc = "Listar snippets personalizados" })

cmd("DevCheck", call("custom.manutencao.devcheck", "open"), { desc = "Ferramentas instaladas / como instalar" })
-- 1º arquivo de cada linguagem: instala o que falta dela, depois de ele aparecer
api.nvim_create_autocmd("FileType", {
  group = api.nvim_create_augroup("custom_ferramentas", { clear = true }),
  callback = function(ev)
    if #api.nvim_list_uis() == 0 and vim.v.vim_did_enter == 1 then
      return -- sem tela (scripts, CI): nada é baixado sem pedir
    end
    vim.defer_fn(function()
      if #api.nvim_list_uis() > 0 then
        require("custom.codigo.ferramentas_de_linguagem").on_open(ev.buf)
      end
    end, 1500)
  end,
})
cmd("Ferramentas", function(o)
  local F = require("custom.codigo.ferramentas_de_linguagem")
  if o.bang then
    F.install_now(o.args == "todas")
  else
    F.open()
  end
end, {
  bang = true,
  nargs = "?",
  complete = function()
    return { "todas" }
  end,
  desc = "LSP, formatador e linter de cada linguagem (! = instalar agora o que falta)",
})
cmd("Guias", function(o)
  require("custom.interface.guias").open(o.args)
end, {
  nargs = "?",
  complete = function()
    return require("custom.interface.guias").list()
  end,
  desc = "Guias: como fazer as coisas nesta config (<leader>Ug)",
})
cmd("Manual", function(o)
  require("custom.interface.guias").manual(o.args)
end, {
  nargs = "?",
  complete = function(typed)
    return vim.tbl_filter(function(name)
      return name:find(typed, 1, true) ~= nil
    end, require("custom.interface.guias").manual_list())
  end,
  desc = "Manual: o uso completo de cada ferramenta (<leader>Um)",
})
cmd(
  "Espaco",
  call("custom.manutencao.espaco_em_disco", "open"),
  { desc = "Espaço em disco: Mason, caches e Docker (remover/atualizar)" }
)
cmd(
  "Projeto",
  call("custom.codigo.painel_do_projeto", "open"),
  { desc = "Painel do projeto: executar/compilar (<leader>r)" }
)
cmd(
  "Reverso",
  function(o)
    require("custom.reverso").open(o.args)
  end,
  { nargs = "?", complete = "file", desc = "Engenharia reversa: desmontar, descompilar, hex, processos (<leader>B)" }
)
for name, team in pairs({
  RedTeam = { "red_team", "Red Team: ferramentas de pentest (<leader>H)" },
  BlueTeam = { "blue_team", "Blue Team: ferramentas de defesa (<leader>A)" },
}) do
  cmd(name, function(o)
    require("custom.arsenal").command(team[1], o.args)
  end, {
    nargs = "?",
    complete = function()
      return { "report" }
    end,
    desc = team[2] .. "; :" .. name .. " report = relatório",
  })
end
cmd("Aprender", function(o)
  require("custom.codigo.aprender").open(o.args)
end, {
  nargs = "?",
  complete = function()
    return vim.tbl_map(function(s)
      return s.title
    end, require("custom.codigo.aprender").subjects())
  end,
  desc = "Curso de um assunto do zero, com o Claude como professor (<leader>aL)",
})
cmd("Requests", call("custom.web.requisicoes_http", "open"), { desc = "Coleção de requisições HTTP" })
cmd("RequestsFromRoutes", call("custom.web.requisicoes_http", "generate"), { desc = "Gerar requisições das rotas" })

cmd("Esp", function(o)
  require("custom.codigo.placas").command(o)
end, {
  nargs = "*",
  complete = function(lead, line)
    local Esp = require("custom.codigo.placas")
    local words = vim.split(line, "%s+", { trimempty = true })
    local n = #words - (lead ~= "" and 1 or 0) -- palavras já completas (com o :Esp)
    local list = {}
    if n == 1 then
      list = Esp.subcommands
    elseif n == 2 and words[2] == "lib" then
      list = Esp.lib_actions
    elseif (n == 2 and words[2] == "placa") or (n == 3 and words[2] == "novo") then
      list = vim.tbl_map(function(b)
        return b[1]
      end, Esp.boards)
    end
    return vim.tbl_filter(function(v)
      return vim.startswith(v, lead)
    end, list)
  end,
  desc = "Placas (ESP32, Arduino…): novo, importar, build, upload, monitor, up, lib, placa, portas…",
})

cmd("LiveServer", call("custom.web.live_server", "toggle"), { desc = "Live Server liga/desliga" })
cmd("LiveServerOpen", call("custom.web.live_server", "open"), { desc = "Abrir no navegador" })
cmd("LiveServerRede", call("custom.web.live_server", "lan_toggle"), { desc = "Live Server na rede local" })

-- Vigia de segurança: 1 minuto depois de abrir, e a cada 15 min, avisa sobre
-- coisas abertas na rede há muito tempo e prazos vencidos (lua/custom/seguranca.lua)
vim.defer_fn(function()
  require("custom.servidores.seguranca.verificacao_automatica").watch()
end, 60000)

cmd("Servers", function(o)
  require("custom.servidores").open(o.args ~= "" and o.args or nil)
end, {
  nargs = "?",
  complete = function()
    return {
      "painel",
      "portas",
      "rede",
      "remoto",
      "checks",
      "tuneis",
      "servicos",
      "docker",
      "firewall",
      "preparar",
      "deploy",
      "stack",
      "vps",
      "monitor",
      "editar",
      "exportar",
      "importar",
      "ocultos",
      "seguranca",
      "compartilhar",
      "ssh-local",
      "chaves",
    }
  end,
  desc = "Portas, rede, servidores SSH, checagens, túneis, serviços",
})

-- Rede / independência de conexão (lua/custom/rede/): proxy, VPN, Tor,
-- hotspot, chisel, túneis, compartilhar e publicar de qualquer rede.
cmd("Rede", function(o)
  require("custom.rede").open(o.args ~= "" and o.args or nil)
end, {
  nargs = "?",
  complete = function()
    return vim.tbl_map(function(s)
      return s[1]
    end, require("custom.rede").sections)
  end,
  desc = "Saída, proxy, VPN, Tor, hotspot, chisel, publicar de qualquer rede",
})
