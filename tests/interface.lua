-- Interface: tabelas em comentários e links markdown (lua/custom/interface/{tabelas_markdown,links_markdown}.lua)
local H = ...
local ok, section, tmp = H.ok, H.section, H.tmp
local T = require("custom.interface.tabelas_markdown")
local L = require("custom.interface.links_markdown")

---------------------------------------------------------------
section("Tabelas em comentários (funções puras)")
ok(vim.deep_equal(T.cells("| a | b \\| c |"), { "a", "b \\| c" }), "barra escapada não divide a célula")
ok(vim.deep_equal(T.delimiter("|:--|--:|:-:|"), { "left", "right", "center" }), "alinhamento pela linha separadora")
ok(T.delimiter("| a | b |") == nil, "linha comum não é separadora")
ok(T.split("  // | a |") == "  // ", "prefixo de comentário //")
ok(T.split("let f = |x| x + 1;") == nil, "closure de Rust não vira tabela")
local yes = function()
  return true
end
local lines = {
  "-- | Tipo | Bytes |",
  "-- |---|---:|",
  "-- | int | 4 |",
  "local x = 1",
  "# | a | b |",
  "# | sem separador |",
}
local blocks = T.find(lines, yes)
ok(
  #blocks == 1 and blocks[1].first == 0 and blocks[1].last == 2,
  "acha só a tabela com separador",
  vim.inspect(blocks)
)
local lay = T.layout(blocks[1])
local function text(chunks)
  return table.concat(vim.tbl_map(function(c)
    return c[1]
  end, chunks))
end
ok(text(lay[1]) == "╭──────┬───────╮", "borda de cima", text(lay[1]))
ok(text(lay[4]) == "│ int  │     4 │", "colunas alinhadas (número à direita)", text(lay[4]))
ok(#T.find(lines, function()
  return false
end) == 0, "fora de comentário não desenha")

---------------------------------------------------------------
section("Links markdown")
ok(L.slug("Por que isso existe?") == "por-que-isso-existe", "âncora no padrão do GitHub")
ok(
  L.slug("Tipos e Memória `int` ##") == "tipos-e-memória-int",
  "acento fica, pontuação sai",
  L.slug("Tipos e Memória `int` ##")
)
local line = "Veja [aqui](#x) e [b](b.md#y) e https://example.com/a."
ok(L.at(line, 7) == "#x", "link sob o cursor")
ok(L.at(line, 21) == "b.md#y", "segundo link na mesma linha")
ok(L.at(line, 3) == nil, "fora de link")
ok(L.at(line, 40) == "https://example.com/a.", "URL solta", L.at(line, 40))
local p = L.parse("sub/b.md#L12", "/x/y")
ok(p.path == "/x/y/sub/b.md" and p.line == 12 and not p.anchor, "caminho relativo e #L12", vim.inspect(p))
ok(L.parse("https://a.b").url == "https://a.b", "URL vai para o navegador")
local md = { "# A", "```", "# não é título", "```", "## Dup", "## Dup" }
ok(L.heading(md, "dup-1") == 6, "título repetido ganha -1")
ok(L.heading(md, "não-é-título") == nil, "dentro de bloco de código não conta")

local dir = tmp .. "/links"
vim.fn.mkdir(dir, "p")
vim.fn.writefile({ "# B", "", "## Seção Dois", "fim" }, dir .. "/b.md")
vim.fn.writefile({ "[ir](b.md#seção-dois)" }, dir .. "/a.md")
vim.cmd.edit(dir .. "/a.md")
vim.api.nvim_win_set_cursor(0, { 1, 2 })
ok(L.under_cursor() and vim.fn.expand("%:t") == "b.md" and vim.fn.line(".") == 3, "segue para outro arquivo e título")
vim.cmd("%bwipeout!")

---------------------------------------------------------------
section("Guias e manual (docs/guias, docs/manual): links, índice e atalhos citados")
local G = require("custom.interface.guias")
local function read_lines(f)
  return vim.fn.filereadable(f) == 1 and vim.fn.readfile(f) or nil
end
-- a cola de atalhos do README e o código: um atalho citado num guia precisa estar em um deles
local known = table.concat(vim.fn.readfile(H.root .. "/README.md"), "\n")
for _, f in ipairs(vim.fn.glob(H.root .. "/lua/**/*.lua", false, true)) do
  known = known .. table.concat(vim.fn.readfile(f), "\n")
end
-- atalhos padrão do LazyVim e dos extras ligados (não estão no README desta config)
local LAZYVIM = {}
for key in
  ([[
    , fg fr sg sw sB sb sC sh sR sj sm su xq
    ghp ghs ghr ghS ghR ghb ghd gl gf gb gs gd gB gY
    cd uh uf dB dC dk dj dg de dr du dl da dP td tT tl tw to tO
    Rr Rn Rp Rt RS Ri Re Rc RC Rb Rq
  ]]):gmatch("%S+")
do
  LAZYVIM["<leader>" .. key] = true
end
for what, set in pairs({
  guias = { dir = G.dir, names = G.list() },
  manual = { dir = G.manual_dir, names = G.manual_list() },
}) do
  local names = set.names
  ok(
    #names >= 10 and names[1] == G.index,
    what .. ": páginas encontradas, o índice primeiro",
    table.concat(names, " ")
  )
  local index = table.concat(read_lines(set.dir .. "/" .. G.index), "\n")
  local broken, unknown, missing, uneven = {}, {}, {}, {}
  for _, name in ipairs(names) do
    local lines = read_lines(set.dir .. "/" .. name)
    local here = vim.fs.dirname(set.dir .. "/" .. name)
    local fence, columns = false, nil
    for n, l in ipairs(lines) do
      if l:match("^%s*```") then
        fence = not fence
      elseif not fence then
        for target in l:gmatch("%]%(([^%)%s]+)%)") do
          if not target:match("^%a+://") then
            local path, anchor = target:match("^([^#]*)#?(.*)$")
            local file = path == "" and (set.dir .. "/" .. name) or vim.fs.normalize(here .. "/" .. path)
            local tl = read_lines(file)
            if not tl or (anchor ~= "" and not L.heading(tl, anchor)) then
              broken[#broken + 1] = name .. " → " .. target
            end
          end
        end
        for key in l:gmatch("`(<leader>[%w,/]+)") do
          -- o README lista em sequência: `<leader>rr` `rb` `rt` `rT` (o resto vem sem o <leader>)
          local tail = key:gsub("^<leader>", "")
          if not known:find(key, 1, true) and not known:find("`" .. tail .. "`", 1, true) and not LAZYVIM[key] then
            unknown[#unknown + 1] = name .. ": " .. key
          end
        end
        -- tecla de função citada (`F5`) tem de estar mapeada em algum lugar
        for key in l:gmatch("`(F%d+)`") do
          if not known:find('"<' .. key .. '>"', 1, true) then
            unknown[#unknown + 1] = name .. ": " .. key
          end
        end
        -- um `|` sem barra dentro de uma célula parte a tabela: toda linha tem as colunas do cabeçalho
        local cells = l:match("^%s*|.*|%s*$") and #T.cells(vim.trim(l))
        if cells and columns and cells ~= columns then
          uneven[#uneven + 1] = name .. ":" .. n
        end
        columns = cells and (columns or cells) or nil
      end
    end
    if name ~= G.index and not index:find("(" .. name .. ")", 1, true) then
      missing[#missing + 1] = name
    end
  end
  ok(#broken == 0, what .. ": todo link aponta para arquivo e seção que existem", table.concat(broken, " | "))
  ok(#unknown == 0, what .. ": todo atalho citado existe no README ou no código", table.concat(unknown, " | "))
  ok(#missing == 0, what .. ": toda página está no índice", table.concat(missing, " "))
  ok(#uneven == 0, what .. ": toda linha de tabela tem as colunas do cabeçalho", table.concat(uneven, " "))
end
-- toda página do manual ensina e pede prática; o guia aponta para onde aprofundar
local no_practice, no_bridge = {}, {}
for _, name in ipairs(G.manual_list()) do
  if name ~= G.index and not vim.tbl_contains(read_lines(G.manual_dir .. "/" .. name), "## Pratique") then
    no_practice[#no_practice + 1] = name
  end
end
ok(#no_practice == 0, "manual: toda página tem a seção Pratique", table.concat(no_practice, " "))
local guides, idle = {}, {}
-- 09 já é uma lista de ideias para praticar; Red e Blue Team ainda vão ganhar as páginas do manual
local NO_EXERCISE = { [G.index] = true }
for _, prefix in ipairs({ "09", "19", "20" }) do
  NO_EXERCISE[prefix] = true
end
for _, name in ipairs(G.list()) do
  local text = table.concat(read_lines(G.dir .. "/" .. name), "\n")
  guides[#guides + 1] = text
  if not NO_EXERCISE[name] and not NO_EXERCISE[name:sub(1, 2)] and not text:find("\n## Pratique", 1, true) then
    idle[#idle + 1] = name
  end
end
ok(#idle == 0, "guias: todo guia tem a seção Pratique", table.concat(idle, " "))
guides = table.concat(guides, "\n")
for _, name in ipairs(G.manual_list()) do
  if not guides:find("../manual/" .. name, 1, true) then
    no_bridge[#no_bridge + 1] = name
  end
end
ok(#no_bridge == 0, "manual: toda página é apontada por algum guia", table.concat(no_bridge, " "))
G.manual()
ok(
  vim.fs.normalize(vim.api.nvim_buf_get_name(0)):find("docs/manual/" .. G.index, 1, true),
  ":Manual sem nome abre o índice do manual"
)
vim.cmd("tabclose")
G.manual("reverso/02-gdb-e-gef")
ok(vim.fs.basename(vim.api.nvim_buf_get_name(0)) == "02-gdb-e-gef.md", ":Manual abre a página pelo caminho")
vim.cmd("tabclose")
G.open()
ok(vim.fs.basename(vim.api.nvim_buf_get_name(0)) == G.index, ":Guias sem nome abre o índice")
vim.cmd("tabclose")

---------------------------------------------------------------
section("Tema JetBrains e painéis de IDE")
do
  local T = require("custom.interface.tema_jetbrains")
  local bad = {}
  for name, color in pairs(T.palette) do
    if not color:match("^#%x%x%x%x%x%x$") then
      bad[#bad + 1] = name
    end
  end
  ok(#bad == 0, "toda cor da paleta é #rrggbb", table.concat(bad, " "))
  ok(
    type(T.opts().transparent) == "boolean" and T.opts().styles.floats == "dark",
    "opções do tokyonight (flutuante sempre sólido)"
  )
  local line = T.lualine()
  ok(
    line.normal.c.bg == T.palette.panel and line.insert.a.fg ~= line.normal.a.fg,
    "barra de status: fundo do painel e cor por modo"
  )
  ok(T.bufferline().buffer_selected.underline, "aba ativa tem o traço embaixo")

  local P = require("custom.interface.paineis_ide")
  local keys, dup, missing_fn = {}, {}, {}
  for _, e in ipairs(P.list) do
    if type(P[e[1]]) ~= "function" then
      missing_fn[#missing_fn + 1] = e[1]
    end
  end
  for _, k in ipairs(P.keys()) do
    if keys[k[1]] then
      dup[#dup + 1] = k[1]
    end
    keys[k[1]] = true
  end
  ok(#missing_fn == 0, "todo painel da lista tem função", table.concat(missing_fn, " "))
  ok(
    #dup == 0 and keys["<A-1>"] and keys["<leader>ip"],
    "cada painel tem Alt+número e <leader>i",
    table.concat(dup, " ")
  )
end

section("Tabelas em comentários: só lê a árvore quando há linha separadora")
do
  local Tab = require("custom.interface.tabelas_markdown")
  local calls = 0
  local function check()
    calls = calls + 1
    return true
  end
  Tab.find({ "local a = b || c", "---@type string|nil", "-- a | b" }, check)
  ok(calls == 0, "'|' solto não dispara a conferência", calls)
  local found = Tab.find({ "-- | A | B |", "-- |---|:-:|", "-- | 1 | 2 |" }, check)
  ok(#found == 1 and calls > 0, "tabela de verdade continua sendo achada", #found)
end

section("Janela de lista: cor no sinal, régua na seção e ajuda das teclas")
do
  local L = require("custom.base.janela_de_lista")
  local v = L.view({
    title = "Teste",
    keys = { { "d", function() end, "remover" } },
    render = function(set)
      set({ "  SEÇÃO", "  ● no ar", "  texto todo", "  a  Agir" }, { [2] = "x" }, {
        { 0, "Title" },
        { 1, "DiagnosticOk" },
        { 2, "DiagnosticWarn" },
        { 3, "PainelAcoes", colunas = { 2 } },
      })
    end,
  })
  local ns = vim.api.nvim_get_namespaces().custom_lista
  local by = {}
  for _, m in ipairs(vim.api.nvim_buf_get_extmarks(v.buf, ns, 0, -1, { details = true })) do
    by[m[2]] = { col = m[3], d = m[4] }
  end
  ok(by[0] and by[0].d.virt_text, "seção ganha régua")
  ok(
    by[1] and by[1].col == 2 and by[1].d.end_col == 2 + #"●" and by[1].d.hl_group == "PainelOk",
    "só o sinal é colorido",
    vim.inspect(by[1])
  )
  ok(by[2] and by[2].d.line_hl_group == "PainelAviso", "sem sinal, a linha toda", vim.inspect(by[2]))
  ok(by[3] and by[3].d.hl_group == "PainelTecla", "tecla da ação em destaque")
  ok(vim.fn.maparg("?", "n", false, true).buffer == 1, "? lista as teclas")
  v.close()
end

section("Abertura rápida: o resto carrega depois do arquivo, uma vez só")
do
  local Q = require("custom.base.abertura_rapida")
  local n = 0
  local au = vim.api.nvim_create_autocmd("User", {
    pattern = Q.event,
    callback = function()
      n = n + 1
    end,
  })
  Q.setup()
  local f = H.tmp .. "/abertura.txt"
  vim.fn.writefile({ "x" }, f)
  vim.cmd.edit(vim.fn.fnameescape(f))
  local during = n
  vim.wait(200, function()
    return n > 0
  end)
  vim.cmd("edit!")
  vim.wait(50)
  ok(during == 0 or vim.v.vim_did_enter == 0, "não roda enquanto o arquivo está abrindo", during)
  ok(n <= 1, "dispara no máximo uma vez", n)
  vim.api.nvim_del_autocmd(au)

  local original, started = vim.treesitter.start, {}
  vim.treesitter.start = function(b, l)
    started[#started + 1] = l or vim.bo[b].filetype
  end
  Q.defer_heavy_colors()
  local b1, b2 = vim.api.nvim_create_buf(false, true), vim.api.nvim_create_buf(false, true)
  vim.treesitter.start(b1, "lua")
  ok(#started == 1, "linguagem leve: cor na hora", #started)
  vim.treesitter.start(b1, "cpp")
  vim.treesitter.start(b2, "cpp")
  vim.api.nvim_buf_delete(b2, { force = true })
  ok(#started == 1, "linguagem pesada: espera a tela", #started)
  if vim.v.vim_did_enter == 0 then
    vim.api.nvim_exec_autocmds("VimEnter", { modeline = false })
  end
  vim.wait(500, function()
    return #started > 1
  end)
  ok(#started == 2, "depois recebe a cor (buffer fechado no meio é ignorado)", #started)
  vim.treesitter.start(b1, "cpp")
  ok(#started == 3, "da segunda vez em diante, na hora", #started)
  vim.treesitter.start = original
  vim.api.nvim_buf_delete(b1, { force = true })

  local reads = 0
  package.loaded["mason-registry.sources.github"] = {
    get_all_package_specs = function()
      reads = reads + 1
      return { { name = "a" }, { name = "b" } }
    end,
  }
  Q.reuse_mason_list()
  local source = package.loaded["mason-registry.sources.github"]
  local self = { data_file = f }
  table.remove(source.get_all_package_specs(self))
  ok(#source.get_all_package_specs(self) == 2 and reads == 1, "catálogo do Mason lido uma vez", reads)
  vim.fn.writefile({ "catálogo novo" }, f)
  source.get_all_package_specs(self)
  ok(reads == 2, "e de novo quando o arquivo muda", reads)
  package.loaded["mason-registry.sources.github"] = nil
end

section("Janela de lista: ao atualizar, o cursor segue o item")
H.caso("cursor", function()
  local items = { { name = "b", age = 1 }, { name = "c", age = 1 } }
  local got
  local stage
  local v = require("custom.base.janela_de_lista").view({
    title = "Teste",
    keys = {
      {
        "d",
        function(it)
          got = it and it.name
        end,
        "x",
      },
    },
    render = function(set)
      local lines, by = { "título" }, {}
      if stage ~= "verificando" then
        for _, it in ipairs(items) do
          lines[#lines + 1] = it.name
          by[#lines] = it
        end
      end
      set(lines, by)
    end,
  })
  vim.api.nvim_win_set_cursor(v.win, { 3, 0 }) -- "c"
  items = { { name = "a", age = 2 }, { name = "b", age = 2 }, { name = "c", age = 2 } }
  v.refresh()
  vim.api.nvim_feedkeys("d", "x", false)
  ok(got == "c", "entrou um item acima: a tecla age no mesmo item", got)
  stage = "verificando"
  v.refresh()
  stage = nil
  v.refresh()
  ok(v.item() and v.item().name == "c", "tela que redesenha em duas etapas: volta para o item", vim.inspect(v.item()))
  items = { items[1], items[2], { name = "d" } }
  v.refresh()
  ok(vim.api.nvim_win_get_cursor(v.win)[1] == 4, "o item sumiu: fica na linha", vim.api.nvim_win_get_cursor(v.win)[1])
  v.close()
end)
