------------------------------------------------------------------
-- REDE · HOTSPOT / INTERNET DO CELULAR: quando a rede local bloqueia tudo,
-- a saída mais simples é usar a internet do celular (cabo USB ou Wi-Fi do
-- celular) ou criar um hotspot deste PC. Usa o NetworkManager (nmcli).
------------------------------------------------------------------
local M = {}
local O = require("custom.base.sistema_operacional") -- Linux / macOS / Windows
local ui = require("custom.base.avisos_e_perguntas")
local Lista = require("custom.base.janela_de_lista")
local Exec = require("custom.servidores.executar_com_previa")
local Segura = require("custom.base.acao_segura")
local notify = ui.notifier("Hotspot")

local NEED_NMCLI = O.is_linux and "Precisa do nmcli (NetworkManager): :DevCheck"
  or ("No " .. O.name .. " o hotspot e o Wi-Fi são trocados nos ajustes do sistema (veja a tela).")

--- rota padrão de agora ("por onde a internet sai") → cb("wlan0 via 192.168.0.1")
local function default_route(cb)
  local ok = pcall(
    vim.system,
    O.default_route_cmd(), -- muda por sistema: lua/custom/base/sistema_operacional.lua
    { text = true },
    vim.schedule_wrap(function(res)
      -- no macOS vêm duas linhas (gateway / interface): mostra numa só
      cb((vim.trim(res.stdout or ""):gsub("%s*\n%s*", " · ")))
    end)
  )
  if not ok then
    cb("")
  end
end

-- fora do Linux não há nmcli: a tela mostra a rota e diz onde fazer no sistema
local ELSEWHERE = O.is_mac
    and {
      "  No macOS isto é feito nos Ajustes do Sistema:",
      "    • usar o celular: ícone do Wi-Fi na barra → rede do celular (ou cabo USB + 'Acesso Pessoal')",
      "    • criar hotspot:  Ajustes do Sistema → Geral → Compartilhamento → Compartilhamento de Internet",
    }
  or {
    "  No Windows isto é feito nas Configurações:",
    "    • usar o celular: ícone de rede na barra → rede do celular (ou cabo USB + 'Ancoragem USB')",
    "    • criar hotspot:  Configurações → Rede e Internet → Hotspot móvel",
  }

--- saída de `nmcli -t`: campos separados por ":"; dentro deles, ":" vem como "\:" e "\" como "\\"
function M.parse_devices(text)
  local list = {}
  for line in (text or ""):gmatch("[^\r\n]+") do
    local safe = line:gsub("\\(.)", function(c)
      return c == ":" and "\1" or c == "\\" and "\2" or c
    end)
    local f = {}
    for part in (safe .. ":"):gmatch("([^:]*):") do
      f[#f + 1] = (part:gsub("\1", ":"):gsub("\2", "\\"))
    end
    if #f >= 4 and f[2] ~= "loopback" then
      list[#list + 1] = { dev = f[1], type = f[2], state = f[3], conn = f[4] }
    end
  end
  return list
end

--- dispositivos do NetworkManager → cb({ {dev, type, state, conn} })
local function nm_devices(cb)
  if not O.has("nmcli") then
    return cb(nil)
  end
  vim.system(
    { "nmcli", "-t", "-f", "DEVICE,TYPE,STATE,CONNECTION", "device" },
    { text = true },
    vim.schedule_wrap(function(res)
      cb(M.parse_devices(res.stdout))
    end)
  )
end

--- comando que faz a internet sair por `d`. Só no dispositivo, até ele desconectar: a
--- conexão salva não muda (antes a prioridade ficava gravada para sempre)
function M.use_command(d)
  local q = vim.fn.shellescape
  local metric = ("nmcli device modify %s ipv4.route-metric 50"):format(q(d.dev))
  return d.state == "connected" and metric or ("nmcli connection up id %s && %s"):format(q(d.conn), metric)
end

--- volta de `use_command`: a placa retoma o que está salvo; ligada agora, desliga
function M.undo_use(d)
  local q = vim.fn.shellescape
  return d.state == "connected" and "nmcli device reapply " .. q(d.dev) or "nmcli connection down id " .. q(d.conn)
end

--- conectar a outro Wi-Fi: sem internet na rede nova, volta para a de antes
--- --ask: o nmcli pergunta a senha NO TERMINAL; assim ela não fica no comando
--- (prévia, histórico, `ps` de outros usuários da máquina)
function M.wifi_script(ssid, devs)
  local q, before = vim.fn.shellescape, nil
  for _, d in ipairs(devs or {}) do
    if d.type == "wifi" and d.state == "connected" and d.conn ~= "" then
      before = before or d.conn
    end
  end
  return Segura.script({
    fazer = "nmcli --ask device wifi connect " .. q(ssid),
    desfazer = before and "nmcli connection up id " .. q(before) or "nmcli connection down id " .. q(ssid),
    prazo = 180, -- dá tempo de digitar a senha
  })
end

--- qual placa Wi-Fi cria o hotspot: uma livre; senão a conectada, que cai
--- → { dev, drops = conexão que cai|nil } ou nil sem placa Wi-Fi
function M.hotspot_card(devs)
  local busy
  for _, d in ipairs(devs or {}) do
    if d.type == "wifi" then
      if d.state == "disconnected" then
        return { dev = d.dev }
      elseif vim.startswith(d.state, "connect") and not busy then
        busy = { dev = d.dev, drops = d.conn ~= "" and d.conn or d.dev }
      end
    end
  end
  return busy
end

M.before = nil ---@type string? conexão que caiu para dar lugar ao hotspot

--- hotspots deste PC ligados agora → cb({ {dev, conn} })
function M.running(cb)
  nm_devices(function(devs)
    local out, left = {}, 1
    local function done()
      left = left - 1
      if left == 0 then
        cb(out)
      end
    end
    for _, d in ipairs(devs or {}) do
      if d.type == "wifi" and d.state == "connected" and d.conn ~= "" then
        left = left + 1
        vim.system(
          { "nmcli", "-g", "802-11-wireless.mode", "connection", "show", "id", d.conn },
          { text = true },
          vim.schedule_wrap(function(res)
            if vim.trim(res.stdout or "") == "ap" then
              out[#out + 1] = d
            end
            done()
          end)
        )
      end
    end
    done()
  end)
end

--- desliga o hotspot e volta para o Wi-Fi que caiu quando ele foi criado
function M.stop(after)
  if not O.has("nmcli") then
    return notify(NEED_NMCLI, vim.log.levels.WARN)
  end
  M.running(function(list)
    if #list == 0 then
      return notify("Nenhum hotspot deste PC ligado")
    end
    local q = vim.fn.shellescape
    local cmd = ("nmcli connection down id %s"):format(q(list[1].conn))
    if M.before then
      cmd = cmd .. (" && nmcli connection up id %s"):format(q(M.before))
    end
    Exec.confirm_run(nil, "Desligar o hotspot " .. list[1].conn, cmd, function(code)
      Exec.finished("Desligar o hotspot")(code)
      if code == 0 then
        M.before = nil
      end
      if after then
        after()
      end
    end)
  end)
end

local function ask_hotspot(card, after)
  ui.input("SSID do hotspot a criar: ", "meu-pc", function(ssid)
    if ssid == "" then
      return
    end
    ui.input("Senha (mín. 8 caracteres): ", O.random_hex(5), function(pass)
      if #pass < 8 then
        return notify("A senha precisa de pelo menos 8 caracteres", vim.log.levels.WARN)
      end
      local q = vim.fn.shellescape
      local create = ("nmcli device wifi hotspot ifname %s ssid %s password %s"):format(q(card.dev), q(ssid), q(pass))
      Exec.confirm_run(
        nil,
        "Criar hotspot " .. ssid,
        Segura.script({
          fazer = create,
          desfazer = card.drops and ("nmcli connection up id %s"):format(q(card.drops))
            or ("nmcli device disconnect %s"):format(q(card.dev)),
          confirmar = card.drops ~= nil, -- a internet cai de propósito: quem decide é você
        }),
        Segura.terminou("Hotspot", function(ok)
          if ok then
            M.before = card.drops
          end
          if after then
            after()
          end
        end),
        { "A senha aparece neste comando (preciso dela para criar o hotspot)." }
      )
    end)
  end)
end

--- cria o hotspot; se a placa Wi-Fi está em uso, avisa que a conexão cai
function M.create(after)
  if not O.has("nmcli") then
    return notify(NEED_NMCLI, vim.log.levels.WARN)
  end
  nm_devices(function(devs)
    local card = M.hotspot_card(devs)
    if not card then
      return notify("Nenhuma placa Wi-Fi ligada neste PC", vim.log.levels.WARN)
    elseif not card.drops then
      return ask_hotspot(card, after)
    end
    ui.ask_yes(
      ("A placa %s está conectada a “%s”: criar o hotspot derruba essa conexão. "):format(card.dev, card.drops)
        .. "Sem cabo ou celular, o PC fica sem internet. Continuar?",
      function()
        ask_hotspot(card, after)
      end,
      true
    )
  end)
end

function M.open()
  Lista.view({
    title = "Hotspot / internet do celular",
    fit = true,
    every = 10,
    render = function(set)
      default_route(function(route)
        nm_devices(function(devs)
          local lines, items, hl = {}, {}, {}
          local function title(s)
            lines[#lines + 1] = s
            hl[#hl + 1] = { #lines - 1, "Title" }
          end
          title("  SAÍDA DE AGORA (rota padrão)")
          lines[#lines + 1] = "    " .. (route ~= "" and route or "(sem rota padrão — sem internet?)")
          hl[#hl + 1] = { #lines - 1, route ~= "" and "DiagnosticOk" or "DiagnosticWarn" }

          lines[#lines + 1] = ""
          if not O.is_linux then
            vim.list_extend(lines, ELSEWHERE)
            lines[#lines + 1] = ""
            lines[#lines + 1] = "  Depois de trocar, confira a saída em <leader>kis."
            hl[#hl + 1] = { #lines - 1, "Comment" }
            return set(lines, items, hl)
          elseif not devs then
            lines[#lines + 1] = "  O NetworkManager (nmcli) não está disponível — veja as dicas abaixo."
            hl[#hl + 1] = { #lines - 1, "DiagnosticWarn" }
          else
            title("  DISPOSITIVOS DE REDE")
            for _, d in ipairs(devs) do
              -- celular por cabo USB aparece como 'ethernet'/'gsm'; celular por
              -- Wi-Fi é o seu 'wifi' conectado ao hotspot do telefone
              local hint = (d.type == "gsm" and "  ← celular (USB)")
                or ((d.type == "ethernet" and d.dev:match("^usb")) and "  ← provável celular (USB)")
                or ""
              lines[#lines + 1] = ("    %-12s %-10s %-12s %s%s"):format(
                d.dev,
                d.type,
                d.state,
                d.conn ~= "" and d.conn or "—",
                hint
              )
              items[#lines] = d
              if d.state == "connected" then
                hl[#hl + 1] = { #lines - 1, "DiagnosticOk" }
              end
            end
          end

          lines[#lines + 1] = ""
          title("  AÇÕES")
          lines[#lines + 1] = "    w  conectar a uma rede Wi-Fi (hotspot do celular)"
          lines[#lines + 1] = "    h  criar hotspot deste PC (compartilhar a conexão)"
          lines[#lines + 1] = "    x  desligar o hotspot deste PC"
          lines[#lines + 1] = "    <CR> num dispositivo: usar ele como saída até desconectar"
          for i = 4, 1, -1 do
            hl[#hl + 1] = { #lines - i, "Comment" }
          end
          lines[#lines + 1] = ""
          lines[#lines + 1] = "  Dica: ligue o celular por cabo e ative 'ancoragem USB' (USB tethering)."
          hl[#hl + 1] = { #lines - 1, "Comment" }
          set(lines, items, hl)
        end)
      end)
    end,
    keys = {
      {
        "<CR>",
        function(d, v)
          if not (d and d.conn and d.conn ~= "") then
            return notify("Conecte este dispositivo primeiro (tecla w para Wi-Fi)", vim.log.levels.WARN)
          end
          Exec.confirm_run(
            nil,
            "Usar " .. d.dev .. " como saída",
            Segura.script({ fazer = M.use_command(d), desfazer = M.undo_use(d) }),
            Segura.terminou("Rota padrão", function()
              v.refresh()
            end),
            { "Vale até esta conexão cair ou o PC reiniciar: nada fica gravado." }
          )
        end,
        "usar como saída",
      },
      {
        "w",
        function(_, v)
          if not O.has("nmcli") then
            return notify(NEED_NMCLI, vim.log.levels.WARN)
          end
          ui.input("Nome da rede Wi-Fi (SSID do celular): ", "", function(ssid)
            if ssid == "" then
              return
            end
            nm_devices(function(devs)
              Exec.confirm_run(
                nil,
                "Conectar a " .. ssid,
                M.wifi_script(ssid, devs),
                Segura.terminou("Wi-Fi", function()
                  v.refresh()
                end),
                { "A senha é perguntada no terminal, não fica guardada no comando." }
              )
            end)
          end)
        end,
        "conectar Wi-Fi",
      },
      {
        "h",
        function(_, v)
          M.create(v.refresh)
        end,
        "criar hotspot",
      },
      {
        "x",
        function(_, v)
          M.stop(v.refresh)
        end,
        "desligar hotspot",
      },
    },
  })
end

return M
