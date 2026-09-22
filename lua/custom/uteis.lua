------------------------------------------------------------------
-- UTEIS.NVIM
-- Execução de comandos, verificação de dependências e
-- empacotamento (zip/tar/scp). Templates ficam em custom/templates.lua.
--
-- Carregado sob demanda pelos atalhos <leader>U (lua/plugins/interactive_templates.lua).
--
-- Config opcional: um módulo `uteis` no seu runtimepath
-- (ex: lua/uteis.lua ou lua/uteis/init.lua) retornando:
--   return { author = "Seu Nome", email = "voce@exemplo.com" }
------------------------------------------------------------------

local M = {}

local unpack = unpack or table.unpack

-- Trim de passada única (evita 2 gsubs completos por chamada)
local function trim(s)
  return (s:match("^%s*(.-)%s*$"))
end

---------------------------------------------------------------
-- 0) Config e helpers genéricos de execução
---------------------------------------------------------------
-- Memoizado: evita refazer pcall(require, ...) e realocar a tabela
-- a cada arquivo criado (antes era chamado até 2x por arquivo).
local author_config_cache
local function get_author_config()
  if author_config_cache then
    return author_config_cache
  end
  local ok, cfg = pcall(require, "uteis")
  author_config_cache = {
    author = (ok and cfg.author) or "Draedon: JFMS",
    email = (ok and cfg.email) or "josefranciscomariano.santos@gmail.com",
  }
  return author_config_cache
end

-- Execução síncrona simples (para checagens rápidas/bloqueantes)
local function run_sync(cmd, cwd)
  if cwd and cwd ~= "" then
    cmd = "cd " .. vim.fn.shellescape(cwd) .. " && " .. cmd
  end
  local output = vim.fn.system(cmd)
  return vim.v.shell_error == 0, output
end

-- Execução assíncrona (não trava o editor), notifica ao terminar.
-- `cmd` pode ser string (shell) ou lista (argv), como em vim.fn.jobstart.
local function run_async(cmd, cwd, label)
  label = label or (type(cmd) == "table" and table.concat(cmd, " ") or cmd)
  local stderr_lines = {}
  local job_opts = {
    stdout_buffered = true,
    stderr_buffered = true,
    on_stderr = function(_, data)
      stderr_lines = data
    end,
    on_exit = function(_, code)
      if code == 0 then
        vim.notify("✔ " .. label, vim.log.levels.INFO)
      else
        local err = trim(table.concat(stderr_lines, "\n"))
        vim.notify("✘ " .. label .. (err ~= "" and (":\n" .. err) or " (código " .. code .. ")"), vim.log.levels.ERROR)
      end
    end,
  }
  if cwd and cwd ~= "" then
    job_opts.cwd = cwd
  end
  vim.fn.jobstart(cmd, job_opts)
end

local function prompt_run_command()
  local cmd = vim.fn.input("Comando: ")
  if cmd == "" then
    return
  end
  local cwd = vim.fn.expand("%:p:h")
  run_async(cmd, cwd, cmd)
end

---------------------------------------------------------------
-- 1) Verificação de dependências (binários / pacotes / plugins)
---------------------------------------------------------------
local dependency_checkers = {
  bin = function(name)
    local found = vim.fn.executable(name) == 1
    return found, "binário '" .. name .. "' " .. (found and "encontrado" or "NÃO encontrado") .. " no PATH"
  end,
  npm = function(name)
    local ok = run_sync("npm ls " .. vim.fn.shellescape(name) .. " --depth=0")
      or run_sync("npm ls -g " .. vim.fn.shellescape(name) .. " --depth=0")
    return ok, "pacote npm '" .. name .. "' " .. (ok and "instalado" or "NÃO instalado")
  end,
  pip = function(name)
    local ok = run_sync("python3 -m pip show " .. vim.fn.shellescape(name))
    return ok, "pacote pip '" .. name .. "' " .. (ok and "instalado" or "NÃO instalado")
  end,
  cargo = function(name)
    local ok, out = run_sync("cargo install --list")
    local found = ok and out:find(name, 1, true) ~= nil
    return found, "crate '" .. name .. "' " .. (found and "instalado via cargo install" or "não encontrado em 'cargo install --list'")
  end,
  apt = function(name)
    local ok = run_sync("dpkg -s " .. vim.fn.shellescape(name))
    return ok, "pacote apt '" .. name .. "' " .. (ok and "instalado" or "NÃO instalado")
  end,
  plugin = function(name)
    local ok = pcall(require, name)
    return ok, "módulo lua '" .. name .. "' " .. (ok and "carregável" or "NÃO encontrado")
  end,
}

-- spec no formato "tipo:nome" — ex: "bin:git", "npm:axios", "pip:requests"
local function check_dependency(spec)
  local kind, name = spec:match("^([%w_]+):(.+)$")
  if not kind or not dependency_checkers[kind] then
    return false, "tipo de verificação desconhecido: '" .. spec .. "' (use bin:, npm:, pip:, cargo:, apt: ou plugin:)"
  end
  return dependency_checkers[kind](name)
end

local function prompt_check_dependency()
  local spec = vim.fn.input("Verificar dependência (tipo:nome, ex: bin:git): ")
  if spec == "" then
    return
  end
  local ok, msg = check_dependency(spec)
  vim.notify(msg, ok and vim.log.levels.INFO or vim.log.levels.WARN)
end

---------------------------------------------------------------
-- 6) Compactação / Descompactação / Envio
---------------------------------------------------------------
local function current_target()
  local path = vim.fn.expand("%:p")
  if path == "" then
    path = vim.fn.getcwd()
  end
  return path
end

local function compress_zip()
  local src = current_target()
  local out = vim.fn.input("Salvar .zip como: ", vim.fn.fnamemodify(src, ":r") .. ".zip")
  if out == "" then
    return
  end
  local dir = vim.fn.fnamemodify(src, ":h")
  local base = vim.fn.fnamemodify(src, ":t")
  run_async({ "zip", "-r", out, base }, dir, "Compactar (zip): " .. base)
end

local function compress_targz()
  local src = current_target()
  local out = vim.fn.input("Salvar .tar.gz como: ", vim.fn.fnamemodify(src, ":r") .. ".tar.gz")
  if out == "" then
    return
  end
  local dir = vim.fn.fnamemodify(src, ":h")
  local base = vim.fn.fnamemodify(src, ":t")
  run_async({ "tar", "-czf", out, base }, dir, "Compactar (tar.gz): " .. base)
end

local function decompress()
  local src = vim.fn.input("Arquivo para descompactar: ", current_target())
  if src == "" then
    return
  end
  local dir = vim.fn.fnamemodify(src, ":h")
  local base = vim.fn.fnamemodify(src, ":t")

  if base:match("%.zip$") then
    run_async({ "unzip", "-o", base }, dir, "Descompactar: " .. base)
  elseif base:match("%.tar%.gz$") or base:match("%.tgz$") then
    run_async({ "tar", "-xzf", base }, dir, "Descompactar: " .. base)
  elseif base:match("%.tar$") then
    run_async({ "tar", "-xf", base }, dir, "Descompactar: " .. base)
  else
    vim.notify("Formato não reconhecido (use .zip, .tar ou .tar.gz)", vim.log.levels.WARN)
  end
end

local function send_file()
  local src = current_target()
  local dest = vim.fn.input("Destino (usuario@host:/caminho/ ou /caminho/local): ")
  if dest == "" then
    return
  end
  if dest:match("^[%w_.%-]+@[%w_.%-]+:") then
    run_async({ "scp", "-r", src, dest }, nil, "Enviar via scp: " .. src .. " → " .. dest)
  else
    run_async({ "cp", "-r", src, dest }, nil, "Copiar: " .. src .. " → " .. dest)
  end
end

M.trim = trim
M.get_author_config = get_author_config
M.run_async = run_async
M.check_dependency = check_dependency
M.prompt_run_command = prompt_run_command
M.prompt_check_dependency = prompt_check_dependency
M.compress_zip = compress_zip
M.compress_targz = compress_targz
M.decompress = decompress
M.send_file = send_file

return M
