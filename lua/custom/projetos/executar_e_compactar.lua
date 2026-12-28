------------------------------------------------------------------
-- UTEIS.NVIM
-- Execução de comandos, verificação de dependências e
-- empacotamento (zip/tar/scp). Templates ficam em custom/projetos/templates.lua.
--
-- Carregado sob demanda pelos atalhos <leader>U (lua/plugins/projetos.lua).
--
-- Config opcional: um módulo `uteis` no seu runtimepath
-- (ex: lua/uteis.lua ou lua/uteis/init.lua) retornando:
--   return { author = "Seu Nome", email = "voce@exemplo.com" }
-- Sem ele, o autor vem do git (git config user.name / user.email).
------------------------------------------------------------------

local M = {}

local unpack = unpack or table.unpack
local ui = require("custom.base.avisos_e_perguntas")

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

local function git_config(key)
  if vim.fn.executable("git") == 0 then
    return nil
  end
  local ok, res = pcall(function()
    return vim.system({ "git", "config", "--get", key }, { text = true }):wait(2000)
  end)
  local value = ok and res.code == 0 and trim(res.stdout or "") or ""
  return value ~= "" and value or nil
end

--- { author?, email? }: nil quando nem o lua/uteis.lua nem o git dizem
local function get_author_config()
  if author_config_cache then
    return author_config_cache
  end
  local ok, cfg = pcall(require, "uteis")
  author_config_cache = {
    author = (ok and cfg.author) or git_config("user.name"),
    email = (ok and cfg.email) or git_config("user.email"),
  }
  return author_config_cache
end

-- Comando de shell em segundo plano (não trava o editor): cb(ok, saída)
local function run_bg(cmd, cb)
  vim.system(require("custom.base.sistema_operacional").shell(cmd), { text = true }, function(res)
    vim.schedule(function()
      cb(res.code == 0, res.stdout or "")
    end)
  end)
end

-- Execução assíncrona (não trava o editor), notifica ao terminar.
-- `cmd` pode ser string (shell) ou lista (argv), como em vim.fn.jobstart.
-- after(ok) → mensagem de erro | nil: roda antes do aviso (ex.: pôr o arquivo pronto no lugar)
local function run_async(cmd, cwd, label, after)
  label = label or (type(cmd) == "table" and table.concat(cmd, " ") or cmd)
  local stderr_lines = {}
  local job_opts = {
    stdout_buffered = true,
    stderr_buffered = true,
    on_stderr = function(_, data)
      stderr_lines = data
    end,
    on_exit = function(_, code)
      local problem = after and after(code == 0)
      if problem then
        vim.notify("✘ " .. label .. ":\n" .. problem, vim.log.levels.ERROR)
      elseif code == 0 then
        vim.notify("✔ " .. label, vim.log.levels.INFO)
      else
        local err = trim(table.concat(stderr_lines, "\n"))
        vim.notify(
          "✘ " .. label .. (err ~= "" and (":\n" .. err) or " (código " .. code .. ")"),
          vim.log.levels.ERROR
        )
      end
    end,
  }
  if cwd and cwd ~= "" then
    job_opts.cwd = cwd
  end
  vim.fn.jobstart(cmd, job_opts)
end

--- Pasta do arquivo atual. Com o foco no terminal ou no explorer, vale o arquivo
--- da janela de código; sem nenhum, a pasta do Neovim
local function current_file()
  require("custom.codigo.executar_projeto").focus_code()
  return vim.bo.buftype == "" and vim.fn.expand("%:p") or ""
end

local function current_dir()
  local file = current_file()
  local dir = file ~= "" and vim.fs.dirname(file) or ""
  return dir ~= "" and vim.fn.isdirectory(dir) == 1 and dir or vim.fn.getcwd()
end

local function prompt_run_command()
  local dir = current_dir()
  ui.input("Comando (roda na pasta do arquivo atual): ", "", function(cmd)
    if cmd == "" then
      return
    end
    run_async(cmd, dir, cmd)
  end, "shellcmd")
end

---------------------------------------------------------------
-- 1) Verificação de dependências (binários / pacotes / plugins)
---------------------------------------------------------------
-- Cada verificador chama done(ok, mensagem); os que rodam comandos
-- (npm, pip, cargo, dpkg) rodam em segundo plano.
local dependency_checkers = {
  bin = function(name, done)
    local found = vim.fn.executable(name) == 1
    done(found, "binário '" .. name .. "' " .. (found and "encontrado" or "NÃO encontrado") .. " no PATH")
  end,
  npm = function(name, done)
    local arg = vim.fn.shellescape(name)
    run_bg("npm ls " .. arg .. " --depth=0 || npm ls -g " .. arg .. " --depth=0", function(ok)
      done(ok, "pacote npm '" .. name .. "' " .. (ok and "instalado" or "NÃO instalado"))
    end)
  end,
  pip = function(name, done)
    run_bg(
      require("custom.base.sistema_operacional").python() .. " -m pip show " .. vim.fn.shellescape(name),
      function(ok)
        done(ok, "pacote pip '" .. name .. "' " .. (ok and "instalado" or "NÃO instalado"))
      end
    )
  end,
  cargo = function(name, done)
    run_bg("cargo install --list", function(ok, out)
      local found = ok and out:find(name, 1, true) ~= nil
      done(
        found,
        "crate '"
          .. name
          .. "' "
          .. (found and "instalado via cargo install" or "não encontrado em 'cargo install --list'")
      )
    end)
  end,
  apt = function(name, done)
    run_bg("dpkg -s " .. vim.fn.shellescape(name), function(ok)
      done(ok, "pacote apt '" .. name .. "' " .. (ok and "instalado" or "NÃO instalado"))
    end)
  end,
  plugin = function(name, done)
    local ok = pcall(require, name)
    done(ok, "módulo lua '" .. name .. "' " .. (ok and "carregável" or "NÃO encontrado"))
  end,
}

-- spec no formato "tipo:nome" — ex: "bin:git", "npm:axios", "pip:requests".
-- Sem `cb`, só mostra o resultado numa notificação.
---@param cb? fun(ok: boolean, msg: string)
local function check_dependency(spec, cb)
  cb = cb or function(ok, msg)
    vim.notify(msg, ok and vim.log.levels.INFO or vim.log.levels.WARN)
  end
  if not spec:find(":") then
    spec = "bin:" .. spec -- "git" = programa no PATH (o caso mais comum)
  end
  local kind, name = spec:match("^([%w_]+):(.+)$")
  if not kind or not dependency_checkers[kind] then
    return cb(
      false,
      "tipo de verificação desconhecido: '" .. spec .. "' (use bin:, npm:, pip:, cargo:, apt: ou plugin:)"
    )
  end
  dependency_checkers[kind](name, cb)
end

local function prompt_check_dependency()
  ui.input("Verificar dependência (ex: git, npm:axios, pip:requests): ", "", function(spec)
    if spec ~= "" then
      check_dependency(spec)
    end
  end)
end

---------------------------------------------------------------
-- 6) Compactação / Descompactação / Envio
---------------------------------------------------------------
local function current_target()
  local path = current_file()
  if path == "" then
    path = vim.fn.getcwd()
  end
  return path
end

--- o arquivo/pasta atual existe no disco? (buffer novo ainda não foi salvo)
local function saved_target()
  local src = current_target()
  if not vim.uv.fs_stat(src) then
    vim.notify("O arquivo atual ainda não foi salvo (:w) — não há o que compactar/enviar", vim.log.levels.WARN)
    return nil
  end
  return src
end

--- pergunta onde salvar; se já existe, confirma antes de trocar.
--- cb(temporário, pronto): o pacote nasce num arquivo ao lado e só toma o lugar do
--- antigo quando termina certo (`pronto` é o `after` do run_async).
local function ask_output(prompt, src, ext, cb)
  local dir = vim.fn.fnamemodify(src, ":h")
  local default = vim.fn.fnamemodify(src, ":t:r") .. ext
  if default == vim.fn.fnamemodify(src, ":t") then
    default = default .. ext -- o próprio .zip está aberto: não sugere o nome dele
  end
  ui.input(prompt, default, function(out)
    if out == "" then
      return
    end
    local abs = vim.fs.normalize(vim.fn.fnamemodify(vim.fs.joinpath(dir, vim.fn.expand(out)), ":p"))
    if out:match("^[/~]") or out:match("^%a:[/\\]") then
      abs = vim.fs.normalize(vim.fn.fnamemodify(vim.fn.expand(out), ":p"))
    end
    if ext == ".zip" and not abs:lower():match("%.zip$") then
      abs = abs .. ext -- zip e tar -a decidem o formato pela extensão
    end
    local stat = vim.uv.fs_stat(abs)
    local function go()
      -- mesma pasta (a troca é instantânea) e mesma extensão no fim do nome
      local tmp = ("%s/.parcial-%d-%s"):format(vim.fs.dirname(abs), vim.uv.hrtime(), vim.fs.basename(abs))
      cb(tmp, function(ok)
        if not ok then
          vim.uv.fs_unlink(tmp)
          return
        end
        local done, err = vim.uv.fs_rename(tmp, abs)
        if not done then
          vim.uv.fs_unlink(tmp)
          return "não consegui gravar " .. abs .. ": " .. tostring(err)
        end
      end)
    end
    if not stat then
      return go()
    elseif stat.type == "directory" then
      return vim.notify(abs .. " é uma pasta: escolha outro nome", vim.log.levels.WARN)
    elseif vim.uv.fs_realpath(abs) == vim.uv.fs_realpath(src) then
      return vim.notify("Esse é o próprio arquivo que seria compactado: escolha outro nome", vim.log.levels.WARN)
    end
    ui.ask_yes(("%s já existe. Substituir?"):format(vim.fn.fnamemodify(abs, ":~")), go, true)
  end, "file")
end

local function compress_zip()
  local src = saved_target()
  if not src then
    return
  end
  local dir = vim.fn.fnamemodify(src, ":h")
  local base = vim.fn.fnamemodify(src, ":t")
  ask_output("Salvar .zip como: ", src, ".zip", function(out, ready)
    local O = require("custom.base.sistema_operacional")
    if vim.fn.executable("zip") == 1 then
      run_async({ "zip", "-r", out, base }, dir, "Compactar (zip): " .. base, ready)
    elseif not O.is_linux then
      -- Windows/macOS: o tar (bsdtar) cria .zip pela extensão (-a)
      run_async({ "tar", "-a", "-cf", out, base }, dir, "Compactar (zip): " .. base, ready)
    elseif vim.fn.executable(O.python()) == 1 then
      -- Linux sem zip: o tar do GNU não faz .zip (sairia um .tar com nome .zip)
      run_async({ O.python(), "-m", "zipfile", "-c", out, base }, dir, "Compactar (zip): " .. base, ready)
    else
      vim.notify("Para .zip instale o zip (sudo apt install zip) ou use .tar.gz (<leader>Ucg)", vim.log.levels.WARN)
    end
  end)
end

local function compress_targz()
  local src = saved_target()
  if not src then
    return
  end
  local dir = vim.fn.fnamemodify(src, ":h")
  local base = vim.fn.fnamemodify(src, ":t")
  ask_output("Salvar .tar.gz como: ", src, ".tar.gz", function(out, ready)
    run_async({ "tar", "-czf", out, base }, dir, "Compactar (tar.gz): " .. base, ready)
  end)
end

--- Descompacta numa PASTA NOVA com o nome do arquivo (foto.zip → foto/), para
--- não misturar nem sobrescrever o que já está na pasta do arquivo.
local function decompress()
  ui.input("Arquivo para descompactar: ", current_target(), function(src)
    if src == "" then
      return
    end
    src = vim.fs.normalize(vim.fn.fnamemodify(vim.fn.expand(src), ":p"))
    local base = vim.fn.fnamemodify(src, ":t")
    local stem = base:match("^(.-)%.tar%.gz$")
      or base:match("^(.-)%.tgz$")
      or base:match("^(.-)%.tar$")
      or base:match("^(.-)%.zip$")
    if not vim.uv.fs_stat(src) then
      return vim.notify("Arquivo não encontrado: " .. src, vim.log.levels.ERROR)
    elseif not stem then
      return vim.notify("Formato não reconhecido: " .. base .. " (use .zip, .tar ou .tar.gz)", vim.log.levels.WARN)
    end
    local dest = vim.fs.joinpath(vim.fn.fnamemodify(src, ":h"), stem)
    local function go()
      vim.fn.mkdir(dest, "p")
      local O = require("custom.base.sistema_operacional")
      local label = ("Descompactar: %s → %s/"):format(base, vim.fn.fnamemodify(dest, ":~:."))
      if base:match("%.zip$") then
        if vim.fn.executable("unzip") == 1 then
          run_async({ "unzip", "-o", src }, dest, label)
        elseif O.is_linux then
          run_async({ O.python(), "-m", "zipfile", "-e", src, "." }, dest, label) -- tar do GNU não abre .zip
        else
          run_async({ "tar", "-xf", src }, dest, label) -- bsdtar (Windows/macOS) abre .zip
        end
      elseif base:match("%.tar$") then
        run_async({ "tar", "-xf", src }, dest, label)
      else
        run_async({ "tar", "-xzf", src }, dest, label)
      end
    end
    if vim.uv.fs_stat(dest) then
      return ui.ask_yes(
        ("A pasta %s já existe: descompactar dentro dela (arquivos com o mesmo nome são trocados)?"):format(
          vim.fn.fnamemodify(dest, ":~")
        ),
        go,
        true
      )
    end
    go()
  end, "file")
end

--- "host:caminho" ou "usuario@host:caminho", como o scp entende (o host pode ser um
--- apelido do ~/.ssh/config). "C:\\pasta" é daqui
local function is_remote(dest)
  if dest:match("^%a:[/\\]") and require("custom.base.sistema_operacional").is_win then
    return false
  end
  return dest:match("^[^/\\:]+:") ~= nil
end

--- scp num terminal: é onde a senha (ou o "yes" do primeiro acesso) é digitada
local function scp(src, dest)
  if vim.fn.executable("scp") == 0 then
    return vim.notify("scp não encontrado: instale o cliente OpenSSH", vim.log.levels.ERROR)
  end
  Snacks.terminal.open({ "scp", "-r", "--", src, dest }, {
    auto_close = false,
    win = {
      position = "float",
      width = 0.8,
      height = 0.4,
      border = "rounded",
      title = (" Enviar: %s → %s "):format(vim.fs.basename(src), dest),
    },
  })
end

local function send_file()
  local src = saved_target()
  if not src then
    return
  end
  ui.input("Destino (usuario@host:/caminho/, apelido-ssh:/caminho/ ou /caminho/local): ", "", function(dest)
    if dest == "" then
      return
    end
    if is_remote(dest) then
      return scp(src, dest)
    end
    local into = dest:match("[/\\]$") ~= nil
    dest = vim.fs.normalize(vim.fn.fnamemodify(vim.fs.normalize(dest), ":p"))
    local stat = vim.uv.fs_stat(dest)
    if into and not stat then
      return vim.notify("A pasta " .. dest .. " não existe", vim.log.levels.WARN)
    end
    -- destino que já é uma pasta: o arquivo entra nela
    local final = stat and stat.type == "directory" and vim.fs.joinpath(dest, vim.fs.basename(src)) or dest
    local there = vim.uv.fs_stat(final)
    local function go()
      if require("custom.base.sistema_operacional").is_win then
        -- Windows não tem cp: Copy-Item faz o mesmo (arquivo ou pasta)
        local q = function(p)
          return "'" .. p:gsub("'", "''") .. "'"
        end
        return run_async({
          "powershell.exe",
          "-NoProfile",
          "-Command",
          ("Copy-Item -Recurse -Force -LiteralPath %s -Destination %s"):format(q(src), q(dest)),
        }, nil, "Copiar: " .. src .. " → " .. dest)
      end
      run_async({ "cp", "-r", src, dest }, nil, "Copiar: " .. src .. " → " .. dest)
    end
    if not there then
      return go()
    elseif vim.uv.fs_realpath(final) == vim.uv.fs_realpath(src) then
      return vim.notify("Esse é o próprio arquivo: escolha outro destino", vim.log.levels.WARN)
    end
    ui.ask_yes(
      (
        there.type == "directory"
          and "A pasta %s já existe. Copiar por cima (arquivos com o mesmo nome são trocados)?"
        or "%s já existe. Substituir?"
      ):format(vim.fn.fnamemodify(final, ":~")),
      go,
      true
    )
  end, "file")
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
