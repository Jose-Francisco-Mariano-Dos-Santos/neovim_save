------------------------------------------------------------------
-- REVERSO · ALVO: qual arquivo está sendo analisado, de que tipo ele é
-- (pelos primeiros bytes, não pela extensão) e as peças que os outros
-- arquivos da pasta usam: rodar uma ferramenta sem shell e mostrar a saída.
--
--   Alvo.kind(caminho) → "elf" | "pe" | "macho" | "class" | "jar" | "pyc" | "apk" | "dex" | "wasm" | "zip" | "outro"
--   Alvo.get(function(caminho) end)      alvo atual, ou o melhor candidato, ou pergunta
--   Alvo.capture({ "readelf", "-h", p }, function(saída, res) end)
--   Alvo.show("Título", texto, "objdump")
------------------------------------------------------------------
local M = {}
local api, uv = vim.api, vim.uv
local ui = require("custom.base.avisos_e_perguntas")
local notify = ui.notifier("Reverso")

M.path = nil ---@type string? alvo desta sessão
M.chosen = false -- escolhido pela pessoa (fica); senão acompanha o arquivo aberto

M.names = {
  elf = "ELF (Linux)",
  pe = "PE (Windows)",
  macho = "Mach-O (macOS)",
  class = "Java .class",
  jar = "Java .jar",
  pyc = "Python .pyc",
  apk = "Android APK",
  dex = "Android DEX",
  wasm = "WebAssembly",
  zip = "ZIP",
  outro = "dados (tipo desconhecido)",
}
--- código de máquina: desmontagem, radare2 e Ghidra
M.native = { elf = true, pe = true, macho = true }

local MACHO = { ["\254\237\250\206"] = true, ["\254\237\250\207"] = true, ["\206\250\237\254"] = true, ["\207\250\237\254"] = true }
local ZIP = { jar = "jar", war = "jar", ear = "jar", apk = "apk" }

--- tipo do arquivo pelos bytes mágicos (nil = não deu para ler)
---@return string?
function M.kind(path)
  local f = io.open(path, "rb")
  if not f then
    return nil
  end
  local b = f:read(8) or ""
  f:close()
  local magic = b:sub(1, 4)
  local ext = (path:match("%.(%w+)$") or ""):lower()
  if magic == "\127ELF" then
    return "elf"
  elseif magic == "\0asm" then
    return "wasm"
  elseif magic == "dex\n" then
    return "dex"
  elseif magic == "\202\254\186\190" and #b == 8 then
    -- CAFEBABE é .class e também Mach-O universal: no .class vem a versão (≥ 45),
    -- no Mach-O o número de arquiteturas (poucas)
    local n = b:byte(5) * 16777216 + b:byte(6) * 65536 + b:byte(7) * 256 + b:byte(8)
    return n < 40 and "macho" or "class"
  elseif MACHO[magic] then
    return "macho"
  elseif b:sub(1, 2) == "MZ" then
    return "pe"
  elseif magic == "PK\3\4" then
    return ZIP[ext] or "zip"
  elseif ext == "pyc" and b:sub(3, 4) == "\r\n" then
    return "pyc"
  end
  return "outro"
end

--- ELF/PE de x86 (32 ou 64 bits)? Decide a sintaxe Intel na desmontagem.
function M.is_x86(path)
  local f = io.open(path, "rb")
  if not f then
    return false
  end
  local b = f:read(20) or ""
  f:close()
  if b:sub(1, 4) == "\127ELF" and #b == 20 then
    local little = b:byte(6) == 1
    local machine = little and (b:byte(19) + b:byte(20) * 256) or (b:byte(19) * 256 + b:byte(20))
    return machine == 0x3E or machine == 0x03
  end
  return b:sub(1, 2) == "MZ"
end

--- "16,2 KB"
function M.size_text(n)
  local units = { "B", "KB", "MB", "GB" }
  local i = 1
  while n >= 1024 and i < #units do
    n, i = n / 1024, i + 1
  end
  return (i == 1 and ("%d %s"):format(n, units[i]) or ("%.1f %s"):format(n, units[i]):gsub("%.", ",", 1))
end

---------------------------------------------------------------
-- Escolha do alvo
---------------------------------------------------------------
--- arquivos prováveis: o que está aberto (se for binário) e o programa que o
--- runner compilou do arquivo C/C++ aberto
---@return string[]
function M.candidates()
  local list = {}
  local file = api.nvim_buf_get_name(0)
  if file ~= "" and vim.bo.buftype == "" and uv.fs_stat(file) then
    local kind = M.kind(file)
    if kind and kind ~= "outro" and kind ~= "zip" then
      list[#list + 1] = vim.fs.normalize(file)
    end
    local built = require("custom.codigo.executar_projeto").out_path(file)
    if uv.fs_stat(built) then
      list[#list + 1] = vim.fs.normalize(built)
    end
  end
  return list
end

--- troca o alvo da sessão (caminho já conferido por quem chama)
function M.set(path)
  M.path = path
  M.chosen = path ~= nil
end

--- pergunta o arquivo (Tab completa); valor errado explica e pergunta de novo
function M.choose(cb)
  local default = M.path or M.candidates()[1] or (vim.fn.getcwd() .. "/")
  local function full(v)
    return vim.fs.normalize(vim.fn.fnamemodify(vim.fn.expand(v), ":p"))
  end
  ui.input_valid("Arquivo para analisar", default, function(v)
    local st = v ~= "" and uv.fs_stat(full(v))
    if not st then
      return false, "Arquivo não existe: " .. v
    elseif st.type ~= "file" then
      return false, "Não é um arquivo: " .. v .. " (escolha o programa, a .class, o .jar…)"
    end
    return true
  end, function(v)
    M.set(full(v))
    cb(M.path)
  end, { completion = "file" })
end

--- alvo escolhido; sem escolha, o do arquivo aberto agora (não o do primeiro arquivo
--- da sessão); sem nenhum, o último usado; senão, pergunta
function M.get(cb)
  local alive = M.path and uv.fs_stat(M.path)
  if alive and M.chosen then
    return cb(M.path)
  end
  local first = M.candidates()[1]
  if first then
    M.path, M.chosen = first, false
    return cb(first)
  elseif alive then
    return cb(M.path)
  end
  M.choose(cb)
end

---------------------------------------------------------------
-- Ferramentas
---------------------------------------------------------------
--- primeiro programa instalado da lista
---@return string?
function M.bin(...)
  for _, name in ipairs({ ... }) do
    if vim.fn.executable(name) == 1 then
      return name
    end
  end
end

--- aviso padrão de ferramenta ausente (diz onde instalar)
function M.missing(what)
  notify(
    what .. " não está instalado: :DevCheck mostra como instalar (grupo Engenharia reversa)",
    vim.log.levels.WARN
  )
end

--- Roda `cmd` (lista, sem shell) e entrega a saída: cb(stdout, res). Mensagens em
--- inglês (LC_ALL=C): é o que os leitores de readelf/nm esperam. false = sem o programa.
---@param opts? {stdin?:string}
function M.capture(cmd, cb, opts)
  if vim.fn.executable(cmd[1]) == 0 then
    M.missing(vim.fs.basename(cmd[1]))
    return false
  end
  vim.system(
    cmd,
    { text = true, env = { LC_ALL = "C" }, stdin = opts and opts.stdin },
    vim.schedule_wrap(function(res)
      cb(res.stdout or "", res)
    end)
  )
  return true
end

--- Abre `text` (texto ou linhas) ao lado, só leitura; q fecha. → buffer
function M.show(title, text, ft)
  local lines = type(text) == "table" and text or vim.split((text:gsub("%s+$", "")), "\n")
  for i, l in ipairs(lines) do
    if l:find("[\r%z]") then -- strings de binário: nada de \r ou NUL no meio da linha
      lines[i] = l:gsub("[\r%z]", " ")
    end
  end
  local buf = api.nvim_create_buf(false, true)
  api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].modifiable = false
  if not pcall(api.nvim_buf_set_name, buf, "reverso://" .. title) then
    pcall(api.nvim_buf_set_name, buf, ("reverso://%s (%d)"):format(title, buf))
  end
  vim.cmd("botright vsplit")
  api.nvim_win_set_buf(0, buf)
  vim.bo[buf].filetype = ft or "text"
  vim.wo.wrap = false
  vim.keymap.set("n", "q", "<cmd>close<cr>", { buffer = buf, nowait = true, desc = "Fechar" })
  return buf
end

return M
