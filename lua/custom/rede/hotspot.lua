------------------------------------------------------------------
-- REDE · HOTSPOT / INTERNET DO CELULAR: quando a rede local bloqueia tudo,
-- a saída mais simples é usar a internet do celular (cabo USB ou Wi-Fi do
-- celular) ou criar um hotspot deste PC. Usa o NetworkManager (nmcli).
------------------------------------------------------------------
local M = {}
local O = require("custom.base.os") -- Linux / macOS / Windows
local ui = require("custom.base.ui")
local Lista = require("custom.base.lista")
local Exec = require("custom.servidores.executar")
local notify = ui.notifier("Hotspot")

--- rota padrão de agora ("por onde a internet sai") → cb("wlan0 via 192.168.0.1")
local function default_route(cb)
  vim.system(
    O.shell("ip route show default 2>/dev/null | head -1"),
    { text = true },
    vim.schedule_wrap(function(res)
      cb(vim.trim(res.stdout or ""))
    end)
  )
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
      local list = {}
      for line in (res.stdout or ""):gmatch("[^\n]+") do
        local dev, typ, st, conn = line:match("^(.-):(.-):(.-):(.*)$")
        if dev and typ ~= "loopback" then
          list[#list + 1] = { dev = dev, type = typ, state = st, conn = conn }
        end
      end
      cb(list)
    end)
  )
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
          if not devs then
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
          lines[#lines + 1] = "    <CR> num dispositivo: usar ele como saída (rota padrão)"
          for i = 3, 1, -1 do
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
          -- subir a conexão de novo com prioridade de rota a põe como saída padrão
          Exec.confirm_run(
            nil,
            "Usar " .. d.dev .. " como saída",
            ("sudo nmcli connection modify %s ipv4.route-metric 50 && sudo nmcli connection up %s"):format(
              vim.fn.shellescape(d.conn),
              vim.fn.shellescape(d.conn)
            ),
            Exec.finished("Rota padrão", function()
              v.refresh()
            end)
          )
        end,
        "usar como saída",
      },
      {
        "w",
        function(_, v)
          if not O.has("nmcli") then
            return notify("Precisa do nmcli (NetworkManager)", vim.log.levels.WARN)
          end
          ui.input("Nome da rede Wi-Fi (SSID do celular): ", "", function(ssid)
            if ssid == "" then
              return
            end
            ui.input("Senha do Wi-Fi: ", "", function(pass)
              Exec.confirm_run(
                nil,
                "Conectar a " .. ssid,
                ("nmcli device wifi connect %s password %s"):format(vim.fn.shellescape(ssid), vim.fn.shellescape(pass)),
                Exec.finished("Wi-Fi", function()
                  v.refresh()
                end)
              )
            end)
          end)
        end,
        "conectar Wi-Fi",
      },
      {
        "h",
        function()
          if not O.has("nmcli") then
            return notify("Precisa do nmcli (NetworkManager)", vim.log.levels.WARN)
          end
          ui.input("SSID do hotspot a criar: ", "meu-pc", function(ssid)
            if ssid == "" then
              return
            end
            ui.input("Senha (mín. 8 caracteres): ", O.random_hex(5), function(pass)
              if #pass < 8 then
                return notify("A senha precisa de pelo menos 8 caracteres", vim.log.levels.WARN)
              end
              Exec.confirm_run(
                nil,
                "Criar hotspot " .. ssid,
                ("nmcli device wifi hotspot ssid %s password %s"):format(
                  vim.fn.shellescape(ssid),
                  vim.fn.shellescape(pass)
                ),
                Exec.finished("Hotspot")
              )
            end)
          end)
        end,
        "criar hotspot",
      },
    },
  })
end

return M
