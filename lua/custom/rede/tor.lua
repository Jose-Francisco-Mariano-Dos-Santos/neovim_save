------------------------------------------------------------------
-- REDE · TOR: ligar/desligar o Tor (SOCKS em 127.0.0.1:9050), usá-lo como
-- proxy do Neovim, pedir uma identidade nova e embrulhar comandos com
-- torsocks. Funciona de três jeitos, conforme o que este PC permite:
--   • usuário  → systemctl --user (não precisa de root; se houver a unit)
--   • sistema  → sudo systemctl   (vale para o PC inteiro; precisa de root)
--   • agora    → roda o `tor` num terminal (usuário, sem root, sem systemd)
-- A tela só oferece os modos que de fato dão para usar aqui.
------------------------------------------------------------------
local M = {}
local O = require("custom.base.sistema_operacional") -- Linux / macOS / Windows
local ui = require("custom.base.avisos_e_perguntas")
local Lista = require("custom.base.janela_de_lista")
local Exec = require("custom.servidores.executar_com_previa")
local notify = ui.notifier("Tor")

M.SOCKS = "127.0.0.1:9050"

--- existe a unit do tor no systemd? (não precisa de root só para ler)
local function unit_exists(user)
  if not O.has("systemctl") then
    return false
  end
  local argv = user and { "systemctl", "--user", "cat", "tor.service" } or { "systemctl", "cat", "tor.service" }
  local ok, proc = pcall(vim.system, argv, { text = true })
  return ok and proc:wait(3000).code == 0
end

--- modos disponíveis NESTE PC (na ordem do menos para o mais invasivo)
function M.modes()
  local m = {}
  if O.is_win then
    return m -- ver WINDOWS abaixo
  end
  if unit_exists(true) then
    m[#m + 1] = { how = "user", label = "Usuário — systemctl --user (sem root)" }
  end
  if O.has("sudo") and unit_exists(false) then
    m[#m + 1] = { how = "system", label = "Sistema inteiro — sudo systemctl (precisa de root)" }
  end
  if O.has("tor") then
    m[#m + 1] = { how = "fg", label = "Agora — rodar o tor num terminal (usuário, sem root)" }
  end
  return m
end

-- M.modes() pergunta ao systemd (bloqueia alguns ms): a tela calcula uma vez por
-- abertura, não a cada redesenho nem a cada tecla
local cached_modes
local function modes()
  cached_modes = cached_modes or M.modes()
  return cached_modes
end

-- ligar/desligar daqui usa systemd, sudo e kill: Linux e macOS
local WINDOWS = "No Windows o Tor vem com o Tor Browser: abra-o e use o proxy "
  .. "socks5://127.0.0.1:9150 em <leader>kip (esta tela liga/desliga o Tor só no Linux e no macOS)."

-- comandos por modo e ação. fg (primeiro plano) não tem "stop" via systemd:
-- desligar é encerrar o processo aberto por esta tela, e só ele (a Central e o
-- endereço .onion têm o Tor deles). O PID fica num arquivo deste Neovim.
local function fg_command(action)
  local start = 'echo $$ > "$arq"; exec tor'
  local lines = {
    "arq=" .. O.quote(vim.fn.stdpath("run") .. "/tor-terminal-" .. vim.uv.os_getpid() .. ".pid"),
    'pid=$(cat "$arq" 2>/dev/null || true)',
    -- o número pode ter passado para outro programa: só vale se ainda for um tor
    [[aberto() { [ -n "$pid" ] && ps -p "$pid" -o comm= 2>/dev/null | grep -qE '(^|/)tor$'; }]],
  }
  if action == "start" then
    lines[#lines + 1] = 'if aberto; then echo "O Tor desta tela já está ligado."; exit 0; fi'
    lines[#lines + 1] = start
    return table.concat(lines, "\n")
  end
  vim.list_extend(lines, {
    'if ! aberto; then echo "Nenhum Tor aberto por esta tela. Se ele está ligado, foi por outro modo ou por outro programa."; exit 1; fi',
    'kill "$pid"',
    "n=0; while aberto && [ $n -lt 40 ]; do sleep 0.5; n=$((n+1)); done",
    'if aberto; then echo "O Tor não encerrou em 20 s."; exit 1; fi',
    'rm -f "$arq"',
  })
  if action == "newnym" then
    lines[#lines + 1] = start
  end
  return table.concat(lines, "\n")
end

--- "newnym" = identidade nova. O jeito certo é o sinal NEWNYM pela porta de
--- controle; sem ela, reiniciar o Tor dá circuitos (e IP de saída) novos de
--- verdade. SIGHUP (reload) só relê a configuração — NÃO troca de identidade.
function M.command(how, action)
  local act = action == "newnym" and "restart" or action
  if how == "user" then
    return ("systemctl --user %s tor"):format(act), false
  elseif how == "system" then
    return ("sudo systemctl %s tor"):format(act), true
  else -- fg (primeiro plano): sem systemd
    return fg_command(action), false
  end
end
local command = M.command

--- escolhe o modo (só pergunta se houver mais de um) → cb(how)
local function pick_mode(prompt, cb)
  if O.is_win then
    return notify(WINDOWS, vim.log.levels.WARN)
  end
  local m = modes()
  if #m == 0 then
    return notify("O 'tor' não está instalado neste PC (instale o pacote tor).", vim.log.levels.WARN)
  end
  if #m == 1 then
    return cb(m[1].how)
  end
  ui.select(m, prompt, function(x)
    return x.label
  end, function(x)
    cb(x.how)
  end)
end

local function do_action(how, action, title, refresh)
  local cmd, admin = command(how, action)
  Exec.confirm_run(
    nil,
    title,
    cmd,
    Exec.finished(title, function()
      if refresh then
        vim.defer_fn(refresh, 1500)
      end
    end),
    nil,
    { admin = admin }
  )
end

--- o Tor está respondendo no SOCKS? → cb(up, ip_ou_nil)
local function tor_check(cb)
  vim.system(
    { "curl", "-s", "--max-time", "10", "--socks5-hostname", M.SOCKS, "https://api.ipify.org" },
    { text = true },
    vim.schedule_wrap(function(res)
      local ip = vim.trim(res.stdout or "")
      cb(res.code == 0 and ip ~= "", ip ~= "" and ip or nil)
    end)
  )
end

function M.open()
  cached_modes = nil
  Lista.view({
    title = "Tor",
    fit = true,
    every = 15,
    render = function(set)
      tor_check(function(up, ip)
        local lines, hl = {}, {}
        local function title(s)
          lines[#lines + 1] = s
          hl[#hl + 1] = { #lines - 1, "Title" }
        end
        title("  TOR (SOCKS " .. M.SOCKS .. ")")
        lines[#lines + 1] = "    " .. (up and ("● ligado · saindo por " .. (ip or "?")) or "○ desligado")
        hl[#hl + 1] = { #lines - 1, up and "DiagnosticOk" or "Comment" }

        local list = modes()
        lines[#lines + 1] = ""
        title("  MODOS QUE DÁ PARA USAR AQUI")
        if O.is_win then
          lines[#lines + 1] = "    (no Windows: abra o Tor Browser; o SOCKS dele é 127.0.0.1:9150)"
          hl[#hl + 1] = { #lines - 1, "DiagnosticWarn" }
        elseif #list == 0 then
          lines[#lines + 1] = "    (nenhum — instale o pacote 'tor': :DevCheck)"
          hl[#hl + 1] = { #lines - 1, "DiagnosticWarn" }
        end
        for _, m in ipairs(list) do
          lines[#lines + 1] = "    • " .. m.label
          hl[#hl + 1] = { #lines - 1, "Comment" }
        end

        lines[#lines + 1] = ""
        title("  AÇÕES")
        for _, l in ipairs({
          "    s  ligar      x  desligar",
          "    n  identidade nova (novo circuito)",
          "    t  usar como proxy do Neovim (socks5://" .. M.SOCKS .. ")",
          "    w  rodar um comando via torsocks",
        }) do
          lines[#lines + 1] = l
          hl[#hl + 1] = { #lines - 1, "Comment" }
        end
        set(lines, {}, hl)
      end)
    end,
    keys = {
      {
        "s",
        function(_, v)
          pick_mode("Ligar o Tor como", function(how)
            do_action(how, "start", "Tor ligar (" .. how .. ")", v.refresh)
          end)
        end,
        "ligar",
      },
      {
        "x",
        function(_, v)
          pick_mode("Desligar o Tor em", function(how)
            do_action(how, "stop", "Tor desligar (" .. how .. ")", v.refresh)
          end)
        end,
        "desligar",
      },
      {
        "n",
        function(_, v)
          pick_mode("Identidade nova via", function(how)
            do_action(how, "newnym", "Tor: identidade nova — reinicia o Tor (" .. how .. ")", v.refresh)
          end)
        end,
        "identidade nova",
      },
      {
        "t",
        function()
          tor_check(function(up)
            if not up then
              return notify("O Tor não está respondendo ainda — ligue com 's' primeiro.", vim.log.levels.WARN)
            end
            require("custom.rede.proxy").enable("socks5://" .. M.SOCKS)
          end)
        end,
        "usar como proxy",
      },
      {
        "w",
        function()
          if not O.has("torsocks") then
            return notify("Instale o torsocks para embrulhar comandos", vim.log.levels.WARN)
          end
          ui.input("Comando via torsocks: ", "curl -s https://check.torproject.org/api/ip; echo", function(cmd)
            if cmd ~= "" then
              Exec.terminal({ "torsocks", O.has("bash") and "bash" or "sh", "-c", cmd }, "torsocks")
            end
          end)
        end,
        "comando via torsocks",
      },
    },
  })
end

return M
