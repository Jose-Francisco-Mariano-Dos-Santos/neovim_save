------------------------------------------------------------------
-- ESP32 (PlatformIO, sem interface gráfica): <leader>E / :Esp
--
-- Toda a lógica fica no script ~/.local/bin/esp (também usado no terminal).
-- Este módulo só pergunta o que falta, abre o terminal e, depois de
-- renomear, leva os buffers e o :cd para a pasta nova.
--
-- clangd: o `esp` gera compile_commands.json + .clangd em cada projeto, e o
-- --query-driver está no cmd do clangd (lua/plugins/codigo.lua).
------------------------------------------------------------------
local M = {}
local uv = vim.uv
local ui = require("custom.base.ui")
local notify = ui.notifier("ESP32", { id = "custom_esp" })

M.subcommands = { "novo", "renomear", "build", "upload", "monitor", "up", "portas", "placas", "clangd" }
M.default_board = "esp32dev"

--- caminho do script (fora do PATH ainda funciona)
function M.bin()
  local p = vim.fn.exepath("esp")
  if p ~= "" then
    return p
  end
  p = vim.fn.expand("~/.local/bin/esp")
  return vim.fn.executable(p) == 1 and p or nil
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
  local bin = M.bin()
  if not bin then
    notify("Script `esp` não encontrado em ~/.local/bin. Instale o PlatformIO (pipx install platformio)", vim.log.levels.ERROR)
  end
  return bin
end

local function need_root()
  local root = M.root()
  if not root then
    notify("Fora de um projeto ESP32 (sem platformio.ini). Crie um com <leader>En ou :Esp novo", vim.log.levels.WARN)
  end
  return root
end

--- roda `esp <args>` no terminal de baixo; on_ok() se terminar com sucesso
function M.term(args, cwd, on_ok)
  local bin = need_bin()
  if not bin then
    return
  end
  pcall(vim.cmd, "silent! wall")
  local cmd = vim.list_extend({ bin }, args)
  local win = Snacks.terminal.open(cmd, {
    cwd = cwd,
    auto_close = false,
    win = { position = "bottom", height = 0.35, title = " esp " .. table.concat(args, " ") .. " " },
  })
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
  ui.input_valid("Nome do projeto ESP32: ", "", check, function(n)
    ui.input_valid("Placa (esp32dev, esp32-s3-devkitc-1, esp32-c3-devkitm-1…): ", M.default_board, function(b)
      return b:match("^[%w_%-]+$") ~= nil, "Placa inválida: veja os nomes com :Esp placas"
    end, function(b)
      create(n, b)
    end)
  end)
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
    vim.system({ bin, "renomear", root, v }, { text = true }, function(res)
      vim.schedule(function()
        if res.code ~= 0 then
          back(vim.fs.normalize(root))
          local msg = vim.trim((res.stderr or ""):gsub("\27%[[%d;]*m", ""))
          return notify(msg ~= "" and msg or "Falha ao renomear", vim.log.levels.ERROR)
        end
        local new = parent .. "/" .. v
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
-- Compilar / gravar / monitor / portas
---------------------------------------------------------------
local function in_project(sub)
  return function(...)
    local root = need_root()
    if root then
      M.term(vim.list_extend({ sub }, { ... }), root)
    end
  end
end

M.build = in_project("build")
M.upload = in_project("upload")
M.monitor = in_project("monitor")
M.up = in_project("up")
M.clangd = in_project("clangd")

function M.portas()
  M.term({ "portas" }, vim.fn.getcwd())
end

function M.placas(filter)
  M.term({ "placas", filter or "esp32" }, vim.fn.getcwd())
end

--- :Esp <subcomando> [args]
function M.command(opts)
  local sub, args = opts.fargs[1], vim.list_slice(opts.fargs, 2)
  if not sub then
    return ui.select(M.subcommands, "ESP32", nil, function(s)
      M[s]()
    end)
  end
  if not vim.tbl_contains(M.subcommands, sub) then
    return notify("Subcomando “" .. sub .. "” não existe. Use: " .. table.concat(M.subcommands, ", "), vim.log.levels.WARN)
  end
  M[sub](unpack(args))
end

return M
