------------------------------------------------------------------
-- REVERSO · PROCESSO: programa RODANDO (Linux: ptrace e /proc).
--
--   P.pick()                    escolhe um processo seu → menu do que fazer com ele
--   P.start("gdb"|"strace"|"ltrace", caminho)   inicia o programa já sob a ferramenta
--   P.maps(pid) / P.dump(pid)   mapas de memória · região da memória → editor hex
--
-- Anexar a um processo já aberto esbarra no ptrace_scope (Ubuntu/Mint vêm com
-- 1 = só descendentes de quem anexa). Quem anexa é o gdb/strace, não o Neovim:
-- nem o programa que o Neovim iniciou é descendente deles. Só a leitura da
-- memória (P.dump) é feita pelo próprio Neovim e vale para os filhos dele. O módulo explica e oferece: sudo só
-- naquele comando, ou liberar até reiniciar (com prévia, por Exec.confirm_run).
-- Nada no sistema muda sozinho.
--
-- Iniciar EXECUTA o arquivo: fora do que o runner compilou, pergunta antes.
------------------------------------------------------------------
local M = {}
local uv = vim.uv
local Alvo = require("custom.reverso.arquivo_analisado")
local O = require("custom.base.sistema_operacional")
local ui = require("custom.base.avisos_e_perguntas")
local notify = ui.notifier("Processo")

M.max_dump = 32 * 1024 * 1024
M.trusted = {} ---@type table<string, boolean> arquivos que a pessoa já aceitou executar nesta sessão

local function read(path)
  local f = io.open(path, "rb")
  if not f then
    return nil
  end
  local s = f:read("*a")
  f:close()
  return s
end

--- Só no Linux; nos outros diz o que usar no lugar
function M.supported()
  if O.is_linux then
    return true
  end
  notify(
    "Analisar programa rodando por aqui é só no Linux (ptrace e /proc). "
      .. (O.is_mac and "No macOS: lldb -p PID e sudo dtruss -p PID." or "No Windows: x64dbg ou WinDbg, e o Process Monitor."),
    vim.log.levels.WARN
  )
  return false
end

---------------------------------------------------------------
-- Lista de processos
---------------------------------------------------------------
--- saída de `ps -o pid=,etime=,args=` → {pid, etime, cmd}
function M.parse_ps(text)
  local list = {}
  for line in text:gmatch("[^\n]+") do
    local pid, etime, cmd = line:match("^%s*(%d+)%s+(%S+)%s+(.+)$")
    if pid then
      list[#list + 1] = { pid = tonumber(pid), etime = etime, cmd = vim.trim(cmd) }
    end
  end
  return list
end

--- processos do usuário, os mais novos primeiro (sem o próprio Neovim) → cb(lista)
function M.list(cb)
  local user = (uv.os_get_passwd() or {}).username or vim.env.USER or ""
  Alvo.capture({ "ps", "-u", user, "-o", "pid=,etime=,args=", "--sort=-start_time" }, function(out)
    -- fora o próprio Neovim: o processo da tela (pai) e o que roda este código
    local me, parent = uv.os_getpid(), uv.os_getppid()
    cb(vim.tbl_filter(function(p)
      return p.pid ~= me and p.pid ~= parent and not p.cmd:find("^ps %-u ")
    end, M.parse_ps(out)))
  end)
end

---------------------------------------------------------------
-- Permissão para anexar (ptrace)
---------------------------------------------------------------
---@return integer? 0 livre · 1 só filhos · 2 só root · 3 ninguém · nil sem Yama
function M.ptrace_scope()
  return tonumber(vim.trim(read("/proc/sys/kernel/yama/ptrace_scope") or ""))
end

--- `pid` descende de `ancestor`?
function M.descends(pid, ancestor)
  for _ = 1, 64 do
    local stat = read("/proc/" .. pid .. "/stat")
    -- "pid (nome com espaços) estado ppid …": o ppid vem depois do último ")"
    local ppid = stat and tonumber(stat:match("^.*%)%s+%S+%s+(%d+)"))
    if not ppid or ppid <= 1 then
      return false
    elseif ppid == ancestor then
      return true
    end
    pid = ppid
  end
  return false
end

--- por que este usuário não consegue anexar a `pid` (nil = consegue)
---@param scope? integer para testes
---@param itself? boolean quem lê é o próprio Neovim (não um gdb/strace iniciado agora)
function M.blocked(pid, scope, itself)
  if scope == nil then
    scope = M.ptrace_scope()
  end
  if not scope or scope == 0 or uv.getuid() == 0 then
    return nil
  elseif scope == 1 then
    return not (itself and M.descends(pid, uv.os_getpid()))
        and "o kernel só deixa anexar a processos iniciados pelo próprio depurador (ptrace_scope=1)"
      or nil
  end
  return scope == 2 and "só o administrador pode anexar (ptrace_scope=2)"
    or "anexar está desligado neste sistema até reiniciar (ptrace_scope=3)"
end

--- Chama run(prefixo) com {} ou {"sudo"}; se o kernel bloqueia, explica e deixa escolher.
--- `sudo_ok` = false: a ação não roda num terminal (debugger do Neovim, leitura direta)
--- `itself` = true: a leitura é feita pelo próprio Neovim
function M.guard(pid, run, sudo_ok, itself)
  local why = M.blocked(pid, nil, itself)
  if not why then
    return run({})
  end
  local scope = M.ptrace_scope()
  notify(("Não dá para anexar ao processo %d direto: %s."):format(pid, why), vim.log.levels.WARN)
  local options = {}
  if sudo_ok ~= false then
    options[#options + 1] = "Usar sudo só neste comando"
  end
  if scope == 1 then
    options[#options + 1] = "Liberar até reiniciar o PC (mostra o comando antes)"
  end
  options[#options + 1] = "Cancelar"
  vim.ui.select(options, { prompt = "Anexar ao processo " .. pid }, function(choice)
    if not choice or choice == "Cancelar" then
      return
    elseif choice:find("sudo", 1, true) then
      return run({ "sudo" })
    end
    require("custom.servidores.executar_com_previa").confirm_run(
      nil,
      "Liberar anexar a processos (até reiniciar)",
      "sudo sysctl kernel.yama.ptrace_scope=0",
      function(code)
        if code == 0 then
          run({})
        end
      end,
      {
        "Com 0, qualquer programa seu pode ler a memória dos seus outros programas",
        "(navegador, gerenciador de senhas). Volta ao normal ao reiniciar, ou com:",
        "  sudo sysctl kernel.yama.ptrace_scope=1",
      }
    )
  end)
end

---------------------------------------------------------------
-- Terminal e registro (strace/ltrace gravam num arquivo, aberto ao terminar)
---------------------------------------------------------------
local function terminal(cmd, title, on_exit)
  require("custom.servidores.executar_com_previa").terminal(cmd, title, on_exit)
end

local function log_path(tool, id)
  local dir = vim.fn.stdpath("cache") .. "/reverso"
  vim.fn.mkdir(dir, "p")
  return ("%s/%s-%s.log"):format(dir, tool, id)
end

local function open_log(tool, log)
  return function()
    local st = uv.fs_stat(log)
    if not st or st.size == 0 then
      return notify(
        tool == "ltrace"
            and "ltrace não registrou nada: ele só vê programa com ligação tardia. Compile com -no-pie -Wl,-z,lazy"
          or (tool .. " não registrou nada (o programa chegou a rodar?)"),
        vim.log.levels.WARN
      )
    end
    vim.cmd("botright vsplit " .. vim.fn.fnameescape(log))
    vim.bo.readonly = true
    vim.cmd("normal! G")
  end
end

--- gdb com a sintaxe Intel; o GEF entra sozinho se estiver no ~/.gdbinit
local GDB = { "gdb", "-q", "-ex", "set disassembly-flavor intel" }

--- comando (lista) que anexa `tool` ao processo
function M.attach_cmd(tool, pid, log)
  if tool == "gdb" then
    return vim.list_extend(vim.deepcopy(GDB), { "-p", tostring(pid) })
  end
  return { tool, "-f", "-o", log, "-p", tostring(pid) }
end

--- comando (lista) que inicia `path` já sob `tool`
function M.start_cmd(tool, path, args, log)
  local cmd = tool == "gdb" and vim.list_extend(vim.deepcopy(GDB), { "--args" })
    or tool == "valgrind" and {
      "valgrind",
      "--leak-check=full",
      "--show-leak-kinds=all",
      "--track-origins=yes",
      "--log-file=" .. log,
    }
    or { tool, "-f", "-o", log, "--" }
  cmd[#cmd + 1] = path
  return vim.list_extend(cmd, args or {})
end

function M.attach(tool, pid)
  if not M.supported() then
    return
  elseif not Alvo.bin(tool) then
    return Alvo.missing(tool)
  end
  local log = log_path(tool, pid)
  M.guard(pid, function(prefix)
    local cmd = vim.list_extend(vim.deepcopy(prefix), M.attach_cmd(tool, pid, log))
    if tool ~= "gdb" then
      notify(tool .. " anexado ao processo " .. pid .. ": Ctrl-C no terminal para parar e ver o registro")
    end
    terminal(cmd, tool .. " · processo " .. pid, tool ~= "gdb" and open_log(tool, log) or nil)
  end)
end

--- debugger do Neovim (DAP, codelldb) anexado ao processo: breakpoints no código-fonte
function M.attach_dap(pid)
  if not M.supported() then
    return
  end
  M.guard(pid, function()
    local ok, dap = pcall(require, "dap")
    if not ok then
      return notify("O debugger do Neovim (nvim-dap) não está carregado", vim.log.levels.WARN)
    end
    dap.run({ type = "codelldb", request = "attach", name = "Anexar ao processo " .. pid, pid = pid })
  end, false)
end

--- Pergunta antes de EXECUTAR um arquivo que não saiu do runner desta config
function M.confirm_exec(path, cb)
  local runner_dir = vim.fs.normalize(require("custom.codigo.executar_projeto").tmpbin)
  if M.trusted[path] or vim.startswith(vim.fs.normalize(path), runner_dir .. "/") then
    return cb()
  end
  ui.ask_yes(
    ("Isto EXECUTA %s neste PC. Se não confia no arquivo, rode num container. Executar?"):format(vim.fs.basename(path)),
    function()
      M.trusted[path] = true
      cb()
    end,
    true
  )
end

--- Inicia `path` sob gdb, strace, ltrace ou valgrind (pergunta os argumentos).
--- Sem a ferramenta neste sistema (macOS/Windows, ou Linux sem ela), vai para o
--- laboratório Linux (container, reverso/laboratorio_linux.lua).
function M.start(tool, path)
  local Lab = require("custom.reverso.laboratorio_linux")
  if Lab.wanted(tool) then
    local kind = Alvo.kind(path)
    return M.confirm_exec(path, function()
      ui.input("Argumentos do programa (vazio = nenhum)", "", function(text)
        local log = log_path(tool, vim.fs.basename(path))
        Lab.run(
          tool,
          path,
          kind,
          require("custom.codigo.cmake").split_args(text),
          vim.fs.dirname(log),
          vim.fs.basename(log),
          tool ~= "gdb" and open_log(tool, log) or nil
        )
      end)
    end)
  end
  if tool ~= "gdb" and not M.supported() then
    return
  elseif not Alvo.bin(tool) then
    return Alvo.missing(tool)
  elseif not Alvo.native[Alvo.kind(path) or ""] then
    return notify("Iniciar no " .. tool .. ": só programas de código de máquina (ELF, PE, Mach-O)", vim.log.levels.WARN)
  end
  M.confirm_exec(path, function()
    ui.input("Argumentos do programa (vazio = nenhum)", "", function(text)
      local args = require("custom.codigo.cmake").split_args(text)
      local log = log_path(tool, vim.fs.basename(path))
      terminal(
        M.start_cmd(tool, path, args, log),
        tool .. " · " .. vim.fs.basename(path),
        tool ~= "gdb" and open_log(tool, log) or nil
      )
    end)
  end)
end

---------------------------------------------------------------
-- /proc: mapas de memória, arquivos abertos, ambiente
---------------------------------------------------------------
--- /proc/PID/maps → {from, to (números), perms, offset, name}
function M.parse_maps(text)
  local rows = {}
  for line in text:gmatch("[^\n]+") do
    local from, to, perms, offset, name = line:match("^(%x+)%-(%x+) (%S+) (%x+) %S+ %d+%s*(.*)$")
    if from then
      rows[#rows + 1] = { from = O.hex(from), to = O.hex(to), perms = perms, offset = offset, name = name }
    end
  end
  return rows
end

local function link(path)
  return uv.fs_readlink(path) or "(sem permissão)"
end

--- Texto com o que /proc conta do processo → linhas (nil = processo sumiu)
function M.info_lines(pid)
  local base = "/proc/" .. pid
  local maps = read(base .. "/maps")
  if not uv.fs_stat(base) then
    return nil
  end
  local lines = {
    "== Processo " .. pid,
    "",
    "  Programa   " .. link(base .. "/exe"),
    "  Pasta      " .. link(base .. "/cwd"),
    "  Comando    " .. vim.trim(((read(base .. "/cmdline") or ""):gsub("%z", " "))),
    "",
    "== Arquivos abertos",
  }
  local fds = {}
  for name in vim.fs.dir(base .. "/fd") do
    fds[#fds + 1] = tonumber(name)
  end
  table.sort(fds)
  for _, fd in ipairs(fds) do
    lines[#lines + 1] = ("  %3d  %s"):format(fd, link(base .. "/fd/" .. fd))
  end
  if #fds == 0 then
    lines[#lines + 1] = "  (sem permissão para ver)"
  end
  vim.list_extend(lines, { "", "== Bibliotecas carregadas" })
  local rows, seen = M.parse_maps(maps or ""), {}
  for _, r in ipairs(rows) do
    if r.name:find("%.so") and not seen[r.name] then
      seen[r.name] = true
      lines[#lines + 1] = "  " .. r.name
    end
  end
  vim.list_extend(lines, { "", "== Mapa de memória  (início-fim  permissões  tamanho  origem)" })
  for _, r in ipairs(rows) do
    lines[#lines + 1] = ("  %012x-%012x  %s  %9s  %s"):format(r.from, r.to, r.perms, Alvo.size_text(r.to - r.from), r.name)
  end
  if #rows == 0 then
    lines[#lines + 1] = "  (sem permissão para ler /proc/" .. pid .. "/maps)"
  end
  return lines
end

function M.maps(pid)
  local lines = M.supported() and M.info_lines(pid)
  if lines == nil then
    return notify("O processo " .. pid .. " não existe mais", vim.log.levels.WARN)
  elseif lines then
    Alvo.show("processo " .. pid, lines, "text")
  end
end

--- variáveis de ambiente do processo (podem conter senhas: só aparecem a pedido)
function M.environ(pid)
  local text = M.supported() and read("/proc/" .. pid .. "/environ")
  if text == nil then
    return notify("Sem permissão para ler o ambiente do processo " .. pid, vim.log.levels.WARN)
  elseif text then
    local vars = vim.split(text, "%z", { trimempty = true })
    table.sort(vars)
    Alvo.show("ambiente " .. pid, vars, "sh")
  end
end

--- Copia [from, to) da memória do processo para um arquivo → caminho | nil, motivo
function M.read_memory(pid, from, to, out)
  local fd, err = uv.fs_open("/proc/" .. pid .. "/mem", "r", 0)
  if not fd then
    return nil, err
  end
  local f = assert(io.open(out, "wb"))
  local pos, total = from, 0
  while pos < to do
    local chunk = uv.fs_read(fd, math.min(1024 * 1024, to - pos), pos)
    if not chunk or #chunk == 0 then
      break
    end
    f:write(chunk)
    pos, total = pos + #chunk, total + #chunk
  end
  f:close()
  uv.fs_close(fd)
  if total == 0 then
    os.remove(out)
    return nil, "o kernel não deixou ler esta região"
  end
  return out
end

--- Escolhe uma região legível do processo e abre no editor hex (cópia: o processo não muda)
function M.dump(pid)
  if not M.supported() then
    return
  end
  M.guard(pid, function()
    local rows = vim.tbl_filter(function(r)
      return r.perms:sub(1, 1) == "r" and r.name ~= "[vvar]" and r.name ~= "[vsyscall]" and r.name ~= "[vvar_vclock]"
    end, M.parse_maps(read("/proc/" .. pid .. "/maps") or ""))
    if #rows == 0 then
      return notify("Sem permissão para ler os mapas do processo " .. pid, vim.log.levels.WARN)
    end
    vim.ui.select(rows, {
      prompt = "Região da memória do processo " .. pid,
      format_item = function(r)
        return ("%012x  %s  %9s  %s"):format(r.from, r.perms, Alvo.size_text(r.to - r.from), r.name ~= "" and r.name or "(anônima)")
      end,
    }, function(r)
      if not r then
        return
      end
      local to = math.min(r.to, r.from + M.max_dump)
      local out = ("%s/reverso/mem-%d-%x.bin"):format(vim.fn.stdpath("cache"), pid, r.from)
      vim.fn.mkdir(vim.fs.dirname(out), "p")
      local file, why = M.read_memory(pid, r.from, to, out)
      if not file then
        return notify(("Não consegui ler a memória do processo %d: %s"):format(pid, tostring(why)), vim.log.levels.ERROR)
      end
      notify(
        ("Cópia de %s em %s%s"):format(
          Alvo.size_text(to - r.from),
          vim.fn.fnamemodify(file, ":~"),
          to < r.to and " (região maior: só o começo)" or ""
        )
      )
      require("custom.reverso.editor_hex").open(file)
    end)
  end, false, true)
end

--- core dump do processo inteiro (gcore, vem com o gdb): abre depois com `gdb programa core`
function M.core(pid)
  if not M.supported() then
    return
  elseif not Alvo.bin("gcore") then
    return Alvo.missing("gcore (vem com o gdb)")
  end
  local out = ("%s/reverso/core-%d"):format(vim.fn.stdpath("cache"), pid)
  vim.fn.mkdir(vim.fs.dirname(out), "p")
  M.guard(pid, function(prefix)
    terminal(vim.list_extend(vim.deepcopy(prefix), { "gcore", "-o", out, tostring(pid) }), "gcore · processo " .. pid, function(code)
      if code == 0 then
        notify(("Core em %s.%d · abra com: gdb %s %s.%d"):format(vim.fn.fnamemodify(out, ":~"), pid, link("/proc/" .. pid .. "/exe"), out, pid))
      end
    end)
  end)
end

---------------------------------------------------------------
-- Menus
---------------------------------------------------------------
M.actions = {
  { "Depurar no gdb (terminal)", function(pid) M.attach("gdb", pid) end },
  { "Depurar no Neovim (breakpoints no fonte)", function(pid) M.attach_dap(pid) end },
  { "strace: chamadas ao sistema", function(pid) M.attach("strace", pid) end },
  { "ltrace: chamadas a bibliotecas", function(pid) M.attach("ltrace", pid) end },
  { "Memória, bibliotecas e arquivos abertos", function(pid) M.maps(pid) end },
  { "Copiar uma região da memória para o editor hex", function(pid) M.dump(pid) end },
  { "Core dump do processo inteiro (gcore)", function(pid) M.core(pid) end },
  { "Variáveis de ambiente (pode mostrar senhas)", function(pid) M.environ(pid) end },
}

function M.menu(pid, cmd)
  vim.ui.select(M.actions, {
    prompt = ("Processo %d · %s"):format(pid, cmd and cmd:sub(1, 40) or ""),
    format_item = function(a)
      return a[1]
    end,
  }, function(a)
    if a then
      a[2](pid)
    end
  end)
end

--- Escolhe um processo seu e abre o menu dele
function M.pick()
  if not M.supported() then
    return
  end
  M.list(function(list)
    if #list == 0 then
      return notify("Nenhum processo seu além do Neovim", vim.log.levels.WARN)
    end
    vim.ui.select(list, {
      prompt = "Processo (os mais novos primeiro)",
      format_item = function(p)
        -- comando comprido não encosta na borda do seletor
        local cmd = vim.fn.strchars(p.cmd) > 48 and (vim.fn.strcharpart(p.cmd, 0, 47) .. "…") or p.cmd
        return ("%7d  %10s  %s"):format(p.pid, p.etime, cmd)
      end,
    }, function(p)
      if p then
        M.menu(p.pid, p.cmd)
      end
    end)
  end)
end

return M
