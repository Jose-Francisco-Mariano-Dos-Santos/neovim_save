------------------------------------------------------------------
-- REDE · TOR: ligar/desligar o Tor (SOCKS em 127.0.0.1:9050; o da Central e o do
-- Tor Browser ficam na 9150 e também são reconhecidos), usá-lo como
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

--- os Tor ligados neste PC, em qualquer porta → cb({ {port, name, ip?} }); ip só se a
--- saída foi confirmada pelo site do Tor (sem ip = a porta abriu, mas ainda não conectou)
function M.check(cb)
  local Saida = require("custom.rede.conexao_atual")
  Saida.local_proxies(function(open)
    local tors = vim.tbl_filter(function(p)
      return p.tor
    end, open)
    local out, left = {}, #tors
    if left == 0 then
      return cb(out)
    end
    for i, p in ipairs(tors) do
      vim.system(
        Saida.tor_test_cmd(p.port),
        { text = true },
        vim.schedule_wrap(function(res)
          out[i] = { port = p.port, name = p.name, ip = Saida.tor_ip(res.stdout) }
          left = left - 1
          if left == 0 then
            cb(out)
          end
        end)
      )
    end
  end)
end

--- o primeiro Tor que responde, ou o aviso de que não há → cb(tor)
local function with_tor(cb)
  M.check(function(list)
    for _, t in ipairs(list) do
      if t.ip then
        return cb(t)
      end
    end
    notify(
      list[1] and "O Tor está ligado, mas ainda não conectou. Espere um pouco e tente de novo."
        or "Nenhum Tor ligado: use s para ligar, ou o túnel da Central.",
      vim.log.levels.WARN
    )
  end)
end

function M.open()
  cached_modes = nil
  Lista.view({
    title = "Tor",
    fit = true,
    every = 15,
    render = function(set)
      M.check(function(found)
        local lines, hl = {}, {}
        local function title(s)
          lines[#lines + 1] = s
          hl[#hl + 1] = { #lines - 1, "Title" }
        end
        title("  TOR")
        for _, t in ipairs(found) do
          lines[#lines + 1] = ("    %s 127.0.0.1:%d · %s · %s"):format(
            t.ip and "●" or "◌",
            t.port,
            t.name,
            t.ip and ("saindo por " .. t.ip) or "ligado, mas ainda sem resposta"
          )
          hl[#hl + 1] = { #lines - 1, t.ip and "DiagnosticOk" or "DiagnosticWarn" }
        end
        if #found == 0 then
          lines[#lines + 1] = "    ○ desligado"
          hl[#hl + 1] = { #lines - 1, "Comment" }
        end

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
          "    t  usar como proxy do Neovim (o Tor que estiver respondendo)",
          "    w  rodar um comando via torsocks",
          "    b  pontes (obfs4) do acesso .onion, para rede que bloqueia o Tor",
          "    s, x e n valem para o Tor daqui; o da Central (9150) liga e desliga por lá",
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
          with_tor(function(t)
            require("custom.rede.proxy").enable("socks5://127.0.0.1:" .. t.port)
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
          with_tor(function(t)
            ui.input("Comando via torsocks: ", "curl -s https://check.torproject.org/api/ip; echo", function(cmd)
              if cmd ~= "" then
                local shell = O.has("bash") and "bash" or "sh"
                Exec.terminal({ "torsocks", "-P", tostring(t.port), shell, "-c", cmd }, "torsocks")
              end
            end)
          end)
        end,
        "comando via torsocks",
      },
      {
        "b",
        function(_, v)
          v.close()
          require("custom.servidores.este_pc.acesso_onion").edit_bridges()
        end,
        "pontes do .onion",
      },
    },
  })
end

return M
