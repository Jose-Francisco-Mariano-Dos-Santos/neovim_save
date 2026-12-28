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
            return notify(NEED_NMCLI, vim.log.levels.WARN)
          end
          ui.input("Nome da rede Wi-Fi (SSID do celular): ", "", function(ssid)
            if ssid == "" then
              return
            end
            -- --ask: o nmcli pergunta a senha NO TERMINAL; assim ela não fica no
            -- comando (prévia, histórico, `ps` de outros usuários da máquina)
            Exec.confirm_run(
              nil,
              "Conectar a " .. ssid,
              ("nmcli --ask device wifi connect %s"):format(vim.fn.shellescape(ssid)),
              Exec.finished("Wi-Fi", function()
                v.refresh()
              end),
              { "A senha é perguntada no terminal, não fica guardada no comando." }
            )
          end)
        end,
        "conectar Wi-Fi",
      },
      {
        "h",
        function()
          if not O.has("nmcli") then
            return notify(NEED_NMCLI, vim.log.levels.WARN)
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
                Exec.finished("Hotspot"),
                { "A senha aparece neste comando (preciso dela para criar o hotspot)." }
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
