------------------------------------------------------------------
-- REVERSO · DESCOMPILAR: do binário de volta a algo parecido com o fonte.
-- Um "motor" por ferramenta; o painel oferece os que servem para o tipo do
-- arquivo e estão instalados (os outros aparecem no aviso, com o :DevCheck).
--
--   código de máquina   radare2 (rápido, uma função por vez; usa o r2ghidra se houver)
--                       Ghidra  (C melhor, o programa inteiro; leva minutos e fica em cache)
--   Java                CFR (fonte Java) · javap (bytecode, já vem com o JDK)
--   Python .pyc         pycdc (fonte) · dis (bytecode; só com o mesmo Python que gerou)
--   Android             jadx
--   WebAssembly         wasm-decompile · wasm2wat
--
-- Nenhum motor executa o arquivo analisado. Motor novo: uma entrada em M.engines.
------------------------------------------------------------------
local M = {}
local uv = vim.uv
local Alvo = require("custom.reverso.arquivo_analisado")
local O = require("custom.base.sistema_operacional")
local ui = require("custom.base.avisos_e_perguntas")
local notify = ui.notifier("Descompilar", { id = "reverso_descompilar" })

M.cache = vim.fn.stdpath("cache") .. "/reverso"
-- pasta desta config (este arquivo é lua/custom/reverso/descompilar.lua): scripts do Ghidra
M.scripts = vim.fs.dirname(vim.fs.dirname(vim.fs.dirname(vim.fs.dirname(vim.fs.normalize(debug.getinfo(1, "S").source:sub(2))))))
  .. "/bin/ghidra"

--- pasta de trabalho do par (arquivo, motor); muda quando o arquivo muda
function M.workdir(path, engine)
  local st = uv.fs_stat(path) or { size = 0, mtime = { sec = 0 } }
  local dir = ("%s/%s-%d-%d/%s"):format(M.cache, vim.fs.basename(path):gsub("[^%w._-]", "_"), st.size, st.mtime.sec, engine)
  vim.fn.mkdir(dir, "p")
  return dir
end

local function tail(text, n)
  local lines = vim.split(vim.trim(text or ""), "\n")
  return vim.list_slice(lines, math.max(1, #lines - n + 1))
end

--- resultado em pasta (jar, apk): abre o seletor de arquivos nela
local function open_dir(dir, what)
  notify(what .. " em " .. vim.fn.fnamemodify(dir, ":~"))
  if _G.Snacks and Snacks.picker then
    Snacks.picker.files({ cwd = dir, title = what })
  end
end

---------------------------------------------------------------
-- radare2
---------------------------------------------------------------
local SEP = "---r2-pdc---"

function M.r2()
  return Alvo.bin("r2", "radare2")
end

local function r2_cmd(path, commands)
  return { M.r2(), "-q", "-2", "-e", "scr.color=0", "-c", commands, path }
end

--- Funções da saída do `afl` do radare2: programa primeiro (main na frente), importadas no fim
---@return {name:string, addr:string}[]
function M.parse_afl(text)
  local list = {}
  for line in text:gmatch("[^\n]+") do
    local addr, name = line:match("^(0x%x+)%s.-(%S+)%s*$")
    if addr then
      list[#list + 1] = { name = name, addr = addr }
    end
  end
  local function rank(f)
    if f.name == "main" or f.name:match("^%a+%.main$") then -- sym.main, dbg.main (com -g)
      return 0
    elseif f.name:find("^sym%.imp%.") or f.name:find("^loc%.imp%.") then
      return 2
    end
    return 1
  end
  table.sort(list, function(a, b)
    if rank(a) ~= rank(b) then
      return rank(a) < rank(b)
    end
    return a.addr < b.addr
  end)
  return list
end

--- escolhe a parte do r2ghidra (pdg) se ela veio; senão o pseudo-C do próprio radare2 (pdc)
function M.pick_r2(out)
  local pdg, pdc = out, ""
  local s, e = out:find(SEP, 1, true)
  if s then
    pdg, pdc = out:sub(1, s - 1), out:sub(e + 1)
  end
  if vim.trim(pdg) ~= "" then
    return vim.trim(pdg), "r2ghidra"
  end
  return vim.trim(pdc), "pdc"
end

local function run_r2(path)
  -- análise completa (aaa) acha funções sem nome, mas demora em arquivo grande
  local analyse = ((uv.fs_stat(path) or {}).size or 0) < 2 * 1024 * 1024 and "aaa" or "aa"
  notify("radare2: analisando " .. vim.fs.basename(path) .. "…")
  Alvo.capture(r2_cmd(path, analyse .. ";afl"), function(out, res)
    local funcs = M.parse_afl(out)
    if #funcs == 0 then
      return notify("radare2 não achou funções em " .. vim.fs.basename(path) .. ": " .. table.concat(tail(res.stderr, 1), ""), vim.log.levels.WARN)
    end
    vim.ui.select(funcs, {
      prompt = "Descompilar qual função? (" .. #funcs .. ")",
      format_item = function(f)
        return f.addr .. "  " .. f.name
      end,
    }, function(f)
      if not f then
        return
      end
      -- o endereço (só hexadecimal) vai no comando, nunca o nome: nome vem do arquivo analisado
      local at = " @ " .. f.addr
      Alvo.capture(r2_cmd(path, ("%s;pdg%s;?e %s;pdc%s"):format(analyse, at, SEP, at)), function(text)
        local code, engine = M.pick_r2(text)
        if code == "" then
          return notify("radare2 não devolveu código para " .. f.name, vim.log.levels.WARN)
        end
        Alvo.show(("%s · %s (%s)"):format(vim.fs.basename(path), f.name, engine), code, "c")
      end)
    end)
  end)
end

---------------------------------------------------------------
-- Ghidra (headless)
---------------------------------------------------------------
--- analyzeHeadless: no PATH, em $GHIDRA_INSTALL_DIR ou nas pastas de costume
function M.ghidra()
  local name = "analyzeHeadless" .. (O.is_win and ".bat" or "")
  local bin = Alvo.bin("analyzeHeadless", "ghidra-analyzeHeadless")
  if bin then
    return bin
  end
  for _, dir in ipairs({ vim.env.GHIDRA_INSTALL_DIR or "", "~/.local/ghidra", "/opt/ghidra", "/usr/share/ghidra" }) do
    local p = dir ~= "" and (vim.fs.normalize(dir) .. "/support/" .. name)
    if p and uv.fs_stat(p) then
      return p
    end
  end
end

--- linha de comando do Ghidra: importa, analisa, exporta o C e apaga o projeto temporário
function M.ghidra_cmd(bin, path, dir, out)
  return {
    bin,
    dir,
    "reverso",
    "-import",
    path,
    "-overwrite",
    "-scriptPath",
    M.scripts,
    "-postScript",
    "ExportarC.java",
    out,
    "-deleteProject",
  }
end

local function run_ghidra(path)
  local dir = M.workdir(path, "ghidra")
  local out = dir .. "/" .. vim.fs.basename(path) .. ".c"
  local function show()
    vim.cmd("botright vsplit " .. vim.fn.fnameescape(out))
    vim.bo.readonly = true
  end
  if (uv.fs_stat(out) or { size = 0 }).size > 0 then
    notify("Ghidra: resultado guardado de antes (o arquivo não mudou)")
    return show()
  end
  local bin = M.ghidra()
  if O.is_win then
    bin = nil -- o .bat precisa do cmd.exe; por ora o Ghidra roda pelo Neovim só no Linux/macOS
  end
  if not bin then
    return Alvo.missing("Ghidra")
  end
  notify("Ghidra: analisando " .. vim.fs.basename(path) .. "… costuma levar minutos; aviso quando terminar")
  local start = uv.hrtime()
  vim.system(
    M.ghidra_cmd(bin, path, dir, out),
    { text = true },
    vim.schedule_wrap(function(res)
      if (uv.fs_stat(out) or { size = 0 }).size > 0 then
        notify(("Ghidra: pronto em %d s"):format(math.floor((uv.hrtime() - start) / 1e9)))
        return show()
      end
      notify("Ghidra não gerou o C (o fim da saída dele está ao lado)", vim.log.levels.ERROR)
      Alvo.show("ghidra · erro", tail((res.stdout or "") .. "\n" .. (res.stderr or ""), 60), "text")
    end)
  )
end

---------------------------------------------------------------
-- Java, Python, Android, WebAssembly
---------------------------------------------------------------
local function to_buffer(cmd, path, ft, engine)
  Alvo.capture(cmd, function(out, res)
    if vim.trim(out) == "" then
      return notify(engine .. " falhou: " .. table.concat(tail(res.stderr, 2), " "), vim.log.levels.WARN)
    end
    Alvo.show(("%s (%s)"):format(vim.fs.basename(path), engine), out, ft)
  end)
end

local function to_dir(cmd, dir, engine)
  notify(engine .. ": descompilando…")
  Alvo.capture(cmd, function(_, res)
    if not next(vim.fn.readdir(dir)) then
      return notify(engine .. " falhou: " .. table.concat(tail((res.stderr or "") .. (res.stdout or ""), 2), " "), vim.log.levels.WARN)
    end
    open_dir(dir, "Fontes (" .. engine .. ")")
  end)
end

local PY_DIS = [[
import dis, marshal, sys
f = open(sys.argv[1], "rb")
f.read(16)
try:
    code = marshal.load(f)
except Exception as e:
    sys.exit("este .pyc foi gerado por outra versão do Python (%s). Use o mesmo Python, ou o pycdc" % e)
dis.dis(code)
]]

---@class ReversoEngine
---@field id string
---@field name string
---@field kinds string[]
---@field bin fun():string?
---@field run fun(path:string)

---@type ReversoEngine[]
M.engines = {
  {
    id = "r2",
    name = "radare2: uma função, na hora",
    kinds = { "elf", "pe", "macho" },
    bin = M.r2,
    run = run_r2,
  },
  {
    id = "ghidra",
    name = "Ghidra: programa inteiro em C (minutos; fica guardado)",
    kinds = { "elf", "pe", "macho" },
    bin = M.ghidra,
    run = run_ghidra,
  },
  {
    id = "cfr",
    name = "CFR: fonte Java",
    kinds = { "class", "jar" },
    bin = function()
      return Alvo.bin("cfr", "cfr-decompiler")
    end,
    run = function(path)
      local cfr = Alvo.bin("cfr", "cfr-decompiler")
      if Alvo.kind(path) == "jar" then
        local dir = M.workdir(path, "cfr")
        return to_dir({ cfr, path, "--outputdir", dir, "--silent", "true" }, dir, "CFR")
      end
      to_buffer({ cfr, path }, path, "java", "CFR")
    end,
  },
  {
    id = "javap",
    name = "javap: bytecode da classe (vem com o JDK)",
    kinds = { "class" },
    bin = function()
      return Alvo.bin("javap")
    end,
    run = function(path)
      to_buffer({ "javap", "-c", "-p", "-constants", path }, path, "java", "javap")
    end,
  },
  {
    id = "pycdc",
    name = "pycdc: fonte Python",
    kinds = { "pyc" },
    bin = function()
      return Alvo.bin("pycdc")
    end,
    run = function(path)
      to_buffer({ "pycdc", path }, path, "python", "pycdc")
    end,
  },
  {
    id = "dis",
    name = "dis: bytecode Python (mesma versão do Python)",
    kinds = { "pyc" },
    bin = function()
      return Alvo.bin("python3", "python")
    end,
    run = function(path)
      to_buffer({ Alvo.bin("python3", "python"), "-c", PY_DIS, path }, path, "text", "dis")
    end,
  },
  {
    id = "jadx",
    name = "jadx: fontes Java do app Android",
    kinds = { "apk", "dex", "jar" },
    bin = function()
      return Alvo.bin("jadx")
    end,
    run = function(path)
      local dir = M.workdir(path, "jadx")
      to_dir({ "jadx", "-q", "-d", dir, path }, dir, "jadx")
    end,
  },
  {
    id = "wasm-decompile",
    name = "wasm-decompile: pseudo-código",
    kinds = { "wasm" },
    bin = function()
      return Alvo.bin("wasm-decompile")
    end,
    run = function(path)
      to_buffer({ "wasm-decompile", path }, path, "text", "wasm-decompile")
    end,
  },
  {
    id = "wasm2wat",
    name = "wasm2wat: texto do WebAssembly",
    kinds = { "wasm" },
    bin = function()
      return Alvo.bin("wasm2wat")
    end,
    run = function(path)
      to_buffer({ "wasm2wat", path }, path, "wat", "wasm2wat")
    end,
  },
}

--- motores que servem para o tipo → instalados, todos
---@return ReversoEngine[] ready, ReversoEngine[] all
function M.for_kind(kind)
  local ready, all = {}, {}
  for _, e in ipairs(M.engines) do
    if vim.tbl_contains(e.kinds, kind) then
      all[#all + 1] = e
      if e.bin() then
        ready[#ready + 1] = e
      end
    end
  end
  return ready, all
end

--- Descompila `path`: um motor instalado → usa; vários → pergunta
function M.decompile(path)
  local kind = Alvo.kind(path) or "outro"
  local ready, all = M.for_kind(kind)
  if #all == 0 then
    return notify(
      ("Não há descompilador para %s. Use Strings (s) e Hexadecimal (x)"):format(Alvo.names[kind] or kind),
      vim.log.levels.WARN
    )
  elseif #ready == 0 then
    local names = vim.tbl_map(function(e)
      return (e.name:match("^[^:]+"))
    end, all)
    return notify(
      ("Nenhum descompilador de %s instalado. Opções: %s. :DevCheck mostra como instalar (grupo Engenharia reversa)"):format(
        Alvo.names[kind] or kind,
        table.concat(names, ", ")
      ),
      vim.log.levels.WARN
    )
  elseif #ready == 1 then
    return ready[1].run(path)
  end
  vim.ui.select(ready, {
    prompt = "Descompilar " .. vim.fs.basename(path) .. " com",
    format_item = function(e)
      return e.name
    end,
  }, function(e)
    if e then
      e.run(path)
    end
  end)
end

return M
