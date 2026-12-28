------------------------------------------------------------------
-- REVERSO · ESTÁTICO: o que dá para saber de um programa PARADO. Nada
-- aqui executa o arquivo analisado: só leem os bytes dele (file, readelf,
-- nm, strings, objdump). Por isso as bibliotecas vêm do `readelf -d`, e
-- não do `ldd`, que roda o carregador do próprio arquivo.
--
--   E.info(caminho, function(info) end)   tipo, tamanho, `file`, proteções
--   E.summary / E.sections / E.symbols / E.libs / E.strings (abrem ao lado)
--   E.disasm(caminho)          escolhe a função e desmonta
--   E.disasm_all(caminho)      o programa inteiro (pergunta se for grande)
------------------------------------------------------------------
local M = {}
local uv = vim.uv
local Alvo = require("custom.reverso.arquivo_analisado")
local ui = require("custom.base.avisos_e_perguntas")
local hex = require("custom.base.sistema_operacional").hex -- endereços de 64 bits: tonumber(x, 16) falha no Windows
local notify = ui.notifier("Reverso")

--- acima disto a desmontagem inteira pergunta antes (o texto fica ~10x maior que o arquivo)
M.max_full = 4 * 1024 * 1024

---------------------------------------------------------------
-- Proteções (ELF)
---------------------------------------------------------------
---@class ReversoProt
---@field arch? string
---@field lib boolean biblioteca (.so), não programa
---@field pie boolean endereços aleatórios a cada execução
---@field nx boolean pilha não executável
---@field relro "total"|"parcial"|false
---@field canary boolean
---@field fortify boolean
---@field stripped boolean sem tabela de símbolos

--- Lê a saída de `readelf -W -h -l -d -S -s` (em inglês)
---@return ReversoProt
function M.protections(text)
  local etype = text:match("\n%s*Type:%s+(%u+)")
  local interp = text:find("\n%s*INTERP%s") ~= nil
  local stack = text:match("\n%s*GNU_STACK[^\n]*")
  local relro = text:find("\n%s*GNU_RELRO%s") ~= nil
  local now = text:find("BIND_NOW", 1, true) ~= nil or text:find("%(FLAGS_1%)[^\n]*NOW") ~= nil
  return {
    arch = text:match("\n%s*Machine:%s+([^\n]+)"),
    lib = etype == "DYN" and not interp,
    pie = etype == "DYN" and interp,
    -- a coluna das permissões termina em "RW " (ou "RWE" se a pilha executa), antes do alinhamento
    nx = stack ~= nil and stack:match("E%s+0x%x+%s*$") == nil,
    relro = relro and (now and "total" or "parcial") or false,
    canary = text:find("__stack_chk_fail", 1, true) ~= nil,
    fortify = text:find("__%w+_chk[@%s]") ~= nil,
    stripped = text:find("%.symtab") == nil,
  }
end

--- uma linha para o painel: "PIE ✓ · NX ✓ · RELRO total · canário ✗ · símbolos ✓"
function M.protection_summary(p)
  local function mark(v)
    return v and "✓" or "✗"
  end
  local relro = p.relro == "total" and "total" or (p.relro == "parcial" and "parc." or "✗")
  return table.concat({
    (p.lib and "lib" or ("PIE " .. mark(p.pie))),
    "NX " .. mark(p.nx),
    "RELRO " .. relro,
    "canário " .. mark(p.canary),
    "símbolos " .. mark(not p.stripped),
  }, " · ")
end

--- explicação de cada proteção (tela de resumo)
function M.protection_lines(p)
  local function row(name, good, yes, no)
    -- %-9s contaria bytes: "Canário" e "Símbolos" têm acento
    local pad = string.rep(" ", 9 - vim.fn.strdisplaywidth(name))
    return ("  %s %s%s %s"):format(good and "✓" or "✗", name, pad, good and yes or no)
  end
  return {
    p.lib and "  · PIE       biblioteca (.so): sempre carregada em endereço variável"
      or row("PIE", p.pie, "endereços mudam a cada execução (ASLR)", "endereços fixos: o que o objdump mostra é o que roda"),
    row("NX", p.nx, "a pilha não executa código", "a pilha executa código"),
    row(
      "RELRO",
      p.relro ~= false,
      p.relro == "total" and "total: a tabela de funções importadas (GOT) é só leitura"
        or "parcial: a GOT ainda pode ser escrita",
      "sem RELRO: a GOT pode ser escrita"
    ),
    row("Canário", p.canary, "funções conferem a pilha antes de retornar", "sem __stack_chk_fail"),
    row("Fortify", p.fortify, "usa as versões conferidas (memcpy_chk…)", "sem funções _chk"),
    row("Símbolos", not p.stripped, "nomes de funções presentes (.symtab)", "removidos (strip): só os importados têm nome"),
  }
end

---------------------------------------------------------------
-- Informação básica (usada pelo painel)
---------------------------------------------------------------
---@param cb fun(info:{path:string, kind:string, size:integer, file?:string, prot?:ReversoProt})
function M.info(path, cb)
  local st = uv.fs_stat(path)
  local info = { path = path, kind = Alvo.kind(path) or "outro", size = st and st.size or 0 }
  local function elf()
    if info.kind ~= "elf" or vim.fn.executable("readelf") == 0 then
      return cb(info)
    end
    Alvo.capture({ "readelf", "-W", "-h", "-l", "-d", "-S", "-s", path }, function(out, res)
      if res.code == 0 then
        info.prot = M.protections(out)
      end
      cb(info)
    end)
  end
  if vim.fn.executable("file") == 0 then
    return elf()
  end
  Alvo.capture({ "file", "-b", path }, function(out)
    info.file = vim.trim(out) ~= "" and vim.trim(out) or nil
    elf()
  end)
end

local function sha256(path, cb)
  local cmd = Alvo.bin("sha256sum") and { "sha256sum", path }
    or (Alvo.bin("shasum") and { "shasum", "-a", "256", path })
    or nil
  if not cmd then
    return cb(nil)
  end
  Alvo.capture(cmd, function(out)
    cb(out:match("^(%x+)"))
  end)
end

--- Resumo: tipo, tamanho, identidade (sha256) e as proteções explicadas
function M.summary(path)
  M.info(path, function(info)
    sha256(path, function(sum)
      local lines = {
        "== " .. vim.fs.basename(path),
        "",
        "  Arquivo   " .. vim.fn.fnamemodify(path, ":~"),
        "  Tipo      " .. (Alvo.names[info.kind] or info.kind),
        "  Tamanho   " .. Alvo.size_text(info.size) .. (" (%d bytes)"):format(info.size),
      }
      if info.file then
        lines[#lines + 1] = "  file      " .. info.file
      end
      if sum then
        lines[#lines + 1] = "  sha256    " .. sum
      end
      if info.prot then
        if info.prot.arch then
          lines[#lines + 1] = "  Máquina   " .. info.prot.arch
        end
        vim.list_extend(lines, { "", "== Proteções" })
        vim.list_extend(lines, M.protection_lines(info.prot))
      elseif info.kind == "elf" then
        vim.list_extend(lines, { "", "  (proteções: falta o readelf, veja :DevCheck)" })
      end
      Alvo.show("resumo " .. vim.fs.basename(path), lines, "text")
    end)
  end)
end

---------------------------------------------------------------
-- Seções, símbolos, bibliotecas, strings
---------------------------------------------------------------
local function fail(what, res)
  notify(what .. ": " .. vim.trim((res.stderr or ""):match("[^\n]*") or ""), vim.log.levels.WARN)
end

function M.sections(path)
  local cmd = Alvo.kind(path) == "elf" and Alvo.bin("readelf") and { "readelf", "-W", "-S", "-l", path }
    or { "objdump", "-h", path }
  Alvo.capture(cmd, function(out, res)
    if vim.trim(out) == "" then
      return fail("Seções", res)
    end
    Alvo.show("seções " .. vim.fs.basename(path), out, "text")
  end)
end

--- Símbolos do programa (.symtab) e os importados/exportados (.dynsym), com os
--- nomes de C++ legíveis (-C)
function M.symbols(path)
  Alvo.capture({ "nm", "-C", "-n", path }, function(own)
    Alvo.capture({ "nm", "-C", "-n", "-D", path }, function(dyn)
      local lines = { "== Símbolos do programa (nm -C -n)  ·  T/t código, D/d dados, B/b zerados, U importado" }
      vim.list_extend(lines, vim.trim(own) ~= "" and vim.split(vim.trim(own), "\n") or { "(nenhum: o arquivo passou pelo strip)" })
      vim.list_extend(lines, { "", "== Símbolos dinâmicos: importados (U) e exportados (nm -C -D)" })
      vim.list_extend(lines, vim.trim(dyn) ~= "" and vim.split(vim.trim(dyn), "\n") or { "(nenhum: ligado estaticamente, ou não é ELF)" })
      Alvo.show("símbolos " .. vim.fs.basename(path), lines, "text")
    end)
  end)
end

--- bibliotecas pedidas e caminhos de procura, da seção dinâmica (`readelf -d`) ou
--- dos cabeçalhos (`objdump -p`: "DLL Name" no PE, "NEEDED" no ELF)
---@return string[]
function M.needed(text)
  local list = {}
  for line in text:gmatch("[^\n]+") do
    local kind, value = line:match("%((%u+)%)%s+[^%[]*%[([^%]]+)%]")
    if kind == "NEEDED" then
      list[#list + 1] = value
    elseif kind == "RPATH" or kind == "RUNPATH" or kind == "SONAME" then
      list[#list + 1] = kind:lower() .. ": " .. value
    else
      local dll = line:match("DLL Name:%s*(%S+)") or line:match("^%s*NEEDED%s+(%S+)")
      if dll then
        list[#list + 1] = dll
      end
    end
  end
  return list
end

function M.libs(path)
  local cmd = Alvo.kind(path) == "elf" and Alvo.bin("readelf") and { "readelf", "-W", "-d", path }
    or { "objdump", "-p", path }
  Alvo.capture(cmd, function(out)
    local list = M.needed(out)
    local lines = { "== Bibliotecas que " .. vim.fs.basename(path) .. " pede (lidas do arquivo, sem executar)" }
    vim.list_extend(lines, #list > 0 and list or { "(nenhuma: ligado estaticamente, ou sem seção dinâmica)" })
    Alvo.show("bibliotecas " .. vim.fs.basename(path), lines, "text")
  end)
end

--- Textos dentro do arquivo, com o offset em hexadecimal (o mesmo do editor hex)
function M.strings(path)
  Alvo.capture({ "strings", "-a", "-t", "x", "-n", "5", path }, function(out, res)
    if vim.trim(out) == "" then
      if res.code ~= 0 then
        return fail("Strings", res)
      end
      return notify("Nenhum texto de 5 letras ou mais em " .. vim.fs.basename(path))
    end
    Alvo.show("strings " .. vim.fs.basename(path), out, "text")
  end)
end

---------------------------------------------------------------
-- Desmontagem
---------------------------------------------------------------
--- Funções definidas no arquivo, da saída de `nm -C -S -n --defined-only`
---@return {name:string, addr:string, size:integer}[]
function M.parse_functions(text)
  local list = {}
  for line in text:gmatch("[^\n]+") do
    local addr, size, kind, name = line:match("^(%x+) (%x+) (%a) (.+)$")
    if not addr then
      addr, kind, name = line:match("^(%x+) (%a) (.+)$") -- rótulo de assembly: sem tamanho
    end
    if addr and (kind == "T" or kind == "t" or kind == "W" or kind == "w") then
      list[#list + 1] = { name = name, addr = addr, size = size and hex(size) or 0 }
    end
  end
  -- sem tamanho: vai até a próxima função
  for i, f in ipairs(list) do
    local nxt = list[i + 1]
    if f.size == 0 and nxt then
      f.size = math.max(0, hex(nxt.addr) - hex(f.addr))
    end
  end
  return list
end

--- argumentos do objdump para `path` (Intel só em x86; -C = nomes de C++ legíveis)
function M.objdump_args(path, extra)
  local cmd = { "objdump", "-d", "-C", "--no-show-raw-insn" }
  if Alvo.is_x86(path) then
    vim.list_extend(cmd, { "-M", "intel" })
  end
  vim.list_extend(cmd, extra or {})
  cmd[#cmd + 1] = path
  return cmd
end

local function show_disasm(path, title, extra)
  Alvo.capture(M.objdump_args(path, extra), function(out, res)
    if res.code ~= 0 or vim.trim(out) == "" then
      return fail("Desmontagem", res)
    end
    Alvo.show(title, out, "objdump")
  end)
end

function M.disasm_all(path)
  local size = (uv.fs_stat(path) or {}).size or 0
  local function go()
    notify("Desmontando " .. vim.fs.basename(path) .. "…")
    show_disasm(path, "asm " .. vim.fs.basename(path))
  end
  if size <= M.max_full then
    return go()
  end
  ui.ask_yes(
    ("%s tem %s: a desmontagem inteira fica ~10x maior. Desmontar tudo? (por função: tecla d)"):format(
      vim.fs.basename(path),
      Alvo.size_text(size)
    ),
    go,
    true
  )
end

--- Escolhe uma função (main primeiro) e desmonta só ela. Sem nomes (strip): tudo.
function M.disasm(path)
  if not Alvo.native[Alvo.kind(path) or ""] then
    return notify("Desmontar: só código de máquina (ELF, PE, Mach-O). Para este tipo use Descompilar (c)", vim.log.levels.WARN)
  end
  Alvo.capture({ "nm", "-C", "-S", "-n", "--defined-only", path }, function(out)
    local funcs = M.parse_functions(out)
    if #funcs == 0 then
      notify("Sem nomes de função (strip): desmontando o arquivo inteiro")
      return M.disasm_all(path)
    end
    table.sort(funcs, function(a, b)
      local ma, mb = a.name == "main" and 0 or 1, b.name == "main" and 0 or 1
      if ma ~= mb then
        return ma < mb
      end
      return a.addr < b.addr
    end)
    vim.ui.select(funcs, {
      prompt = "Função de " .. vim.fs.basename(path) .. " (" .. #funcs .. ")",
      format_item = function(f)
        return ("%s  %5d B  %s"):format(f.addr:sub(-8), f.size, f.name)
      end,
    }, function(f)
      if not f then
        return
      end
      local start = hex(f.addr)
      local extra = { ("--start-address=0x%x"):format(start) }
      if f.size > 0 then
        extra[#extra + 1] = ("--stop-address=0x%x"):format(start + f.size)
      end
      show_disasm(path, ("asm %s · %s"):format(vim.fs.basename(path), f.name), extra)
    end)
  end)
end

return M
