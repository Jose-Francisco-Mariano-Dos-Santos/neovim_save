------------------------------------------------------------------
-- REVERSO · LABORATÓRIO LINUX: valgrind, strace, ltrace e gdb+GEF dentro de um
-- container Debian. Essas ferramentas leem o kernel e o formato ELF do Linux:
-- não existem no macOS nem no Windows. No Linux, o lab só entra quando a
-- ferramenta não está instalada.
--
-- O programa roda DENTRO do container (a pasta dele é montada em /w):
--   fonte .c/.cpp      → compilado lá (perfil Análise: -O0, sem PIE nem canário, -z lazy)
--   ELF                → roda direto
--   Mach-O / PE        → acha o fonte que o runner compilou (tmpbin/<nome> ← <nome>.cpp)
--                        ou pergunta onde está
-- O registro (strace/ltrace/valgrind) vai para a mesma pasta do programa_em_execucao.lua,
-- montada em /log, e abre ao terminar.
--
-- Imagem construída uma vez (docker ou podman), a partir de M.dockerfile; a
-- etiqueta muda junto com o Dockerfile, então mudar a receita reconstrói.
------------------------------------------------------------------
local M = {}
local uv = vim.uv
local O = require("custom.base.sistema_operacional")
local ui = require("custom.base.avisos_e_perguntas")
local notify = ui.notifier("Laboratório Linux")

M.tools = { strace = true, ltrace = true, valgrind = true, gdb = true }

M.dockerfile = [[
FROM debian:stable-slim
RUN apt-get update \
 && apt-get install -y --no-install-recommends build-essential gdb valgrind strace ltrace \
    file binutils python3 procps curl ca-certificates \
 && rm -rf /var/lib/apt/lists/*
RUN curl -fsSLo /root/.gef.py https://raw.githubusercontent.com/hugsy/gef/main/gef.py \
 && echo 'source /root/.gef.py' > /root/.gdbinit
WORKDIR /w
]]

M.image = "nvim-lab-linux:" .. vim.fn.sha256(M.dockerfile):sub(1, 12)

--- docker ou podman (nil = nenhum)
function M.engine()
  for _, b in ipairs({ "docker", "podman" }) do
    if vim.fn.executable(b) == 1 then
      return b
    end
  end
end

--- `tool` vai para o lab? (fora do Linux sempre; no Linux só se faltar a ferramenta)
function M.wanted(tool)
  if not M.tools[tool] then
    return false
  end
  if O.is_linux then
    return vim.fn.executable(tool) == 0
  end
  -- gdb nativo (WinLibs no Windows) serve para o próprio sistema; sem ele, o do lab
  return tool ~= "gdb" or vim.fn.executable("gdb") == 0
end

--- aspas do bash (dentro do container)
local function q(s)
  return "'" .. tostring(s):gsub("'", [['\'']]) .. "'"
end

local SOURCE = { c = "c", cpp = "cpp", cc = "cpp", cxx = "cpp" }

--- Comando dentro do container: compila (se for fonte) e roda sob a ferramenta
---@param tool string strace|ltrace|valgrind|gdb
---@param name string arquivo dentro de /w (fonte ou ELF)
---@param args string[] argumentos do programa
---@param log string nome do registro dentro de /log
function M.inner(tool, name, args, log)
  local lang = SOURCE[(name:match("%.(%w+)$") or ""):lower()]
  local prog, build = "./" .. name, nil
  if lang then
    local cc = lang == "c" and "gcc -std=c17" or "g++ -std=c++20"
    prog = "/tmp/prog"
    build = ("%s -g -O0 -fno-omit-frame-pointer -fno-stack-protector -no-pie -Wl,-z,lazy %s -o /tmp/prog"):format(
      cc,
      q(name)
    )
  end
  local run = q(prog)
  for _, a in ipairs(args or {}) do
    run = run .. " " .. q(a)
  end
  local tools = {
    strace = "strace -f -o " .. q("/log/" .. log) .. " -- " .. run,
    ltrace = "ltrace -f -o " .. q("/log/" .. log) .. " -- " .. run,
    valgrind = "valgrind --leak-check=full --show-leak-kinds=all --track-origins=yes --log-file="
      .. q("/log/" .. log)
      .. " "
      .. run,
    gdb = "gdb -q -ex 'set disassembly-flavor intel' --args " .. run,
  }
  local cmd = tools[tool]
  return build and (build .. " && " .. cmd) or cmd
end

--- Comando completo (lista) para o terminal
---@param dir string pasta do arquivo (vira /w)
---@param logdir string pasta dos registros (vira /log)
function M.cmd(engine, tool, dir, name, args, logdir, log)
  return {
    engine,
    "run",
    "--rm",
    "-it",
    -- strace/ltrace/gdb usam ptrace; valgrind e gdb precisam desligar o ASLR
    "--cap-add=SYS_PTRACE",
    "--security-opt",
    "seccomp=unconfined",
    -- o Docker dá um limite de arquivos abertos enorme e o valgrind se recusa a rodar com ele
    "--ulimit",
    "nofile=1024:1024",
    "-v",
    vim.fs.normalize(dir) .. ":/w",
    "-v",
    vim.fs.normalize(logdir) .. ":/log",
    "-w",
    "/w",
    M.image,
    "bash",
    "-c",
    M.inner(tool, name, args, log),
  }
end

--- O fonte de um binário que não é ELF: o runner compila <pasta>/<nome>.cpp em
--- tmpbin/<pasta>/<nome>[.exe]; procura nos buffers abertos e na pasta atual
function M.source_for(path)
  local base = vim.fn.fnamemodify(path, ":t:r")
  local out_path = require("custom.codigo.executar_projeto").out_path
  -- primeiro o fonte exato (dois arquivos de mesmo nome em pastas diferentes)
  for _, b in ipairs(vim.api.nvim_list_bufs()) do
    local f = vim.api.nvim_buf_get_name(b)
    if SOURCE[(f:match("%.(%w+)$") or ""):lower()] and vim.fs.normalize(out_path(f)) == vim.fs.normalize(path) then
      return f
    end
  end
  for _, b in ipairs(vim.api.nvim_list_bufs()) do
    local f = vim.api.nvim_buf_get_name(b)
    if SOURCE[(f:match("%.(%w+)$") or ""):lower()] and vim.fn.fnamemodify(f, ":t:r") == base then
      return f
    end
  end
  for _, ext in ipairs({ "cpp", "c", "cc", "cxx" }) do
    local f = vim.fn.getcwd() .. "/" .. base .. "." .. ext
    if uv.fs_stat(f) then
      return f
    end
  end
end

--- o que montar e rodar: pasta + nome dentro dela → cb(dir, name)
function M.target(path, kind, cb)
  if SOURCE[(path:match("%.(%w+)$") or ""):lower()] or kind == "elf" then
    return cb(vim.fs.dirname(path), vim.fs.basename(path))
  end
  local src = M.source_for(path)
  local function go(f)
    f = f and vim.fn.fnamemodify(vim.fn.expand(f), ":p")
    if not f or not uv.fs_stat(f) then
      return notify("Fonte não encontrado: o laboratório compila o programa para Linux", vim.log.levels.WARN)
    end
    cb(vim.fs.dirname(f), vim.fs.basename(f))
  end
  if src then
    return go(src)
  end
  ui.input("Este binário não é Linux: qual o fonte (.c/.cpp) para compilar no laboratório?", "", go, "file")
end

--- a imagem existe? → cb(true|false)
function M.has_image(engine, cb)
  vim.system({ engine, "image", "inspect", M.image }, { text = true }, function(res)
    vim.schedule(function()
      cb(res.code == 0)
    end)
  end)
end

--- constrói a imagem num terminal (mostra o progresso) → cb() se deu certo
function M.build(engine, cb)
  local dir = vim.fn.stdpath("cache") .. "/lab-linux"
  vim.fn.mkdir(dir, "p")
  vim.fn.writefile(vim.split(M.dockerfile, "\n"), dir .. "/Dockerfile")
  notify("Preparando o laboratório (uma vez só, alguns minutos)…")
  require("custom.servidores.executar_com_previa").terminal(
    { engine, "build", "-t", M.image, dir },
    "Laboratório Linux: construindo a imagem",
    function(code)
      if code == 0 then
        cb()
      else
        notify("A imagem não foi construída (o " .. engine .. " está rodando? tem internet?)", vim.log.levels.ERROR)
      end
    end
  )
end

--- engine pronto e imagem construída → cb(engine)
function M.ensure(cb)
  local engine = M.engine()
  if not engine then
    return notify(
      "O laboratório Linux precisa do Docker (ou Podman): :DevCheck, grupo Cloud native",
      vim.log.levels.WARN
    )
  end
  M.has_image(engine, function(ok)
    if ok then
      cb(engine)
    else
      M.build(engine, function()
        cb(engine)
      end)
    end
  end)
end

--- Roda `path` (binário ou fonte) sob `tool` no laboratório
---@param on_exit? fun(code:integer) chamado ao fechar (o programa_em_execucao.lua abre o registro)
function M.run(tool, path, kind, args, logdir, log, on_exit)
  M.target(path, kind, function(dir, name)
    M.ensure(function(engine)
      require("custom.servidores.executar_com_previa").terminal(
        M.cmd(engine, tool, dir, name, args, logdir, log),
        tool .. " (lab Linux) · " .. name,
        on_exit
      )
    end)
  end)
end

return M
