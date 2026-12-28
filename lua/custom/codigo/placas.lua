------------------------------------------------------------------
-- Placas (PlatformIO, sem interface gráfica): <leader>E / :Esp
-- ESP32, ESP8266, Arduino (Uno, Nano, Mega…), Pico, STM32, Teensy.
--
-- Toda a lógica fica no script bin/esp desta config (~/.local/bin/esp é um
-- link para ele; também usado no terminal). Este módulo só pergunta o que
-- falta, abre o terminal e, depois de renomear, leva os buffers e o :cd
-- para a pasta nova.
--
-- Por projeto (no projetos.json do runner): `esp_env` = placa escolhida
-- quando o platformio.ini tem vários [env], `esp_port` = porta serial fixa.
--
-- clangd: o `esp` gera compile_commands.json + .clangd em cada projeto, e o
-- --query-driver está no cmd do clangd (lua/plugins/codigo.lua).
------------------------------------------------------------------
local M = {}
local uv = vim.uv
local ui = require("custom.base.avisos_e_perguntas")
local O = require("custom.base.sistema_operacional")
local notify = ui.notifier("Placas", { id = "custom_esp" })

M.subcommands = {
  "novo",
  "importar",
  "renomear",
  "build",
  "upload",
  "monitor",
  "up",
  "parar",
  "ambiente",
  "porta",
  "placa",
  "lib",
  "fs",
  "tamanho",
  "teste",
  "limpar",
  "apagar",
  "atualizar",
  "portas",
  "placas",
  "clangd",
}
M.default_board = "esp32dev"

--- placas mais usadas: { id, família, nome } (a mesma lista do script: PLACAS)
M.boards = {
  { "esp32dev", "ESP32", "ESP32 DevKit (a mais comum)" },
  { "esp32-s3-devkitc-1", "ESP32", "ESP32-S3 DevKitC" },
  { "esp32-c3-devkitm-1", "ESP32", "ESP32-C3 DevKitM" },
  { "esp32cam", "ESP32", "ESP32-CAM" },
  { "nodemcuv2", "ESP8266", "NodeMCU (ESP8266)" },
  { "d1_mini", "ESP8266", "Wemos D1 mini" },
  { "esp01_1m", "ESP8266", "ESP-01 (1 MB)" },
  { "uno", "Arduino", "Arduino Uno" },
  { "nanoatmega328", "Arduino", "Arduino Nano" },
  { "nanoatmega328new", "Arduino", "Arduino Nano (bootloader novo)" },
  { "megaatmega2560", "Arduino", "Arduino Mega 2560" },
  { "leonardo", "Arduino", "Arduino Leonardo" },
  { "micro", "Arduino", "Arduino Micro" },
  { "pro16MHzatmega328", "Arduino", "Arduino Pro Mini 5V" },
  { "due", "Arduino", "Arduino Due" },
  { "pico", "Pico", "Raspberry Pi Pico" },
  { "rpipicow", "Pico", "Raspberry Pi Pico W" },
  { "bluepill_f103c8", "STM32", "STM32 Blue Pill" },
  { "nucleo_f401re", "STM32", "STM32 Nucleo F401RE" },
  { "teensy40", "Teensy", "Teensy 4.0" },
  { "teensy41", "Teensy", "Teensy 4.1" },
}

--- caminho do script: PATH, ~/.local/bin ou o bin/esp desta config (máquina nova)
function M.bin()
  local here = vim.fs.normalize(debug.getinfo(1, "S").source:sub(2))
  local own = here:gsub("/lua/custom/codigo/placas%.lua$", "/bin/esp")
  if O.is_win then -- script bash não é "executável" no Windows: quem roda é o bash (M.cmd)
    return vim.fn.filereadable(own) == 1 and own or nil
  end
  local p = vim.fn.exepath("esp")
  if p ~= "" then
    return p
  end
  for _, c in ipairs({ vim.fn.expand("~/.local/bin/esp"), own }) do
    if vim.fn.executable(c) == 1 then
      return c
    end
  end
end

--- Windows: o bash do Git (entende C:/...). O bash.exe do System32 é o WSL,
--- que não enxerga o PlatformIO nem as portas COM do Windows.
---@return string?
function M.bash()
  local found = {}
  local git = vim.fn.exepath("git")
  if git ~= "" then
    local dir = vim.fs.dirname(vim.fs.normalize(git))
    for _ = 1, 3 do -- Git/cmd/git.exe, Git/bin/git.exe ou Git/mingw64/bin/git.exe
      found[#found + 1] = dir .. "/bin/bash.exe"
      dir = vim.fs.dirname(dir)
    end
  end
  for _, var in ipairs({ "ProgramFiles", "ProgramFiles(x86)", "LocalAppData" }) do
    local base = vim.env[var]
    if base then
      found[#found + 1] = vim.fs.normalize(base) .. (var == "LocalAppData" and "/Programs" or "") .. "/Git/bin/bash.exe"
    end
  end
  for _, c in ipairs(found) do
    if vim.fn.executable(c) == 1 then
      return c
    end
  end
end

--- comando completo de `esp <args>`: no Windows vai pelo bash do Git → lista, ou nil e o motivo
---@param args string[]
---@return string[]?, string?
function M.cmd(args)
  local bin = M.bin()
  if not bin then
    return nil, "Script `esp` não encontrado (bin/esp da config do Neovim)"
  end
  if not O.is_win then
    return vim.list_extend({ bin }, args)
  end
  local bash = M.bash()
  if not bash then
    return nil, "O script `esp` precisa do bash do Git para Windows. Instale com :DevCheck (ou: winget install Git.Git)"
  end
  return vim.list_extend({ bash, bin }, args)
end

--- mesma regra do script para o ID da placa
---@return boolean, string?
function M.valid_board(id)
  if id:match("^[%w_%-]+$") then
    return true
  end
  return false, "Placa inválida: “" .. id .. "” — veja os nomes com :Esp placas <filtro>"
end

--- mesma regra do script: letras, números, _ e -, sem começar com -
---@return boolean, string?
function M.valid_name(name)
  if name == "" then
    return false, "Nome vazio: digite um nome para o projeto"
  end
  if not name:match("^[%w_][%w_%-]*$") then
    return false, "Nome inválido: use letras, números, _ ou - (sem espaço, sem começar com -)"
  end
  return true
end

--- pasta com platformio.ini acima do buffer (ou do cwd)
---@return string?
function M.root(buf)
  return vim.fs.root(buf or 0, "platformio.ini") or vim.fs.root(vim.fn.getcwd(), "platformio.ini")
end

local function need_bin()
  local cmd, why = M.cmd({})
  if not cmd then
    notify(why, vim.log.levels.ERROR)
  end
  return cmd ~= nil
end

local function need_root()
  local root = M.root()
  if not root then
    notify("Fora de um projeto de placa (sem platformio.ini). Crie um com <leader>En ou :Esp novo", vim.log.levels.WARN)
  end
  return root
end

---------------------------------------------------------------
-- Escolhas guardadas por projeto, ambientes e lista de placas
---------------------------------------------------------------
---@return {esp_env?:string, esp_port?:string}
function M.state(root)
  return require("custom.codigo.executar_projeto").settings(root)
end

function M.save_state()
  require("custom.codigo.executar_projeto").save_settings()
end

--- placas ([env:...]) do platformio.ini, na ordem do arquivo
---@return string[]
function M.envs(root)
  local out = {}
  local f = io.open(root .. "/platformio.ini")
  if f then
    for line in f:lines() do
      out[#out + 1] = line:match("^%[env:([^%]]+)%]")
    end
    f:close()
  end
  return out
end

--- placas do default_envs ([platformio]): só elas são usadas quando nenhuma foi escolhida
---@return string[]
function M.default_envs(root)
  local out, section, inside = {}, nil, false
  local f = io.open(root .. "/platformio.ini")
  if not f then
    return out
  end
  for line in f:lines() do
    line = line:gsub("%s*[;#].*$", "")
    section = line:match("^%[([^%]]+)%]") or section
    local first = section == "platformio" and line:match("^default_envs%s*=%s*(.*)$")
    inside = first ~= nil and first ~= false or (inside and line:match("^%s+%S") ~= nil)
    if inside then
      for env in (first or line):gmatch("[^,%s]+") do
        out[#out + 1] = env
      end
    end
  end
  f:close()
  return out
end

--- o arquivo aberto é de fora de `root`? (o projeto veio da pasta atual do Neovim)
function M.foreign(root)
  local file = vim.api.nvim_buf_get_name(0)
  if file == "" or vim.bo.buftype ~= "" then
    return false
  end
  local function real(p)
    return vim.fs.normalize(uv.fs_realpath(p) or p)
  end
  return vim.fs.relpath(real(root), real(file)) == nil
end

--- "blink" (~/projetos/blink)
local function project_label(root)
  return ("“%s” (%s)"):format(vim.fs.basename(root), vim.fn.fnamemodify(root, ":~"))
end

--- Antes de gravar/apagar: mostra projeto e placa. Pergunta quando dá para errar: arquivo
--- aberto de fora do projeto, ou várias placas e nenhuma escolhida. cb(placa só desta vez | nil)
function M.confirm_target(root, what, cb)
  local chosen = M.state(root).esp_env
  local envs = M.envs(root)
  chosen = chosen and vim.tbl_contains(envs, chosen) and chosen or nil
  local defaults = M.default_envs(root)
  local targets = chosen and { chosen } or (#defaults > 0 and defaults or envs)
  local foreign = M.foreign(root) and "O arquivo aberto não é deste projeto. " or ""
  if #targets > 1 then
    local items = vim.list_extend(vim.deepcopy(targets), { "" }) -- "" = todas
    return ui.select(
      items,
      ("%s%s %s: em qual placa? (<leader>Ee fixa a escolha)"):format(foreign, what, project_label(root)),
      function(e)
        return e ~= "" and e or ("Todas, uma depois da outra: " .. table.concat(targets, ", "))
      end,
      function(e)
        cb(e ~= "" and e or nil)
      end
    )
  end
  local text = ("%s %s na placa %s"):format(what, project_label(root), targets[1] or "?")
  if foreign ~= "" then
    return ui.ask_yes(foreign .. text .. "?", function()
      cb(nil)
    end, true)
  end
  notify(text)
  cb(nil)
end

--- bibliotecas do lib_deps (todas as placas do projeto, sem repetir)
---@return string[]
function M.libs(root)
  local out, seen, inside = {}, {}, false
  local function add(v)
    v = vim.trim(v)
    if v ~= "" and not seen[v] then
      seen[v] = true
      out[#out + 1] = v
    end
  end
  local f = io.open(root .. "/platformio.ini")
  if f then
    for line in f:lines() do
      local first = line:match("^lib_deps%s*=%s*(.*)$")
      if first then
        inside = true
        add(first)
      elseif line:match("^%s*[;#]") or line:match("^%s*$") then
        -- comentário ou linha vazia: não é biblioteca
        inside = inside and line:match("^%s*$") == nil
      elseif inside and line:match("^%s") then
        add(line)
      else
        inside = false
      end
    end
    f:close()
  end
  return out
end

--- opções do script com o que foi escolhido para o projeto: -e <placa> e
--- --porta <porta>. Escolha que deixou de existir é ignorada (com aviso).
--- want.port_ok: a porta já foi conferida (M.with_port) · want.only: placa só desta vez
---@param want {env?:boolean, port?:boolean, port_ok?:boolean, only?:string}
---@return string[]
function M.options(root, want)
  local s, out = M.state(root), {}
  if want.only then
    vim.list_extend(out, { "-e", want.only })
  elseif want.env and s.esp_env then
    if vim.tbl_contains(M.envs(root), s.esp_env) then
      vim.list_extend(out, { "-e", s.esp_env })
    else
      notify(
        "A placa “" .. s.esp_env .. "” saiu do platformio.ini: usando todas. Escolha outra com <leader>Ee",
        vim.log.levels.WARN
      )
      s.esp_env = nil
      M.save_state()
    end
  end
  if want.port and s.esp_port then
    if want.port_ok or uv.fs_stat(s.esp_port) then
      vim.list_extend(out, { "--porta", s.esp_port })
    else
      notify(
        "A porta " .. s.esp_port .. " não está conectada: usando a automática. Troque com <leader>Eo",
        vim.log.levels.WARN
      )
    end
  end
  return out
end

--- escolhe a placa numa lista (as mais usadas + digitar o ID); cb(id)
function M.pick_board(prompt, cb)
  local items = vim.list_extend({}, M.boards)
  items[#items + 1] = { other = true }
  ui.select(items, prompt, function(b)
    if b.other then
      return "Outra… (digitar o nome; lista: :Esp placas <filtro>)"
    end
    return ("%-8s %s  [%s]"):format(b[2], b[3], b[1])
  end, function(b)
    if not b.other then
      return cb(b[1])
    end
    ui.input_valid("Nome da placa no PlatformIO (ex.: nucleo_f103rb): ", "", M.valid_board, cb)
  end)
end

--- terminais do monitor/up: seguram a porta serial até o M.parar
M.serial_terms = {}

--- roda `esp <args>` no terminal de baixo; on_ok() se terminar com sucesso
function M.term(args, cwd, on_ok)
  if not need_bin() then
    return
  end
  require("custom.codigo.executar_projeto").save_files(cwd)
  local cmd = M.cmd(args)
  local win = Snacks.terminal.open(cmd, {
    cwd = cwd,
    auto_close = false,
    win = { position = "bottom", height = 0.35, title = " esp " .. table.concat(args, " ") .. " " },
  })
  if (args[1] == "monitor" or args[1] == "up") and win and win.buf then
    table.insert(M.serial_terms, win.buf)
  end
  if on_ok and win and win.buf then
    vim.api.nvim_create_autocmd("TermClose", {
      buffer = win.buf,
      once = true,
      callback = function()
        if vim.v.event.status == 0 then
          vim.schedule(on_ok)
        end
      end,
    })
  end
end

---------------------------------------------------------------
-- Criar
---------------------------------------------------------------
--- :Esp novo [nome] [placa]; sem nome, pergunta. Cria em cwd.
function M.novo(name, board)
  local base = vim.fn.getcwd()
  local function check(v)
    local good, why = M.valid_name(v)
    if good and uv.fs_stat(base .. "/" .. v) then
      return false, "Já existe: “" .. v .. "” em " .. vim.fn.fnamemodify(base, ":~") .. ". Escolha outro nome"
    end
    return good, why
  end
  local function create(n, b)
    M.term({ "novo", n, b }, base, function()
      local dir = base .. "/" .. n
      vim.cmd.cd(vim.fn.fnameescape(dir))
      vim.cmd.edit(vim.fn.fnameescape(dir .. "/src/main.cpp"))
      notify("Projeto “" .. n .. "” criado. Grave na placa com <leader>Eg")
    end)
  end
  if name then
    local good, why = check(name)
    if not good then
      return notify(why, vim.log.levels.WARN)
    end
    return create(name, board or M.default_board)
  end
  ui.input_valid("Nome do projeto: ", "", check, function(n)
    M.pick_board("Placa do projeto “" .. n .. "”", function(b)
      create(n, b)
    end)
  end)
end

--- :Esp importar [sketch.ino] [placa]; sem arquivo, usa o .ino do buffer ou pergunta.
--- O projeto é criado em cwd, com o nome do sketch (pergunta outro se não servir).
function M.importar(file, board)
  local base = vim.fn.getcwd()
  local function check_file(v)
    v = vim.fn.expand(v)
    if not v:match("%.ino$") then
      return false, "Não é um sketch: escolha um arquivo .ino"
    end
    if vim.fn.filereadable(v) == 0 then
      return false, "Arquivo não existe: " .. v
    end
    return true
  end
  local function check_name(v)
    local good, why = M.valid_name(v)
    if good and uv.fs_stat(base .. "/" .. v) then
      return false, "Já existe: “" .. v .. "” em " .. vim.fn.fnamemodify(base, ":~") .. ". Escolha outro nome"
    end
    return good, why
  end
  local function create(ino, name, b)
    M.term({ "importar", ino, b, name }, base, function()
      local dir = base .. "/" .. name
      vim.cmd.cd(vim.fn.fnameescape(dir))
      vim.cmd.edit(vim.fn.fnameescape(dir .. "/src/main.cpp"))
      notify("Sketch importado em “" .. name .. "”. Bibliotecas: <leader>El · gravar: <leader>Eg")
    end)
  end
  local function with_file(v)
    local ino = vim.fs.normalize(vim.fn.fnamemodify(vim.fn.expand(v), ":p")) -- com "/": o script é bash
    local function with_name(name)
      if board then
        return create(ino, name, board)
      end
      M.pick_board("Placa do sketch “" .. name .. "”", function(b)
        create(ino, name, b)
      end)
    end
    local name = vim.fn.fnamemodify(ino, ":t:r")
    if check_name(name) then
      return with_name(name)
    end
    ui.input_valid("Nome do projeto: ", name:gsub("[^%w_%-]", "_"):gsub("^%-", "_"), check_name, with_name)
  end
  if file then
    local good, why = check_file(file)
    if not good then
      return notify(why, vim.log.levels.WARN)
    end
    return with_file(file)
  end
  local current = vim.api.nvim_buf_get_name(0)
  ui.input_valid(
    "Sketch da Arduino IDE (.ino): ",
    current:match("%.ino$") and current or "",
    check_file,
    with_file,
    { completion = "file" }
  )
end

---------------------------------------------------------------
-- Renomear
---------------------------------------------------------------
--- troca o caminho dos buffers de `old` para `new` e reabre (o clangd sobe na raiz nova)
function M.move_buffers(old, new)
  -- no Windows o nome do buffer vem com "\" e a raiz com "/": compara normalizado
  local norm = vim.fs.normalize
  old, new = norm(old), norm(new)
  for _, client in ipairs(vim.lsp.get_clients({ name = "clangd" })) do
    if client.root_dir and norm(client.root_dir) == old then
      client:stop()
    end
  end
  for _, b in ipairs(vim.api.nvim_list_bufs()) do
    local name = norm(vim.api.nvim_buf_get_name(b))
    if name == old or vim.startswith(name, old .. "/") then
      vim.api.nvim_buf_set_name(b, new .. name:sub(#old + 1))
      if vim.api.nvim_buf_is_loaded(b) and vim.bo[b].buftype == "" then
        vim.api.nvim_buf_call(b, function()
          vim.cmd("silent! edit!")
        end)
      end
    end
  end
  local cwd = norm(vim.fn.getcwd())
  if (cwd == old or vim.startswith(cwd, old .. "/")) and vim.fn.isdirectory(new .. cwd:sub(#old + 1)) == 1 then
    vim.cmd.cd(vim.fn.fnameescape(new .. cwd:sub(#old + 1)))
  end
end

--- O Windows não renomeia uma pasta em uso: nem o cwd do Neovim nem o do clangd
--- podem estar dentro dela. Sai da pasta (e para o clangd) antes; devolve a
--- função que volta para o mesmo lugar dentro do projeto (novo ou velho).
function M.leave_project(root)
  local norm = vim.fs.normalize
  root = norm(root)
  for _, client in ipairs(vim.lsp.get_clients({ name = "clangd" })) do
    local r = client.root_dir and norm(client.root_dir)
    if r and (r == root or vim.startswith(r, root .. "/")) then
      client:stop()
    end
  end
  local cwd = norm(vim.fn.getcwd())
  if not (cwd == root or vim.startswith(cwd, root .. "/")) then
    return function() end
  end
  local rel = cwd:sub(#root + 1)
  vim.cmd.cd(vim.fn.fnameescape(vim.fs.dirname(root)))
  return function(dir)
    if vim.fn.isdirectory(dir .. rel) == 1 then
      vim.cmd.cd(vim.fn.fnameescape(dir .. rel))
    end
  end
end

--- :Esp renomear [novo]; sem nome, pergunta (padrão = nome atual)
function M.renomear(new_name)
  local root, bin = need_root(), need_bin()
  if not (root and bin) then
    return
  end
  local parent, current = vim.fs.dirname(root), vim.fs.basename(root)
  local function check(v)
    local good, why = M.valid_name(v)
    if good and v == current then
      return false, "Mesmo nome: o projeto já se chama “" .. v .. "”"
    end
    if good and uv.fs_stat(parent .. "/" .. v) then
      return false, "Já existe: “" .. v .. "” em " .. vim.fn.fnamemodify(parent, ":~")
    end
    return good, why
  end
  local function run(v)
    pcall(vim.cmd, "silent! wall")
    notify("Renomeando “" .. current .. "” → “" .. v .. "” (gerando compile_commands.json)…")
    local back = M.leave_project(root)
    vim.system(M.cmd({ "renomear", root, v }), { text = true }, function(res)
      vim.schedule(function()
        if res.code ~= 0 then
          back(vim.fs.normalize(root))
          local msg = vim.trim((res.stderr or ""):gsub("\27%[[%d;]*m", ""))
          return notify(msg ~= "" and msg or "Falha ao renomear", vim.log.levels.ERROR)
        end
        local new = parent .. "/" .. v
        local old_state = M.state(root)
        if old_state.esp_env or old_state.esp_port then
          local st = M.state(new)
          st.esp_env, st.esp_port = old_state.esp_env, old_state.esp_port
          M.save_state()
        end
        M.move_buffers(root, new)
        back(vim.fs.normalize(new))
        local warn = (res.stderr or ""):find("aviso") and "  (compile_commands.json não gerado: <leader>Ec)" or ""
        notify("Projeto renomeado: " .. vim.fn.fnamemodify(new, ":~") .. warn)
      end)
    end)
  end
  if new_name then
    local good, why = check(new_name)
    if not good then
      return notify(why, vim.log.levels.WARN)
    end
    return run(new_name)
  end
  ui.input_valid("Novo nome do projeto: ", current, check, run)
end

---------------------------------------------------------------
-- Compilar / gravar / monitor
---------------------------------------------------------------
--- comando que roda na raiz do projeto, com a placa/porta escolhidas
--- want.write: grava ou apaga a placa. A porta fixada sumiu: para e pergunta, porque a
--- automática pode ser OUTRA placa ligada.
---@param want? {env?:boolean, port?:boolean, write?:boolean}
local function in_project(sub, want)
  want = want or {}
  return function(...)
    local root, extra = need_root(), { ... }
    if not root then
      return
    end
    local function run(w)
      local args = vim.list_extend({ sub }, M.options(root, w))
      M.term(vim.list_extend(args, extra), root)
    end
    local port = M.state(root).esp_port
    if not want.write then
      if M.foreign(root) then
        notify("O arquivo aberto não é deste projeto. Usando " .. project_label(root))
      end
      return run(want)
    end
    local function go(only)
      if not port then
        return run({ env = want.env, port = want.port, only = only })
      end
      M.port_connected(port, function(on)
        if on then
          return run({ env = want.env, port = true, port_ok = true, only = only })
        end
        vim.ui.select({ "Escolher a porta", "Usar a automática só desta vez" }, {
          prompt = ("A porta %s deste projeto não está conectada. Parei para não mexer em outra placa"):format(port),
        }, function(_, idx)
          if idx == 1 then
            M.porta()
          elseif idx == 2 then
            run({ env = want.env, only = only })
          end
        end)
      end)
    end
    if vim.tbl_contains(extra, "-e") then
      return go(nil) -- :Esp upload -e uno: a placa já foi dita
    end
    M.confirm_target(root, sub == "apagar" and "Apagar a flash de" or sub == "teste" and "Testar" or "Gravar", go)
  end
end

--- a porta está ligada agora? → cb(bool). No Windows "COM3" não é um arquivo: pergunta ao script
function M.port_connected(port, cb)
  if uv.fs_stat(port) then
    return cb(true)
  end
  local cmd = O.is_win and M.cmd({ "portas", "--lista" })
  if not cmd then
    return cb(false)
  end
  vim.system(cmd, { text = true }, function(res)
    vim.schedule(function()
      for _, p in ipairs(M.parse_ports(res.stdout)) do
        if p.port:upper() == port:upper() then
          return cb(true)
        end
      end
      cb(false)
    end)
  end)
end

M.build = in_project("build", { env = true })
M.upload = in_project("upload", { env = true, port = true, write = true })
M.monitor = in_project("monitor", { env = true, port = true })
M.up = in_project("up", { env = true, port = true, write = true })
M.fs = in_project("fs", { env = true, port = true, write = true })
M.tamanho = in_project("tamanho", { env = true })
M.teste = in_project("teste", { env = true, port = true, write = true })
M.limpar = in_project("limpar", { env = true })
M.atualizar = in_project("atualizar")
M.clangd = in_project("clangd")

--- fecha o monitor serial (<leader>Em/<leader>Eg) e libera a porta para outro programa
function M.parar()
  local n = 0
  for _, buf in ipairs(M.serial_terms) do
    if vim.api.nvim_buf_is_valid(buf) then
      local job = vim.b[buf].terminal_job_id
      if job then
        pcall(vim.fn.jobstop, job)
      end
      pcall(vim.api.nvim_buf_delete, buf, { force = true })
      n = n + 1
    end
  end
  M.serial_terms = {}
  if n == 0 then
    return notify("Nenhum monitor serial aberto pelo <leader>E")
  end
  notify("Monitor serial fechado: a porta está livre")
end

local erase = in_project("apagar", { env = true, port = true, write = true })
--- apaga a flash inteira: só depois do "Sim" ("Não" vem primeiro)
function M.apagar()
  if need_root() then
    ui.ask_yes("Apagar TODA a flash? Programa e arquivos somem", erase, true)
  end
end

---------------------------------------------------------------
-- Placa (ambiente) e porta do projeto
---------------------------------------------------------------
--- :Esp ambiente [nome]; qual [env] compilar/gravar quando o projeto tem vários
function M.ambiente(name)
  local root = need_root()
  if not root then
    return
  end
  local envs, s = M.envs(root), M.state(root)
  local function set(v)
    s.esp_env = v
    M.save_state()
    notify(v and ("Placa do projeto: " .. v) or "Placa do projeto: todas (como está no platformio.ini)")
  end
  if name then
    if not vim.tbl_contains(envs, name) then
      return notify(
        "O projeto não tem a placa “" .. name .. "”. Tem: " .. table.concat(envs, ", "),
        vim.log.levels.WARN
      )
    end
    return set(name)
  end
  if #envs < 2 then
    return notify("O projeto só tem uma placa (" .. (envs[1] or "nenhuma") .. "). Acrescente outra com <leader>Ea")
  end
  local items = vim.list_extend({ "" }, envs) -- "" = todas
  ui.select(items, "Placa usada ao compilar e gravar", function(e)
    local mark = (e ~= "" and e or nil) == s.esp_env and "● " or "  "
    return mark .. (e ~= "" and e or "Todas (como está no platformio.ini)")
  end, function(e)
    set(e ~= "" and e or nil)
  end)
end

--- :Esp placa [id]; acrescenta um [env:<id>] ao projeto (o mesmo código em outra placa)
function M.placa(id)
  local root = need_root()
  if not root then
    return
  end
  local function add(b)
    if vim.tbl_contains(M.envs(root), b) then
      return notify(
        "O projeto já tem a placa “" .. b .. "”. Escolha qual usar com <leader>Ee",
        vim.log.levels.WARN
      )
    end
    M.term({ "placa", b }, root, function()
      vim.cmd("silent! checktime")
      notify("Placa “" .. b .. "” acrescentada. Escolha qual usar com <leader>Ee")
    end)
  end
  if id then
    local good, why = M.valid_board(id)
    if not good then
      return notify(why, vim.log.levels.WARN)
    end
    return add(id)
  end
  M.pick_board("Acrescentar placa ao projeto", add)
end

--- "porta<TAB>descrição" por linha (saída de `esp portas --lista`)
---@return {port:string, desc:string}[]
function M.parse_ports(text)
  local out = {}
  for line in (text or ""):gmatch("[^\r\n]+") do
    local port, desc = line:match("^([^\t]+)\t?(.*)$")
    if port then
      out[#out + 1] = { port = port, desc = desc or "" }
    end
  end
  return out
end

--- :Esp porta [porta|auto]; fixa a porta do projeto (duas placas ligadas ao mesmo tempo)
function M.porta(port)
  local root, bin = need_root(), need_bin()
  if not (root and bin) then
    return
  end
  local s = M.state(root)
  local function set(v)
    s.esp_port = v
    M.save_state()
    notify(v and ("Porta do projeto: " .. v) or "Porta do projeto: automática (o PlatformIO procura a placa)")
  end
  if port then
    return set(port ~= "auto" and port or nil)
  end
  vim.system(M.cmd({ "portas", "--lista" }), { text = true }, function(res)
    vim.schedule(function()
      local ports = M.parse_ports(res.stdout)
      if #ports == 0 then
        return M.portas() -- nenhuma placa: mostra o diagnóstico
      end
      local items = vim.list_extend({ { auto = true } }, ports)
      ui.select(items, "Porta serial do projeto", function(p)
        if p.auto then
          return (s.esp_port and "  " or "● ") .. "Automática"
        end
        return (p.port == s.esp_port and "● " or "  ") .. p.port .. (p.desc ~= "" and ("  " .. p.desc) or "")
      end, function(p)
        set(p.port)
      end)
    end)
  end)
end

function M.portas()
  M.term({ "portas" }, vim.fn.getcwd())
end

---------------------------------------------------------------
-- Placa não aparece? (só Linux): <leader>Ed detectar ao plugar · <leader>Ev USB
---------------------------------------------------------------
local function so_linux(o_que, bin, pacote)
  if not O.is_linux then
    notify(
      o_que
        .. " é só no Linux. No "
        .. O.name
        .. ", veja em "
        .. (O.is_win and "Gerenciador de Dispositivos → Portas (COM e LPT)" or "Informações do Sistema → USB"),
      vim.log.levels.WARN
    )
    return false
  end
  if vim.fn.executable(bin) == 0 then
    notify("Falta o " .. bin .. ": sudo apt install " .. pacote, vim.log.levels.WARN)
    return false
  end
  return true
end

--- terminal de baixo que some (e encerra o processo) ao ser fechado: nada fica rodando escondido
local function term_temporario(cmd, title)
  local win = Snacks.terminal.open(cmd, {
    auto_close = false,
    win = { position = "bottom", height = 0.35, title = title },
  })
  if win and win.buf then
    vim.api.nvim_create_autocmd("BufHidden", {
      buffer = win.buf,
      once = true,
      callback = function(a)
        vim.schedule(function()
          pcall(vim.api.nvim_buf_delete, a.buf, { force = true })
        end)
      end,
    })
  end
end

--- <leader>Ed: mostra ao vivo o que o sistema detecta ao plugar/desplugar (udevadm, sem sudo)
function M.detectar()
  if so_linux("Detectar ao plugar", "udevadm", "udev") then
    term_temporario(
      { "udevadm", "monitor", "--udev", "--subsystem-match=usb", "--subsystem-match=tty" },
      " plugue a placa agora: aparece add …/ttyUSB0 ou ttyACM0 · q fecha "
    )
  end
end

--- <leader>Ev: dispositivos USB e portas seriais por nome (o chip da placa aparece?)
function M.usb()
  if so_linux("Lista de USB", "lsusb", "usbutils") then
    term_temporario({
      "sh",
      "-c",
      "lsusb; echo; ls -l /dev/serial/by-id 2>/dev/null || echo 'nenhuma porta serial em /dev/serial/by-id'",
    }, " dispositivos USB · q fecha ")
  end
end

--- :Esp placas [filtro]; sem filtro, as mais usadas
function M.placas(filter)
  M.term(filter and { "placas", filter } or { "placas" }, vim.fn.getcwd())
end

---------------------------------------------------------------
-- Bibliotecas
---------------------------------------------------------------
M.lib_actions = { "buscar", "instalar", "remover", "listar" }
local lib_labels = {
  buscar = "Buscar no registro do PlatformIO",
  instalar = "Instalar (grava no lib_deps do projeto)",
  remover = "Remover",
  listar = "Listar as instaladas",
}

--- :Esp lib [buscar|instalar|remover|listar] [nome]
function M.lib(action, ...)
  local name = select("#", ...) > 0 and table.concat({ ... }, " ") or nil
  local function not_empty(v)
    return v ~= "", "Nome vazio: digite o nome da biblioteca"
  end
  local run = {
    buscar = function()
      local function go(v)
        M.term({ "lib", "buscar", v }, vim.fn.getcwd())
      end
      if name then
        return go(name)
      end
      ui.input_valid("Buscar biblioteca (ex.: dht, oled, mqtt): ", "", not_empty, go)
    end,
    instalar = function()
      local root = need_root()
      if not root then
        return
      end
      local function go(v)
        M.term({ "lib", "instalar", v }, root, function()
          vim.cmd("silent! checktime")
          notify("Biblioteca “" .. v .. "” instalada")
        end)
      end
      if name then
        return go(name)
      end
      ui.input_valid("Biblioteca (nome ou dono/nome; ache com Buscar): ", "", not_empty, go)
    end,
    remover = function()
      local root = need_root()
      if not root then
        return
      end
      local function go(v)
        M.term({ "lib", "remover", v }, root, function()
          vim.cmd("silent! checktime")
          notify("Biblioteca “" .. v .. "” removida")
        end)
      end
      if name then
        return go(name)
      end
      local libs = M.libs(root)
      if #libs == 0 then
        return notify("O projeto não tem bibliotecas no lib_deps. Instale uma com <leader>El")
      end
      ui.select(libs, "Remover biblioteca", nil, go)
    end,
    listar = function()
      local root = need_root()
      if root then
        M.term({ "lib", "listar" }, root)
      end
    end,
  }
  if action then
    if not run[action] then
      return notify(
        "“" .. action .. "” não existe. Use: " .. table.concat(M.lib_actions, ", "),
        vim.log.levels.WARN
      )
    end
    return run[action]()
  end
  ui.select(M.lib_actions, "Bibliotecas", function(a)
    return lib_labels[a]
  end, function(a)
    run[a]()
  end)
end

--- :Esp <subcomando> [args]
function M.command(opts)
  local sub, args = opts.fargs[1], vim.list_slice(opts.fargs, 2)
  if not sub then
    return ui.select(M.subcommands, "Placas", nil, function(s)
      M[s]()
    end)
  end
  if not vim.tbl_contains(M.subcommands, sub) then
    return notify(
      "Subcomando “" .. sub .. "” não existe. Use: " .. table.concat(M.subcommands, ", "),
      vim.log.levels.WARN
    )
  end
  M[sub](unpack(args))
end

return M
