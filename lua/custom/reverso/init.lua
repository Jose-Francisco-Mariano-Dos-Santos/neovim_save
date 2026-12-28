------------------------------------------------------------------
-- REVERSO: painel de engenharia reversa (<leader>B, :Reverso [arquivo]).
-- Mostra o arquivo em análise (tipo, tamanho, proteções) e uma letra para
-- cada ação. Aqui só a tela; a lógica fica nos arquivos da pasta:
--
--   arquivo_analisado.lua     qual arquivo, de que tipo; rodar ferramenta e mostrar a saída
--   analise_estatica.lua      programa PARADO: resumo, proteções, seções, símbolos, strings, desmontagem
--   descompilar.lua           radare2, Ghidra, CFR/javap, pycdc/dis, jadx, wasm
--   editor_hex.lua            editor hexadecimal (xxd) e patchelf
--   programa_em_execucao.lua  programa RODANDO: gdb, strace, ltrace, valgrind, /proc, memória
--   laboratorio_linux.lua     laboratório Linux (container) para o que não existe neste sistema
--
-- As ações de "Parado" nunca executam o arquivo; as de "Rodando" que iniciam
-- o programa perguntam antes (programa_em_execucao.lua, confirm_exec).
-- Ferramentas: grupo "Engenharia reversa" do :DevCheck.
------------------------------------------------------------------
local M = {}
local uv = vim.uv
local Alvo = require("custom.reverso.arquivo_analisado")
local Estatico = require("custom.reverso.analise_estatica")
local Descompilar = require("custom.reverso.descompilar")
local Hex = require("custom.reverso.editor_hex")
local Processo = require("custom.reverso.programa_em_execucao")
local Lab = require("custom.reverso.laboratorio_linux")

M.width = 68

---@class ReversoCtx
---@field path string
---@field kind string
---@field size integer
---@field file? string saída do `file -b`
---@field prot? ReversoProt

--- Ações em duas partes; cada uma: { letra, rótulo, função(ctx) }
---@return {title:string, list:{[1]:string, [2]:string, [3]:fun(ctx:ReversoCtx)}[]}[]
function M.sections(ctx)
  local native = Alvo.native[ctx.kind]
  local parado = {
    { "o", "Trocar o arquivo…", function() Alvo.choose(function(p) M.open(p) end) end },
    { "i", "Resumo e proteções", function(c) Estatico.summary(c.path) end },
    { "c", "Descompilar…", function(c) Descompilar.decompile(c.path) end },
    { "s", "Strings (textos)", function(c) Estatico.strings(c.path) end },
    { "x", "Hexadecimal (editar)", function(c) Hex.open(c.path) end },
  }
  if native then
    vim.list_extend(parado, {
      { "d", "Desmontar função…", function(c) Estatico.disasm(c.path) end },
      { "D", "Desmontar tudo", function(c) Estatico.disasm_all(c.path) end },
      { "y", "Símbolos", function(c) Estatico.symbols(c.path) end },
      { "S", "Seções", function(c) Estatico.sections(c.path) end },
      { "b", "Bibliotecas pedidas", function(c) Estatico.libs(c.path) end },
    })
  end
  if ctx.kind == "elf" then
    parado[#parado + 1] = { "p", "patchelf (ld.so, rpath)…", function(c) Hex.patch(c.path) end }
  end
  local rodando = { { "P", "Processos rodando…", function() Processo.pick() end } }
  if native then
    -- sem a ferramenta aqui (macOS/Windows), roda no laboratório Linux (container)
    local function lbl(text, tool)
      return text .. (Lab.wanted(tool) and " (lab Linux)" or "")
    end
    vim.list_extend(rodando, {
      { "g", lbl("Iniciar no gdb", "gdb"), function(c) Processo.start("gdb", c.path) end },
      { "t", lbl("Iniciar com strace", "strace"), function(c) Processo.start("strace", c.path) end },
      { "l", lbl("Iniciar com ltrace", "ltrace"), function(c) Processo.start("ltrace", c.path) end },
      { "v", lbl("Iniciar com valgrind", "valgrind"), function(c) Processo.start("valgrind", c.path) end },
    })
  end
  return {
    { title = "Parado (nada aqui executa o arquivo)", list = parado },
    { title = "Rodando", list = rodando },
  }
end

--- Linhas do painel: mesma margem dos dois lados, nada passa de width - 2
---@return string[] lines, {[1]:integer, [2]:string}[] hl
function M.lines(ctx, width)
  width = width or M.width
  local lines, hl = {}, {}
  local function add(l, group)
    if vim.fn.strdisplaywidth(l) > width - 2 then
      local n = vim.fn.strchars(l)
      while n > 0 and vim.fn.strdisplaywidth(vim.fn.strcharpart(l, 0, n)) > width - 3 do
        n = n - 1
      end
      l = vim.fn.strcharpart(l, 0, n) .. "…"
    end
    lines[#lines + 1] = l
    if group then
      hl[#hl + 1] = { #lines - 1, group }
    end
  end
  add(("  %s · %s"):format(vim.fs.basename(ctx.path), Alvo.names[ctx.kind] or ctx.kind), "Title")
  add("")
  local rows = {
    { "Arquivo", vim.fn.fnamemodify(ctx.path, ":~") },
    { "Tamanho", Alvo.size_text(ctx.size) },
  }
  if ctx.file then
    rows[#rows + 1] = { "Detalhe", ctx.file }
  end
  if ctx.prot then
    rows[#rows + 1] = { "Proteções", Estatico.protection_summary(ctx.prot) }
  end
  local label_w = 0
  for _, row in ipairs(rows) do
    label_w = math.max(label_w, vim.fn.strdisplaywidth(row[1]))
  end
  local avail = width - 4 - label_w - 3
  for _, row in ipairs(rows) do
    local value = row[2]
    -- caminho longo perde o começo ("…/pasta/programa"); o resto perde o fim
    if row[1] == "Arquivo" and vim.fn.strdisplaywidth(value) > avail then
      local n, start = vim.fn.strchars(value), 0
      while start < n and vim.fn.strdisplaywidth(vim.fn.strcharpart(value, start)) > avail - 1 do
        start = start + 1
      end
      value = "…" .. vim.fn.strcharpart(value, start)
    end
    add("  " .. row[1] .. string.rep(" ", label_w - vim.fn.strdisplaywidth(row[1]) + 3) .. value)
  end
  local col = math.floor((width - 4) / 2)
  local function cell(a)
    local text = a[1] .. "  " .. a[2]
    return text .. string.rep(" ", math.max(1, col - vim.fn.strdisplaywidth(text)))
  end
  for _, section in ipairs(M.sections(ctx)) do
    add("")
    add("  " .. section.title, "Title")
    local acts = section.list
    for i = 1, #acts, 2 do
      local left = "  " .. cell(acts[i])
      add(left .. (acts[i + 1] and (acts[i + 1][1] .. "  " .. acts[i + 1][2]) or ""))
      hl[#hl + 1] = { #lines - 1, "PainelAcoes", colunas = { 2, acts[i + 1] and #left or nil } }
    end
  end
  return lines, hl
end

--- Abre o painel para `path` (sem ele: o alvo da sessão, o arquivo aberto, ou pergunta)
---@param path? string
function M.open(path)
  if path and path ~= "" then
    local full = vim.fs.normalize(vim.fn.fnamemodify(vim.fn.expand(path), ":p"))
    local st = uv.fs_stat(full)
    if not st or st.type ~= "file" then
      return vim.notify("Arquivo não existe: " .. path, vim.log.levels.WARN, { title = "Reverso" })
    end
    Alvo.set(full)
  end
  Alvo.get(function(target)
    ---@type ReversoCtx
    local ctx = { path = target, kind = Alvo.kind(target) or "outro", size = (uv.fs_stat(target) or {}).size or 0 }
    local keys = {}
    for _, section in ipairs(M.sections(ctx)) do
      for _, a in ipairs(section.list) do
        keys[#keys + 1] = {
          a[1],
          function(_, view)
            view.close() -- volta para a janela de código antes de agir
            a[3](ctx)
          end,
          a[2],
        }
      end
    end
    local view = require("custom.base.janela_de_lista").view({
      title = "Engenharia reversa",
      width = M.width,
      fit = true,
      refresh_key = false,
      footer = { "letra = ação" },
      keys = keys,
      render = function(set)
        -- terminal estreito: a janela encolhe (janela_de_lista.lua) e o conteúdo acompanha
        local lines, hl = M.lines(ctx, math.min(M.width, vim.o.columns - 4))
        set(lines, nil, hl)
      end,
    })
    -- `file` e as proteções chegam depois (não seguram a abertura do painel)
    Estatico.info(target, function(info)
      ctx.file, ctx.prot = info.file, info.prot
      if vim.api.nvim_buf_is_valid(view.buf) then
        view.refresh()
      end
    end)
  end)
end

return M
