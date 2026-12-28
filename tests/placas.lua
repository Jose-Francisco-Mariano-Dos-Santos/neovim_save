-- Instala DE VERDADE o que o DevCheck manda instalar para as placas (<leader>E)
-- neste sistema, e confere se ficou funcionando. Não roda com tests/run.lua:
--   - Linux (apt, dnf, pacman, zypper): em containers, por  bash tests/placas.sh
--   - macOS e Windows: no CI, .github/workflows/placas.yml (à mão, na aba Actions)
-- Uso: nvim -l tests/placas.lua
local root = vim.fs.dirname(vim.fs.dirname(vim.fs.normalize(vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p"))))
vim.opt.rtp:prepend(root)
local DC = require("custom.manutencao.devcheck")
local IS_WIN = DC.os == "windows"
local pass, fail = 0, 0
local function ok(cond, name, detail)
  if cond then
    pass = pass + 1
  else
    fail = fail + 1
  end
  io.stdout:write(("  %s %s%s\n"):format(cond and "ok   " or "FALHA", name, (not cond and detail) and (" — " .. tostring(detail)) or ""))
end
local function label(t)
  return t.label or (type(t.bin) == "table" and t.bin[1] or t.bin)
end
--- pasta nova no PATH deste processo e dos próximos passos do CI
local function add_path(dir)
  vim.env.PATH = dir .. (IS_WIN and ";" or ":") .. vim.env.PATH
  if vim.env.GITHUB_PATH then
    local f = assert(io.open(vim.env.GITHUB_PATH, "a"))
    f:write(dir .. "\n")
    f:close()
  end
end

-- o que as placas precisam: python (+venv) e o grupo "Placas"
local wanted = {}
for _, g in ipairs(DC.groups) do
  for _, t in ipairs(g.tools) do
    local mine = g.name:find("Placas", 1, true) or label(t) == "python3" or label(t) == "python3-venv"
    if mine and not (t.only and not vim.tbl_contains(t.only, DC.os)) then
      wanted[#wanted + 1] = t
    end
  end
end
local pm = DC.manager()
io.stdout:write(("== DevCheck das placas: %s, gerenciador %s\n"):format(DC.os, pm and pm.name or "nenhum"))
if pm or DC.os == "linux" then
  ok(pm ~= nil, "gerenciador de pacotes reconhecido")
else
  -- a máquina Windows do GitHub não tem winget: lá só valem os passos à mão (o Git já vem instalado)
  io.stdout:write("   sem gerenciador de pacotes aqui: " .. DC.manager_hint[DC.os] .. "\n")
end
local missing = vim.tbl_filter(function(t)
  return not DC.found(t)
end, wanted)
io.stdout:write("   falta: " .. table.concat(vim.tbl_map(label, missing), ", ") .. "\n")

-- 1) o script que o DevCheck gera
local script, manual = DC.install_script(missing)
io.stdout:write("---- script do DevCheck\n" .. script .. "----\n")
if vim.trim(script) ~= "" and #missing > 0 then
  local file = vim.fn.tempname() .. (IS_WIN and ".ps1" or ".sh")
  local f = assert(io.open(file, "wb"))
  f:write(script)
  f:close()
  local res = vim.system(IS_WIN and { "powershell.exe", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", file } or { "bash", file }, { text = true }):wait()
  io.stdout:write("---- saída da instalação (fim)\n" .. table.concat(vim.list_slice(vim.split((res.stdout or "") .. (res.stderr or ""), "\n"), -25), "\n") .. "\n----\n")
  ok(not ((res.stdout or "") .. (res.stderr or "")):find("!! ", 1, true), "nenhum instalador avisou falha (!!)")
  ok(res.code == 0, "o script de instalação terminou sem erro", res.code)
end
-- 2) o que ele manda fazer à mão: roda o comando escrito na instrução
for _, t in ipairs(missing) do
  local how = DC.manual_for(t)
  if how and not DC.found(t) then
    local cmd = vim.trim((how:gsub("%s*%(e a pasta.*$", "")))
    io.stdout:write("   à mão (" .. label(t) .. "): " .. cmd .. "\n")
    local res = vim.system(IS_WIN and { "cmd.exe", "/c", cmd } or { "bash", "-c", cmd }, { text = true }):wait()
    ok(res.code == 0, "instrução manual de “" .. label(t) .. "” funciona como está escrita", (res.stderr or "") .. (res.stdout or ""))
  end
end
io.stdout:write("   manual: " .. table.concat(manual, " | ") .. "\n")

-- onde cada sistema põe o que foi instalado
if IS_WIN then
  local res = vim.system({ "python", "-c", "import os, sysconfig; print(sysconfig.get_path('scripts', os.name + '_user'))" }, { text = true }):wait()
  add_path(vim.trim(res.stdout or ""))
  -- o ambiente próprio do PlatformIO (New-Venv do DevCheck): o pio.exe de verdade,
  -- que o bash dos próximos passos acha (o atalho .cmd ele não acha)
  add_path(vim.fs.normalize((vim.env.LOCALAPPDATA or "") .. "/nvim-tools/platformio/Scripts"))
elseif DC.os == "linux" then
  add_path(vim.env.HOME .. "/.local/bin")
end

-- 3) depois de instalar, o DevCheck vê tudo
for _, t in ipairs(wanted) do
  if label(t) == "grupo dialout" then
    -- o grupo só vale na próxima sessão: confere no cadastro do sistema
    local groups = " " .. vim.trim(vim.fn.system({ "id", "-nG", vim.env.USER or vim.fn.system("id -un"):gsub("%s+$", "") })) .. " "
    ok(groups:find(" dialout ", 1, true) or groups:find(" uucp ", 1, true), "usuário entrou no grupo da porta serial", groups)
  else
    ok(DC.found(t) ~= nil, "DevCheck encontra: " .. label(t))
  end
end
-- 4) e o <leader>E consegue chamar o script
local cmd, why = require("custom.codigo.placas").cmd({ "ajuda" })
local res = cmd and vim.system(cmd, { text = true }):wait()
ok(res and res.code == 0 and res.stdout:find("esp novo", 1, true), "o Neovim roda o script esp (" .. (cmd and cmd[1] or "?") .. ")", why or (res and res.stderr))

io.stdout:write(("\n%d ok, %d falha(s) · DevCheck das placas (%s)\n"):format(pass, fail, DC.os))
os.exit(fail > 0 and 1 or 0)
