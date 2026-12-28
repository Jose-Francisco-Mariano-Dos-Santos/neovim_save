-- macOS de verdade: o que o Homebrew instala mas não liga no PATH ("keg-only") tem de ser
-- achado depois. Instala pelo mesmo script do DevCheck e confere psql, mysql, java e cargo.
--
-- Instala programas neste Mac: só roda no CI (.github/workflows/macos.yml).
--   nvim -l tests/macos.lua
if not vim.env.CI or vim.fn.has("mac") == 0 then
  io.stdout:write("pulado: só no macOS do CI (instala programas de verdade)\n")
  return
end
local root =
  vim.fs.dirname(vim.fs.dirname(vim.fs.normalize(vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p"))))
vim.opt.runtimepath:prepend(root)
local DC = require("custom.manutencao.devcheck")
local O = require("custom.base.sistema_operacional")

local fails = 0
local function ok(cond, name, detail)
  fails = fails + (cond and 0 or 1)
  detail = vim.trim(tostring(detail or "")):gsub("%s+", " "):sub(1, 300)
  io.stdout:write((cond and "  ok    " or "  FALHA ") .. name .. " — " .. detail .. "\n")
  -- ::error/::notice viram anotações do Actions: dá para ler o resultado sem abrir o log
  io.stdout:write(("::%s title=%s::%s\n"):format(cond and "notice" or "error", name, detail))
  io.stdout:flush()
end

-- o PATH de um Mac comum: sem as ferramentas que o runner já traz
local prefix = vim.trim(vim.fn.system({ "brew", "--prefix" }))
local clean = table.concat({ prefix .. "/bin", "/usr/bin", "/bin", "/usr/sbin", "/sbin" }, ":")
vim.env.PATH = clean

local tools = {}
for _, g in ipairs(DC.groups) do
  for _, t in ipairs(g.tools) do
    tools[t.label or (type(t.bin) == "table" and t.bin[1] or t.bin)] = t
  end
end
local names = { "psql", "mysql", "java", "cargo" }

ok(vim.fn.executable("java") == 1, "o /usr/bin/java da Apple existe mesmo sem JDK", vim.fn.exepath("java"))
ok(DC.found(tools.java) == nil, "sem JDK: o java da Apple não conta como instalado", DC.found(tools.java))

local chosen = vim.tbl_map(function(n)
  return tools[n]
end, names)
local script = DC.install_script(chosen)
local file = vim.fn.tempname() .. ".sh"
vim.fn.writefile(vim.split(script, "\n"), file)
os.execute("bash " .. file .. " > " .. file .. ".log 2>&1")
local log = table.concat(vim.fn.readfile(file .. ".log"), "\n")
io.stdout:write(log .. "\n")
ok(
  log:find("==> pronto", 1, true),
  "o script do DevCheck instala os quatro",
  log:match("mas falhou:[^\n]*") or log:sub(-200)
)

for _, n in ipairs(names) do
  local found, off = DC.found(tools[n])
  ok(found, n .. ": achado depois de instalar", (found or "não achado") .. (off and (" em " .. off) or ""))
end

-- o Neovim (e os terminais que ele abre) usa de verdade
O.extend_path()
for _, cmd in ipairs({
  { "psql", "--version" },
  { "mysql", "--version" },
  { "java", "-version" },
  { "cargo", "--version" },
}) do
  local good, res = pcall(function()
    return vim.system(cmd, { text = true }):wait()
  end)
  ok(good and res.code == 0, cmd[1] .. ": roda pelo Neovim", good and (res.stdout .. res.stderr) or res)
end
io.stdout:write(("\n%d falha(s) · macOS\n"):format(fails))
os.exit(fails > 0 and 1 or 0)
