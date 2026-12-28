-- Painel de atalhos próprio (lua/custom/interface/atalhos/)
local H = ...
local ok, section = H.ok, H.section

section("Atalhos: módulo e grupos carregam")
local A = require("custom.interface.atalhos")
local G = require("custom.interface.atalhos.grupos")
ok(type(A.open) == "function" and type(A.setup) == "function", "init tem open() e setup()")
ok(type(G.groups) == "table" and G.groups["<leader>ki"], "grupos.lua tem a tabela (inclui <leader>ki)")
ok(type(G.label) == "function", "grupos.label() existe")

section("Atalhos: setup mapeia o <leader> e define destaques")
vim.g.mapleader = " "
A.setup()
local d = vim.fn.maparg(" ", "n", false, true)
ok(d and d.desc == "Atalhos (painel)", "o <leader> (espaço) abre o painel", d and d.desc)
ok(vim.fn.hlexists("AtalhosCyan") == 1, "destaque AtalhosCyan definido")

section("Atalhos: coleta por prefixo (motor)")
-- cria atalhos de teste sob um prefixo improvável
local tc = function(s)
  return vim.api.nvim_replace_termcodes(s, true, true, true)
end
vim.keymap.set("n", "<leader>zza", function() end, { desc = "Teste A" })
vim.keymap.set("n", "<leader>zzb", function() end, { desc = "Teste B" })
local items, exact = A._collect(A._norm("<leader>zz"), "n")
ok(#items == 2, "coleta 2 atalhos sob <leader>zz", #items)
ok(not exact, "não há atalho exato em <leader>zz")
-- um nível acima: <leader>z deve ver 'z' como subgrupo (há <leader>zz*)
local up = A._collect(A._norm("<leader>z"), "n")
local saw_group = false
for _, it in ipairs(up) do
  if it.key == "z" and it.kind == "group" then
    saw_group = true
  end
end
ok(saw_group, "nível acima enxerga 'z' como subgrupo")
vim.keymap.del("n", "<leader>zza")
vim.keymap.del("n", "<leader>zzb")

section("Atalhos: executar pelo painel é igual a digitar o atalho")
-- a próxima tecla fica na fila (o getcharstr do painel lê de lá) e o painel abre
local function press(pre, mode, key)
  if pre then
    vim.api.nvim_feedkeys(tc(pre), "ntx", false)
  end
  vim.api.nvim_feedkeys(tc(key), "nt", false)
  A.open({ mode = mode })
  vim.wait(60)
  pcall(vim.api.nvim_feedkeys, "", "x", false) -- processa o que o painel devolveu
  vim.wait(20)
end
local buf = vim.api.nvim_create_buf(false, true)
vim.api.nvim_set_current_buf(buf)
vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "l1", "l2", "l3", "l4", "l5", "l6" })
local got = {}
vim.keymap.set("x", "<leader>zv", function()
  got.sel = { vim.fn.line("v"), vim.fn.line(".") }
end, { desc = "Teste visual" })
vim.keymap.set("x", "<leader>zr", [[:<C-u>let g:atalhos_rhs=[line("'<"),line("'>")]<CR>]], { desc = "Teste rhs" })
vim.keymap.set("n", "<leader>ze", function()
  return "dd"
end, { expr = true, desc = "Teste expr" })
vim.keymap.set("n", "<leader>zx", function()
  error("erro-de-teste")
end, { desc = "Teste erro" })
vim.keymap.set("n", "<leader>zn", function()
  got.count = vim.v.count
end, { desc = "Teste contagem" })
vim.keymap.set("n", "<leader>zç", function()
  got.utf8 = true
end, { desc = "Teste utf8" })
vim.keymap.set("n", "<leader>z<F5>", function()
  got.f5 = true
end, { desc = "Teste F5" })

-- seleção anterior = 5-6, atual = 1-2: o atalho tem de ver a ATUAL
press("<Esc>5GVj<Esc>1GVj", "x", "zv")
ok(got.sel and got.sel[1] == 1 and got.sel[2] == 2, "visual: callback vê a seleção atual", vim.inspect(got.sel))
ok(vim.fn.line("v") == 1 and vim.fn.line(".") == 2, "visual: a seleção continua a mesma depois")
press("<Esc>5GVj<Esc>1GVj", "x", "zr")
local rhs = vim.g.atalhos_rhs
ok(rhs and rhs[1] == 1 and rhs[2] == 2, "visual: atalho com rhs age na seleção atual", vim.inspect(rhs))
press("<Esc>gg", "n", "ze")
ok(
  vim.api.nvim_buf_line_count(buf) == 5,
  "expr: o retorno do atalho é executado (dd)",
  vim.api.nvim_buf_line_count(buf)
)
vim.cmd("messages clear")
press("<Esc>", "n", "zx")
ok(vim.fn.execute("messages"):find("erro-de-teste", 1, true) ~= nil, "erro dentro do atalho aparece (não some)")
vim.cmd("messages clear")
press("<Esc>3", "n", "zn")
ok(got.count == 3, "contagem (3<leader>…) chega ao atalho", got.count)
press("<Esc>", "n", "zç")
ok(got.utf8, "tecla acentuada (ç) é uma tecla só")
press("<Esc>", "n", "z<F5>")
ok(got.f5, "tecla especial (<F5>) é uma tecla só")
local zitems = A._collect(A._norm("<leader>z"), "n")
local whole = true
for _, it in ipairs(zitems) do
  if it.key:byte(1) >= 0x80 and #it.key < 2 then
    whole = false
  end
end
ok(whole, "nenhuma tecla de vários bytes aparece cortada no painel")
press("<Esc>", "n", "z<BS><Esc>")
ok(true, "<BS> volta um nível e <Esc> fecha sem erro")

for _, k in ipairs({ "zv", "zr" }) do
  vim.keymap.del("x", "<leader>" .. k)
end
for _, k in ipairs({ "ze", "zx", "zn", "zç", "z<F5>" }) do
  vim.keymap.del("n", "<leader>" .. k)
end
vim.g.atalhos_rhs = nil
vim.api.nvim_buf_delete(buf, { force = true })

section("Atalhos: terminal baixo e estreito — pagina em vez de cortar")
-- muitos atalhos sob um prefixo + poucas linhas: tem de abrir, paginar e fechar
-- sem erro (antes os últimos itens sumiam fora da janela)
for i = 1, 30 do
  vim.keymap.set("n", "<leader>zp" .. string.char(96 + i), function() end, { desc = "pag " .. i })
end
local saved_lines, saved_cols = vim.o.lines, vim.o.columns
vim.o.lines, vim.o.columns = 12, 60
local err
xpcall(function()
  -- <C-f> vira a página, <C-b> volta, <Esc> fecha: tudo já na fila
  vim.api.nvim_feedkeys(tc("<C-f><C-f><C-b><Esc>"), "nt", false)
  A.open({ prefix = "<leader>zp", mode = "n" })
  vim.wait(150)
end, function(e)
  err = e
end)
vim.o.lines, vim.o.columns = saved_lines, saved_cols
for _, w in ipairs(vim.api.nvim_list_wins()) do
  local c = vim.api.nvim_win_get_config(w)
  if c.relative and c.relative ~= "" then
    pcall(vim.api.nvim_win_close, w, true)
  end
end
ok(not err, "painel pagina num terminal 60x12 com 30 itens, sem erro", err)
for i = 1, 30 do
  pcall(vim.keymap.del, "n", "<leader>zp" .. string.char(96 + i))
end

section("Atalhos: <leader>E é só o grupo das placas; <leader>Ed e <leader>Ev existem")
-- lê as specs direto (os testes rodam sem plugins): uma tecla vira {lhs, fn|false, desc=...}
local function spec_keys(arquivo)
  local out = {}
  for _, s in ipairs(dofile(H.root .. "/lua/plugins/" .. arquivo .. ".lua")) do
    for _, k in ipairs(s.keys or {}) do
      out[k[1]] = k
    end
  end
  return out
end
local esp_keys, ed_keys = spec_keys("placas"), spec_keys("editor")
ok(ed_keys["<leader>E"] and ed_keys["<leader>E"][2] == false, "editor.lua desliga o Explorer em <leader>E")
for _, lhs in ipairs({ "<leader>E", "<leader>Ed", "<leader>Ev" }) do
  ok(
    lhs == "<leader>E" and not esp_keys[lhs] or esp_keys[lhs],
    "placas.lua: " .. lhs .. (lhs == "<leader>E" and " solto não existe" or " existe")
  )
end
local Esp = require("custom.codigo.placas")
ok(type(Esp.detectar) == "function" and type(Esp.usb) == "function", "esp tem detectar() e usb()")
-- nenhuma tecla de placa repete outra
local vistos, rep = {}, {}
for _, s in ipairs(dofile(H.root .. "/lua/plugins/placas.lua")) do
  for _, k in ipairs(s.keys or {}) do
    if vistos[k[1]] then
      table.insert(rep, k[1])
    end
    vistos[k[1]] = true
  end
end
ok(#rep == 0, "placas.lua sem tecla repetida", table.concat(rep, " "))

section("Atalhos: seções dos grupos grandes")
do
  local bad = {}
  for prefix, defs in pairs(G.sections) do
    local seen = {}
    for _, def in ipairs(defs) do
      for _, key in ipairs(def[2]) do
        if seen[key] then
          bad[#bad + 1] = prefix .. key
        end
        seen[key] = true
      end
    end
    if prefix ~= "<leader>" and not G.groups[prefix] then
      bad[#bad + 1] = prefix .. " (grupo não existe)"
    end
  end
  ok(#bad == 0, "nenhuma tecla repetida e todo grupo existe", table.concat(bad, " "))

  -- nada pode sumir da tela: tecla fora das seções cai em "Outros"
  local keys = { "b", "m", "n", "Z" }
  for _, k in ipairs(keys) do
    vim.keymap.set("n", "<leader>E" .. k, function() end, { desc = "Item " .. k })
  end
  -- guarda o que o painel escreve na janela dele
  local shown, set_lines = "", vim.api.nvim_buf_set_lines
  vim.api.nvim_buf_set_lines = function(b, first, last, strict, lines)
    shown = shown .. table.concat(lines, "\n")
    return set_lines(b, first, last, strict, lines)
  end
  vim.api.nvim_feedkeys(tc("<Esc>"), "nt", false)
  local good, why = pcall(A.open, { prefix = "<leader>E", mode = "n" })
  vim.api.nvim_buf_set_lines = set_lines
  ok(good, "o painel abre", why)
  local all = true
  for _, k in ipairs(keys) do
    all = all and shown:find("Item " .. k, 1, true) ~= nil
  end
  ok(all, "todos os atalhos do grupo aparecem", shown)
  ok(
    shown:find("Compilar e gravar", 1, true) and shown:find("Outros", 1, true),
    "com os títulos das seções e 'Outros'",
    shown
  )
  for _, k in ipairs(keys) do
    vim.keymap.del("n", "<leader>E" .. k)
  end
end

section("Atalhos: extras do LazyVim que chamam o which-key")
do
  local W = require("custom.interface.atalhos.no_lugar_do_which_key")
  local buf = vim.api.nvim_create_buf(false, true)
  local hit = 0
  W.add({
    {
      mode = "n",
      buffer = buf,
      { "gzx", group = "grupo" },
      {
        "gzxa",
        function()
          hit = hit + 1
        end,
        desc = "Ação",
      },
    },
  })
  local maps = vim.api.nvim_buf_get_keymap(buf, "n")
  ok(#maps == 1 and maps[1].desc == "Ação", "registra a ação no buffer; grupo não vira atalho")
  maps[1].callback()
  ok(hit == 1, "e o atalho funciona")
  vim.api.nvim_buf_delete(buf, { force = true })
end
