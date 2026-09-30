-- ESP32 (lua/custom/codigo/esp.lua + script ~/.local/bin/esp)
local H = ...
local ok, section, tmp, user, ESC = H.ok, H.section, H.tmp, H.user, H.ESC
local E = require("custom.codigo.esp")
local cwd0 = vim.fn.getcwd() -- run.lua carrega as áreas por caminho relativo

section("ESP32: nome do projeto")
ok(E.valid_name("blink"), "nome simples")
ok(E.valid_name("meu_robo-2"), "letras, números, _ e -")
ok(not E.valid_name(""), "vazio recusado")
ok(not E.valid_name("a b"), "espaço recusado")
ok(not E.valid_name("-x"), "começar com - recusado")
ok(not E.valid_name("a/b"), "barra recusada")

section("ESP32: raiz e troca de buffers ao renomear")
local base = tmp .. "/esp"
vim.fn.mkdir(base .. "/velho/src", "p")
vim.fn.writefile({ "[env:esp32dev]" }, base .. "/velho/platformio.ini")
vim.fn.writefile({ "void setup() {}" }, base .. "/velho/src/main.cpp")
vim.fn.mkdir(base .. "/ocupado", "p")
vim.cmd.cd(vim.fn.fnameescape(base .. "/velho"))
vim.cmd.edit(vim.fn.fnameescape(base .. "/velho/src/main.cpp"))
local velho = vim.fn.resolve(base .. "/velho")
ok(E.root() == velho or vim.fn.resolve(E.root() or "") == velho, "acha o platformio.ini acima do buffer", E.root())

-- validação: nome igual, já existente e inválido perguntam de novo; Esc cancela
local saved_bin = E.bin
E.bin = function()
  return "/bin/true"
end
local r = user({ "velho", "ocupado", "a b", ESC }, function()
  E.renomear()
end)
E.bin = saved_bin
ok(r.said("Mesmo nome") and r.said("Já existe") and r.said("Nome inválido"), "renomear: explica cada recusa", r.all())
ok(#r.prompts == 4 and r.prompts[1]:find("Novo nome"), "renomear: pergunta de novo até Esc", vim.inspect(r.prompts))
ok(vim.uv.fs_stat(base .. "/velho"), "Esc: nada foi renomeado")

-- mesmo fluxo do :Esp renomear: sai da pasta (o Windows não renomeia pasta em uso),
-- renomeia, move os buffers e volta para dentro do projeto novo
local root = E.root()
assert(root)
local new = vim.fs.normalize(vim.fs.dirname(root) .. "/novo")
local back = E.leave_project(root)
ok(not vim.startswith(vim.fs.normalize(vim.fn.getcwd()), vim.fs.normalize(root)), "sai da pasta antes de renomear", vim.fn.getcwd())
local renamed, rename_err = os.rename(root, new)
ok(renamed, "a pasta pode ser renomeada (no Windows, só fora dela)", rename_err)
E.move_buffers(root, new)
back(new)
-- normalizado: no Windows os caminhos vêm com "\" e a raiz com "/"
ok(vim.fs.normalize(vim.api.nvim_buf_get_name(0)):find("/novo/src/main.cpp$"), "buffer aponta para a pasta nova", vim.api.nvim_buf_get_name(0))
ok(vim.fs.normalize(vim.fn.getcwd()):find("/novo$"), ":cd foi para a pasta nova", vim.fn.getcwd())
vim.cmd.cd(vim.fn.fnameescape(cwd0)) -- as próximas áreas carregam por caminho relativo

section("ESP32: novo recusa pasta existente")
vim.cmd.cd(vim.fn.fnameescape(base)) -- o projeto novo é criado no cwd
r = user({ "ocupado", ESC }, function()
  E.novo()
end)
ok(r.said("Já existe"), "novo: nome ocupado é recusado", r.all())

-- script de verdade (só Linux, só se instalado): criar sem pio é recusado; renomear funciona sem pio
local bin = E.bin()
if bin and H.O.name == "Linux" then
  section("ESP32: script esp")
  local env = { PATH = "/usr/bin:/bin" } -- sem pio: renomear não gera compile_commands
  local res = vim.system({ bin, "renomear", base .. "/novo", "final" }, { text = true, env = env }):wait()
  ok(res.code == 0 and vim.uv.fs_stat(base .. "/final/platformio.ini"), "esp renomear <pasta> <novo>", res.stderr)
  local ini = vim.fn.readfile(base .. "/final/platformio.ini")
  ok(ini[1] == "; projeto: final", "nome gravado no platformio.ini", ini[1])
  res = vim.system({ bin, "renomear", base .. "/final", "ocupado" }, { text = true, env = env }):wait()
  ok(res.code ~= 0 and res.stderr:find("já existe"), "esp renomear recusa destino existente", res.stderr)
  res = vim.system({ bin, "novo", "x y" }, { text = true, cwd = base, env = env }):wait()
  ok(res.code ~= 0 and res.stderr:find("inválido"), "esp novo recusa nome inválido", res.stderr)
end
vim.cmd.cd(vim.fn.fnameescape(cwd0))
