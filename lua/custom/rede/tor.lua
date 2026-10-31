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
local O = require("custom.base.os") -- Linux / macOS / Windows
local ui = require("custom.base.ui")
local Lista = require("custom.base.lista")
local Exec = require("custom.servidores.executar")
local notify = ui.notifier("Tor")

M.SOCKS = "127.0.0.1:9050"

--- existe a unit do tor no systemd? (não precisa de root só para ler)
local function unit_exists(user)
  if not O.has("systemctl") then
    return false
  end
  vim.fn.system(user and "systemctl --user cat tor.service 2>/dev/null" or "systemctl cat tor.service 2>/dev/null")
  return vim.v.shell_error == 0
end

--- modos disponíveis NESTE PC (na ordem do menos para o mais invasivo)
function M.modes()
  local m = {}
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

-- comandos por modo e ação. fg (primeiro plano) não tem "stop" via systemd:
-- desligar é fechar o terminal ou matar o processo.
local function command(how, action)
  if how == "user" then
    return ("systemctl --user %s tor"):format(action), false
  elseif how == "system" then
    return ("sudo systemctl %s tor"):format(action), action ~= "reload" -- reload não precisa de janela elevada extra
  else -- fg
    if action == "start" then
      return "tor", false
    elseif action == "stop" then
      return "pkill -x tor || killall tor", false
    else -- reload = identidade nova
      return "pkill -HUP -x tor || killall -HUP tor", false
    end
  end
end

--- escolhe o modo (só pergunta se houver mais de um) → cb(how)
local function pick_mode(prompt, cb)
  local m = M.modes()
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

        local modes = M.modes()
        lines[#lines + 1] = ""
        title("  MODOS QUE DÁ PARA USAR AQUI")
        if #modes == 0 then
          lines[#lines + 1] = "    (nenhum — instale o pacote 'tor')"
          hl[#hl + 1] = { #lines - 1, "DiagnosticWarn" }
        end
        for _, m in ipairs(modes) do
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
        function()
          pick_mode("Identidade nova via", function(how)
            do_action(how, "reload", "Tor: identidade nova (" .. how .. ")")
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
