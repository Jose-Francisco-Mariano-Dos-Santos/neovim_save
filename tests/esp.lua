-- Placas: ESP32, Arduino… (lua/custom/codigo/placas.lua + script bin/esp)
local H = ...
local ok, section, tmp, user, ESC = H.ok, H.section, H.tmp, H.user, H.ESC
local E = require("custom.codigo.placas")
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
local saved_cmd = E.cmd
E.cmd = function(args)
  return vim.list_extend({ "true" }, args)
end
local r = user({ "velho", "ocupado", "a b", ESC }, function()
  E.renomear()
end)
E.cmd = saved_cmd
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

section("Placas: lista, ambientes e bibliotecas do platformio.ini")
ok(E.valid_board("nucleo_f103rb") and E.valid_board("esp32-s3-devkitc-1"), "ID de placa aceito")
ok(not E.valid_board("uno; rm -rf") and not E.valid_board(""), "ID de placa com espaço/símbolo ou vazio recusado")
local multi = base .. "/multi"
vim.fn.mkdir(multi .. "/src", "p")
vim.fn.writefile({
  "; projeto: multi",
  "[env:esp32dev]",
  "platform = espressif32",
  "lib_deps =",
  "    adafruit/DHT sensor library",
  "    ; comentário no meio",
  "    bblanchon/ArduinoJson@^7",
  "monitor_speed = 115200",
  "",
  "[env:uno]",
  "platform = atmelavr",
  "lib_deps = bblanchon/ArduinoJson@^7",
}, multi .. "/platformio.ini")
ok(vim.deep_equal(E.envs(multi), { "esp32dev", "uno" }), "envs: os [env] na ordem do arquivo", vim.inspect(E.envs(multi)))
ok(vim.deep_equal(E.envs(base .. "/nao-existe"), {}), "envs: sem platformio.ini devolve vazio")
ok(
  vim.deep_equal(E.libs(multi), { "adafruit/DHT sensor library", "bblanchon/ArduinoJson@^7" }),
  "libs: lib_deps em várias linhas e na mesma linha, sem repetir",
  vim.inspect(E.libs(multi))
)
local ports = E.parse_ports("/dev/ttyUSB0\tCP2102 USB to UART\n/dev/ttyACM0\t\n")
ok(#ports == 2 and ports[1].port == "/dev/ttyUSB0" and ports[1].desc == "CP2102 USB to UART" and ports[2].desc == "", "portas: porta e descrição", vim.inspect(ports))
for _, sub in ipairs(E.subcommands) do
  ok(type(E[sub]) == "function", ":Esp " .. sub .. " tem função")
end
local longest = 0
for _, b in ipairs(E.boards) do
  longest = math.max(longest, vim.fn.strdisplaywidth(("%-8s %s  [%s]"):format(b[2], b[3], b[1])))
end
ok(longest <= 60, "lista de placas: nenhuma linha passa de 60 colunas", longest)

-- o que iria para o terminal, sem abrir terminal; escolhas do projeto fora do projetos.json real
local saved = { term = E.term, state = E.state, save_state = E.save_state, bin = E.bin }
local calls, state = {}, {}
E.term = function(args, cwd, on_ok)
  calls[#calls + 1] = { args = args, cwd = cwd, on_ok = on_ok }
end
E.state = function(root)
  state[root] = state[root] or {}
  return state[root]
end
E.save_state = function() end
local function last()
  return calls[#calls] and table.concat(calls[#calls].args, " ") or ""
end

section("Placas: novo projeto escolhe a placa na lista")
vim.cmd.cd(vim.fn.fnameescape(base))
r = user({ "robo", "Arduino Uno" }, function()
  E.novo()
end)
ok(last() == "novo robo uno", "novo: placa da lista vira o ID do PlatformIO", last())
ok(r.prompts[2]:find("robo", 1, true), "novo: a pergunta da placa diz o projeto", r.prompts[2])
r = user({ "robo", "Outra", "a b", "nucleo_f103rb" }, function()
  E.novo()
end)
ok(r.said("Placa inválida") and last() == "novo robo nucleo_f103rb", "novo: “Outra…” pede o ID e recusa o inválido", r.all() .. " / " .. last())
local before = #calls
user({ "robo", ESC }, function()
  E.novo()
end)
ok(#calls == before, "novo: Esc na lista de placas não cria nada")
E.novo("direto")
ok(last() == "novo direto esp32dev", ":Esp novo <nome> usa a placa padrão", last())

section("Placas: importar sketch")
vim.fn.mkdir(base .. "/Pisca", "p")
vim.fn.writefile({ "void setup() {}", "void loop() {}" }, base .. "/Pisca/Pisca.ino")
vim.fn.writefile({ "void setup() {}" }, base .. "/meu sketch.ino")
r = user({ base .. "/naoexiste.ino", base .. "/velho.txt", ESC }, function()
  E.importar()
end)
ok(r.said("Arquivo não existe") and r.said("Não é um sketch"), "importar: explica arquivo que não existe e que não é .ino", r.all())
-- "Pisca" já existe (é a pasta do sketch): pergunta outro nome
r = user({ "ocupado", "pisca2", "Wemos" }, function()
  E.importar(base .. "/Pisca/Pisca.ino")
end)
ok(r.said("Já existe"), "importar: nome ocupado pergunta outro", r.all())
ok(last() == "importar " .. vim.fs.normalize(vim.fn.fnamemodify(base .. "/Pisca/Pisca.ino", ":p")) .. " d1_mini pisca2", "importar: sketch, placa e nome", last())
ok(not last():find("\\", 1, true), "importar: o caminho vai com “/” (o script é bash, também no Windows)", last())
r = user({ "meu_sketch" }, function()
  E.importar(base .. "/meu sketch.ino", "uno")
end)
ok(r.prompts[1] and last():find(" uno meu_sketch$"), "importar: nome com espaço pede um nome válido", last())

section("Placas: ambiente, porta e opções por projeto")
vim.cmd.cd(vim.fn.fnameescape(multi))
vim.cmd.edit(vim.fn.fnameescape(multi .. "/platformio.ini"))
local mroot = E.root()
assert(mroot)
E.build()
ok(last() == "build", "sem escolha: compila todas as placas", last())
r = user({ "uno" }, function()
  E.ambiente()
end)
ok(state[mroot].esp_env == "uno" and r.said("uno"), "ambiente: escolhe a placa do projeto", r.all())
E.build()
ok(last() == "build -e uno", "build usa a placa escolhida", last())
E.build("-v")
ok(last() == "build -e uno -v", "argumentos extras do :Esp vão depois", last())
-- gravar: mostra projeto e placa; várias placas sem escolha ou arquivo de fora → pergunta
do
  local chosen = state[mroot].esp_env
  local antes = #calls
  r = user({}, function()
    E.upload()
  end)
  ok(last() == "upload -e uno" and #r.prompts == 0 and r.said("multi") and r.said("uno"), "gravar diz o projeto e a placa", r.all())
  state[mroot].esp_env, antes = nil, #calls
  r = user({ ESC }, function()
    E.upload()
  end)
  ok(#calls == antes and (r.prompts[1] or ""):find("multi", 1, true), "várias placas e nenhuma escolhida: pergunta antes de gravar", r.prompts[1])
  user({ "uno" }, function()
    E.upload()
  end)
  ok(last() == "upload -e uno" and state[mroot].esp_env == nil, "a placa respondida vale só desta vez", last())
  state[mroot].esp_env = chosen
  vim.fn.writefile({ "x" }, base .. "/de-fora.txt")
  vim.cmd.edit(vim.fn.fnameescape(base .. "/de-fora.txt"))
  antes = #calls
  r = user({ "Não" }, function()
    E.upload()
  end)
  ok(#calls == antes and (r.prompts[1] or ""):find("não é deste projeto", 1, true), "arquivo de fora aberto: pergunta dizendo o projeto", r.prompts[1])
  vim.cmd.edit(vim.fn.fnameescape(multi .. "/platformio.ini"))
end
r = user({}, function()
  E.ambiente("naotem")
end)
ok(r.said("não tem a placa") and state[mroot].esp_env == "uno", "ambiente: placa que não existe é recusada", r.all())
state[mroot].esp_port = multi .. "/platformio.ini" -- qualquer caminho que existe
E.up()
ok(last() == "up -e uno --porta " .. multi .. "/platformio.ini", "up usa a placa e a porta escolhidas", last())
E.tamanho()
ok(last() == "tamanho -e uno", "tamanho não recebe porta", last())
state[mroot].esp_port = "/dev/ttyNAOEXISTE9"
r = user({}, function()
  E.monitor()
end)
ok(r.said("não está conectada") and last() == "monitor -e uno", "porta desconectada: o monitor avisa e usa a automática", r.all() .. " / " .. last())
-- gravar/apagar: a automática pode ser a OUTRA placa ligada
for _, acao in ipairs({ "upload", "up", "fs", "teste" }) do
  local antes = #calls
  r = user({ ESC }, function()
    E[acao]()
  end)
  ok(#calls == antes and (r.prompts[1] or ""):find("ttyNAOEXISTE9"), acao .. " com a porta desconectada: para e pergunta", last())
end
do
  local antes = #calls
  r = user({ "Sim", ESC }, function()
    E.apagar()
  end)
  ok(#calls == antes and #r.prompts == 2, "apagar a flash com a porta desconectada: para e pergunta", last())
end
user({ "automática" }, function()
  E.upload()
end)
ok(last() == "upload -e uno", "a pessoa escolheu a automática: grava", last())
user({}, function()
  E.porta("auto")
end)
ok(state[mroot].esp_port == nil, ":Esp porta auto volta para a automática")
state[mroot].esp_env = "sumiu"
r = user({}, function()
  E.build()
end)
ok(r.said("saiu do platformio.ini") and last() == "build" and state[mroot].esp_env == nil, "placa apagada do .ini: avisa e volta a todas", r.all())
r = user({ "Todas" }, function()
  state[mroot].esp_env = "uno"
  E.ambiente()
end)
ok(state[mroot].esp_env == nil, "ambiente: “Todas” limpa a escolha")
vim.cmd.cd(vim.fn.fnameescape(base .. "/ocupado"))
vim.cmd.enew()
r = user({}, function()
  E.ambiente()
  E.lib("listar")
  E.fs()
end)
ok(r.said("Fora de um projeto"), "fora de projeto: diz como criar um", r.all())
vim.cmd.cd(vim.fn.fnameescape(multi))
vim.cmd.edit(vim.fn.fnameescape(multi .. "/platformio.ini"))

local mon = vim.api.nvim_create_buf(false, true)
E.serial_terms = { mon }
r = user({}, function()
  E.parar()
end)
ok(r.said("porta está livre") and not vim.api.nvim_buf_is_valid(mon), "parar: fecha o terminal do monitor", r.all())
r = user({}, function()
  E.parar()
end)
ok(r.said("Nenhum monitor"), "parar: sem monitor aberto, avisa", r.all())

section("Placas: acrescentar placa, apagar flash e bibliotecas")
r = user({}, function()
  E.placa("uno")
end)
ok(r.said("já tem a placa"), "placa: repetida é recusada", r.all())
user({ "Pico W" }, function()
  E.placa()
end)
ok(last() == "placa rpipicow", "placa: escolhida na lista", last())
before = #calls
user({ "Não" }, function()
  E.apagar()
end)
user({ ESC }, function()
  E.apagar()
end)
ok(#calls == before, "apagar: “Não” e Esc não apagam nada")
r = user({ "Sim", "Todas" }, function()
  E.apagar()
end)
ok(last() == "apagar" and r.prompts[1]:find("TODA"), "apagar: só roda depois do Sim", last())
user({ "Remover", "DHT" }, function()
  E.lib()
end)
ok(last() == "lib remover adafruit/DHT sensor library", "lib: remover mostra as do lib_deps", last())
r = user({ "Instalar", "", "bblanchon/ArduinoJson" }, function()
  E.lib()
end)
ok(r.said("Nome vazio") and last() == "lib instalar bblanchon/ArduinoJson", "lib: instalar recusa nome vazio", r.all())
E.lib("buscar", "sensor", "dht")
ok(last() == "lib buscar sensor dht", ":Esp lib buscar <termo com espaço>", last())
r = user({}, function()
  E.lib("explodir")
end)
ok(r.said("não existe"), "lib: ação desconhecida é explicada", r.all())
E.placas()
ok(last() == "placas", ":Esp placas sem filtro lista as mais usadas", last())
E.placas("stm32")
ok(last() == "placas stm32", ":Esp placas <filtro>", last())
for k, v in pairs(saved) do
  E[k] = v
end
vim.cmd.cd(vim.fn.fnameescape(cwd0))

section("Placas: como o script é chamado em cada sistema")
local full, why_not = E.cmd({ "ajuda" })
if H.O.is_win then
  ok(E.bin() and vim.fn.filereadable(E.bin()) == 1, "Windows: acha o bin/esp da config (sem depender do PATH)", E.bin())
  if E.bash() then
    ok(full and full[1] == E.bash() and full[2] == E.bin() and full[3] == "ajuda", "Windows: roda pelo bash do Git", vim.inspect(full))
    ok(not E.bash():lower():find("system32", 1, true), "Windows: nunca o bash.exe do System32 (WSL)", E.bash())
  else
    ok(full == nil and why_not:find("DevCheck", 1, true), "Windows sem Git: diz como instalar o bash", why_not)
  end
else
  ok(full and full[1] == E.bin() and full[2] == "ajuda", "Linux/macOS: roda o script direto", vim.inspect(full))
  ok(vim.fn.executable(H.root .. "/bin/esp") == 1, "bin/esp da config é executável")
end

-- script de verdade, nos três sistemas (no Windows, pelo bash do Git): criar sem pio
-- é recusado; renomear funciona sem pio. PATH sem o pio de verdade da máquina.
local bin = E.cmd({}) and E.bin()
local sep = H.O.is_win and ";" or ":"
local function path_with(first)
  local rest = H.O.is_win and vim.env.PATH or "/usr/bin:/bin"
  return first and (first .. sep .. rest) or rest
end
local has_pio = H.O.is_win and vim.fn.executable("pio") == 1 -- no Windows não dá para tirar o pio do PATH
if bin and not has_pio then
  section("ESP32: script esp")
  local env = { PATH = path_with() } -- sem pio: renomear não gera compile_commands
  local res = vim.system(E.cmd({ "renomear", base .. "/novo", "final" }), { text = true, env = env }):wait()
  ok(res.code == 0 and vim.uv.fs_stat(base .. "/final/platformio.ini"), "esp renomear <pasta> <novo>", res.stderr)
  local ini = vim.fn.readfile(base .. "/final/platformio.ini")
  ok(ini[1] == "; projeto: final", "nome gravado no platformio.ini", ini[1])
  res = vim.system(E.cmd({ "renomear", base .. "/final", "ocupado" }), { text = true, env = env }):wait()
  ok(res.code ~= 0 and res.stderr:find("já existe"), "esp renomear recusa destino existente", res.stderr)
  res = vim.system(E.cmd({ "novo", "x y" }), { text = true, cwd = base, env = env }):wait()
  ok(res.code ~= 0 and res.stderr:find("inválido"), "esp novo recusa nome inválido", res.stderr)
  -- projeto sem a marca "; projeto:" (feito à mão): o nome entra na 1ª linha (sem o sed -i, diferente no macOS)
  vim.fn.mkdir(base .. "/manual", "p")
  vim.fn.writefile({ "[env:uno]", "board = uno" }, base .. "/manual/platformio.ini")
  res = vim.system(E.cmd({ "renomear", base .. "/manual", "manual2" }), { text = true, env = env }):wait()
  ini = vim.fn.filereadable(base .. "/manual2/platformio.ini") == 1 and vim.fn.readfile(base .. "/manual2/platformio.ini") or {}
  ok(res.code == 0 and ini[1] == "; projeto: manual2" and ini[2] == "[env:uno]" and #ini == 3, "esp renomear em projeto feito à mão: põe o nome sem perder o resto", res.stderr .. vim.inspect(ini))

  section("Placas: script esp com um pio de mentira")
  -- o pio falso só anota como foi chamado (nada é baixado nem gravado em placa)
  local fake, log = tmp .. "/fakebin", tmp .. "/pio.log"
  vim.fn.mkdir(fake, "p")
  vim.fn.writefile({
    "#!/usr/bin/env bash",
    'echo "$*" >>"$PIO_LOG"',
    'case "$1 $2" in',
    '  "boards --json-output")',
    '    case "$3" in',
    [[      nucleo_f103rb) echo '[{"id":"nucleo_f103rb","platform":"ststm32","frameworks":["arduino","stm32cube"]},{"id":"nucleo_f103rb_x","platform":"errada","frameworks":["arduino"]}]' ;;]],
    [[      semarduino) echo '[{"id":"semarduino","platform":"nordicnrf52","frameworks":["zephyr"]}]' ;;]],
    "      *) echo '[]' ;;",
    "    esac ;;",
    "esac",
  }, fake .. "/pio")
  vim.fn.setfperm(fake .. "/pio", "rwxr-xr-x")
  local work = base .. "/script"
  vim.fn.mkdir(work, "p")
  local penv = { PATH = path_with(fake), PIO_LOG = log }
  local function esp(args, cwd)
    vim.fn.delete(log)
    local out = vim.system(E.cmd(args), { text = true, cwd = cwd or work, env = penv }):wait()
    out.pio = vim.fn.filereadable(log) == 1 and vim.fn.readfile(log) or {}
    return out
  end
  local function slurp(path)
    return vim.fn.filereadable(path) == 1 and table.concat(vim.fn.readfile(path), "\n") or ""
  end

  -- importar: um main.cpp na pasta do sketch não toma o lugar dele
  local sk = base .. "/sketchs/pisca"
  vim.fn.mkdir(sk, "p")
  vim.fn.writefile({ "void setup() {}", "// SKETCH" }, sk .. "/pisca.ino")
  vim.fn.writefile({ "// OUTRO" }, sk .. "/main.cpp")
  res = esp({ "importar", sk .. "/pisca.ino", "uno", "p_pisca" })
  ok(slurp(work .. "/p_pisca/src/main.cpp"):find("SKETCH", 1, true), "importar: src/main.cpp é o sketch", slurp(work .. "/p_pisca/src/main.cpp"))
  ok(slurp(work .. "/p_pisca/src/main_da_pasta.cpp"):find("OUTRO", 1, true) and res.stderr:find("main_da_pasta", 1, true), "importar: o main.cpp da pasta vai com outro nome, e avisa", res.stderr)
  -- pasta com outro nome: leva o que o sketch inclui e diz o que ficou
  local dl = base .. "/sketchs/Meus Downloads"
  vim.fn.mkdir(dl, "p")
  vim.fn.writefile({ '#include "motor.h"', "void setup() {}" }, dl .. "/robo.ino")
  vim.fn.writefile({ '#include "pinos.h"' }, dl .. "/motor.h")
  vim.fn.writefile({ "// motor" }, dl .. "/motor.cpp")
  vim.fn.writefile({ "#define P 2" }, dl .. "/pinos.h")
  vim.fn.writefile({ "// nada a ver" }, dl .. "/outro.h")
  res = esp({ "importar", dl .. "/robo.ino", "uno", "p_robo" })
  local src = work .. "/p_robo/src/"
  ok(vim.uv.fs_stat(src .. "motor.h") and vim.uv.fs_stat(src .. "motor.cpp") and vim.uv.fs_stat(src .. "pinos.h"), "importar de pasta com outro nome: leva os .h incluídos", res.stderr)
  ok(not vim.uv.fs_stat(src .. "outro.h") and res.stderr:find("ficaram", 1, true) and res.stderr:find("outro.h", 1, true), "importar: diz o que ficou para trás", res.stderr)

  -- gravar sem porta serial: ST-Link e Wi-Fi podem; as outras mostram o diagnóstico
  if not H.O.is_win and vim.fn.glob("/dev/ttyUSB*") == "" and vim.fn.glob("/dev/ttyACM*") == "" then
    vim.fn.writefile({
      "#!/usr/bin/env bash",
      'case "$*" in "project config"*) cat platformio.json ;; *) echo "$*" >>"$PIO_LOG" ;; esac',
    }, fake .. "/pio-conf")
    local plain = vim.fn.readfile(fake .. "/pio")
    vim.fn.writefile(vim.fn.readfile(fake .. "/pio-conf"), fake .. "/pio")
    local function up(options, sub)
      local dir = base .. "/semporta"
      vim.fn.mkdir(dir, "p")
      vim.fn.writefile({ "[env:x]" }, dir .. "/platformio.ini")
      vim.fn.writefile({ vim.json.encode({ { "platformio", {} }, { "env:x", options } }) }, dir .. "/platformio.json")
      return esp({ sub or "upload" }, dir)
    end
    res = up({ { "platform", "ststm32@^17" }, { "board", "bluepill_f103c8" } })
    ok(res.code == 0 and res.pio[1] == "run -t upload", "STM32 grava por ST-Link sem porta serial", res.stdout .. res.stderr)
    res = up({ { "platform", "espressif32" }, { "upload_port", "192.168.0.50" } })
    ok(res.code == 0 and res.pio[1] == "run -t upload", "ESP32 por Wi-Fi (upload_port com IP) grava sem porta serial", res.stdout .. res.stderr)
    res = up({ { "platform", "atmelavr" }, { "upload_protocol", "usbasp" } })
    ok(res.code == 0, "Arduino com USBasp grava sem porta serial", res.stdout .. res.stderr)
    res = up({ { "platform", "espressif32" } })
    ok(res.code ~= 0 and #res.pio == 0 and res.stdout:find("nenhuma placa", 1, true), "ESP32 comum sem porta: continua no diagnóstico", res.stdout)
    res = up({ { "platform", "ststm32" }, { "upload_protocol", "serial" } })
    ok(res.code ~= 0 and res.stdout:find("nenhuma placa", 1, true), "STM32 com upload_protocol=serial: precisa da porta", res.stdout)
    -- grupo da porta serial no Arch
    vim.fn.writefile({ "#!/bin/sh", '[ "$2" = uucp ] && echo "uucp:x:14:" || exit 2' }, fake .. "/getent")
    vim.fn.writefile({ "#!/bin/sh", "echo users" }, fake .. "/id")
    vim.fn.setfperm(fake .. "/getent", "rwxr-xr-x")
    vim.fn.setfperm(fake .. "/id", "rwxr-xr-x")
    if H.O.is_linux then
      res = esp({ "portas" })
      ok(res.stdout:find("usermod -aG uucp", 1, true) and not res.stdout:find("dialout", 1, true), "Arch: o grupo da porta serial é o uucp", res.stdout)
    end
    vim.fn.delete(fake .. "/getent")
    vim.fn.delete(fake .. "/id")
    vim.fn.writefile(plain, fake .. "/pio")
  end

  -- a lista do Neovim e a do script são a mesma
  res = esp({ "placas-conhecidas" })
  local known = {}
  for line in res.stdout:gmatch("[^\n]+") do
    local platform, id = line:match("^(%S+) (%S+)$")
    known[id] = platform
  end
  local same = vim.tbl_count(known) == #E.boards
  for _, b in ipairs(E.boards) do
    same = same and known[b[1]] ~= nil
  end
  ok(same, "M.boards tem as mesmas placas do script", res.stdout)

  local expect = {
    { "p_esp32", "esp32dev", "espressif32", "esp32_exception_decoder", true },
    { "p_8266", "nodemcuv2", "espressif8266", "esp8266_exception_decoder", true },
    { "p_uno", "uno", "atmelavr", false, false },
    { "p_pico", "pico", "raspberrypi", false, false },
    { "p_stm", "nucleo_f103rb", "ststm32", false, false }, -- fora da lista: pergunta ao pio
  }
  for _, e in ipairs(expect) do
    local name, board, platform, decoder, xtensa = unpack(e)
    res = esp({ "novo", name, board })
    local ini, clangd, main = slurp(work .. "/" .. name .. "/platformio.ini"), slurp(work .. "/" .. name .. "/.clangd"), slurp(work .. "/" .. name .. "/src/main.cpp")
    ok(res.code == 0 and ini:find("platform = " .. platform, 1, true) and ini:find("[env:" .. board .. "]", 1, true), board .. ": plataforma " .. platform, res.stderr .. ini)
    ok((ini:find("exception_decoder", 1, true) ~= nil) == (decoder ~= false) and (not decoder or ini:find(decoder, 1, true)), board .. ": decodificador de exceção só onde existe", ini)
    ok((clangd:find("-mlongcalls", 1, true) ~= nil) == xtensa, board .. ": .clangd com as flags do compilador certo", clangd)
    ok((main:find("#define LED_BUILTIN 2", 1, true) ~= nil) == (platform == "espressif32") and main:find("#include <Arduino.h>", 1, true), board .. ": main.cpp", main)
  end
  res = esp({ "novo", "p_nada", "naoexiste" })
  ok(res.code ~= 0 and res.stderr:find("não existe") and not vim.uv.fs_stat(work .. "/p_nada"), "placa que não existe: erro e nenhuma pasta criada", res.stderr)
  res = esp({ "novo", "p_zephyr", "semarduino" })
  ok(res.code ~= 0 and res.stderr:find("framework Arduino") and not vim.uv.fs_stat(work .. "/p_zephyr"), "placa sem Arduino: erro que diz o que ela tem", res.stderr)

  local proj = work .. "/p_esp32"
  res = esp({ "placa", "uno" }, proj)
  local ini = slurp(proj .. "/platformio.ini")
  ok(res.code == 0 and ini:find("[env:uno]", 1, true) and ini:find("platform = atmelavr", 1, true) and ini:find("[env:esp32dev]", 1, true), "esp placa acrescenta o [env] sem apagar o outro", res.stderr .. ini)
  res = esp({ "placa", "uno" }, proj)
  ok(res.code ~= 0 and res.stderr:find("já tem"), "esp placa recusa repetida", res.stderr)
  res = esp({ "ambientes" }, proj .. "/src")
  ok(res.stdout == "esp32dev\nuno\n", "esp ambientes (de dentro de src/)", res.stdout)

  res = esp({ "build", "-e", "uno" }, proj)
  ok(res.pio[1] == "run -e uno", "build -e → pio run -e", vim.inspect(res.pio))
  res = esp({ "up", "-e", "uno", "--porta", "/dev/ttyX" }, proj)
  ok(res.pio[1] == "run -e uno -t upload --upload-port /dev/ttyX" and res.pio[2] == "device monitor -e uno --port /dev/ttyX", "up: placa e porta vão para o upload e para o monitor", vim.inspect(res.pio))
  res = esp({ "tamanho" }, proj)
  ok(res.pio[1] == "run -t size", "tamanho → pio run -t size", vim.inspect(res.pio))
  res = esp({ "limpar" }, proj)
  ok(res.pio[1] == "run -t clean", "limpar → pio run -t clean", vim.inspect(res.pio))
  res = esp({ "apagar", "--porta", "/dev/ttyX" }, proj)
  ok(res.pio[1] == "run -t erase --upload-port /dev/ttyX", "apagar → pio run -t erase", vim.inspect(res.pio))
  res = esp({ "fs", "--porta", "/dev/ttyX" }, proj)
  ok(res.code ~= 0 and res.stderr:find("data/") and #res.pio == 0, "fs sem a pasta data/: explica e não chama o pio", res.stderr)
  vim.fn.mkdir(proj .. "/data", "p")
  res = esp({ "fs", "--porta", "/dev/ttyX" }, proj)
  ok(res.pio[1] == "run -t uploadfs --upload-port /dev/ttyX", "fs → pio run -t uploadfs", vim.inspect(res.pio))
  res = esp({ "teste" }, proj)
  ok(res.code ~= 0 and res.stderr:find("sem testes"), "teste sem a pasta test/: explica", res.stderr)
  res = esp({ "lib", "instalar", "adafruit/DHT", "sensor", "library" }, proj)
  ok(res.pio[1] == "pkg install -l adafruit/DHT sensor library" and res.pio[2] == "run -t compiledb -s", "lib instalar: instala e refaz o compile_commands.json", vim.inspect(res.pio))
  res = esp({ "lib", "remover", "DHT" }, proj)
  ok(res.pio[1] == "pkg uninstall -l DHT", "lib remover", vim.inspect(res.pio))
  res = esp({ "lib" }, proj)
  ok(res.code ~= 0 and res.stderr:find("buscar"), "lib sem ação mostra o uso", res.stderr)
  res = esp({ "build", "-e" }, proj)
  ok(res.code ~= 0 and res.stderr:find("faltou"), "-e sem nome é explicado", res.stderr)
  res = esp({ "build" }, work)
  ok(res.code ~= 0 and res.stderr:find("platformio.ini"), "fora de projeto: erro que diz como criar", res.stderr)

  -- importar: pasta do sketch com outro arquivo de código e a pasta data/
  local sk = work .. "/Sensor"
  vim.fn.mkdir(sk .. "/data", "p")
  vim.fn.writefile({ "#include \"util.h\"", "void setup() {}", "void loop() {}" }, sk .. "/Sensor.ino")
  vim.fn.writefile({ "int soma(int a, int b);" }, sk .. "/util.h")
  vim.fn.writefile({ "<h1>oi</h1>" }, sk .. "/data/index.html")
  res = esp({ "importar", "Sensor/Sensor.ino", "uno", "sensor_pio" })
  local main = vim.fn.filereadable(work .. "/sensor_pio/src/main.cpp") == 1 and vim.fn.readfile(work .. "/sensor_pio/src/main.cpp") or {}
  ok(res.code == 0 and main[1] == "#include <Arduino.h>" and main[3] == '#include "util.h"', "importar: põe o #include <Arduino.h> que a IDE punha sozinha", res.stderr .. vim.inspect(main))
  ok(vim.uv.fs_stat(work .. "/sensor_pio/src/util.h") and vim.uv.fs_stat(work .. "/sensor_pio/data/index.html"), "importar: leva os outros arquivos do sketch e a pasta data/")
  ok(slurp(work .. "/sensor_pio/platformio.ini"):find("platform = atmelavr", 1, true), "importar: placa escolhida")
  vim.fn.writefile({ "  #include <Arduino.h>", "void setup() {}", "void loop() {}" }, work .. "/ja.ino")
  res = esp({ "importar", "ja.ino" })
  main = vim.fn.filereadable(work .. "/ja/src/main.cpp") == 1 and vim.fn.readfile(work .. "/ja/src/main.cpp") or {}
  ok(res.code == 0 and #main == 3, "importar: não repete o #include que já existe", vim.inspect(main))
  res = esp({ "importar", "ja.ino" })
  ok(res.code ~= 0 and res.stderr:find("já existe"), "importar: não sobrescreve projeto que já existe", res.stderr)
  res = esp({ "importar", "util.txt" })
  ok(res.code ~= 0, "importar: recusa o que não é .ino", res.stderr)

  res = esp({ "placas" })
  ok(res.code == 0 and res.stdout:find("megaatmega2560") and #res.pio == 0, "esp placas sem filtro: lista própria, sem chamar o pio", res.stdout)
  res = esp({ "ajuda" })
  ok(res.stdout:find("esp importar") and res.stdout:find("esp clangd") and not res.stdout:find("set %-euo"), "esp ajuda mostra o cabeçalho inteiro", res.stdout)
end
vim.cmd.cd(vim.fn.fnameescape(cwd0))
