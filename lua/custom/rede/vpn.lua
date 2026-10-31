------------------------------------------------------------------
-- REDE · VPN: subir/derrubar WireGuard (wg-quick), OpenVPN e Tailscale.
-- Só mostra o que existe neste PC. Subir/derrubar roda num terminal (wg-quick
-- e openvpn precisam de administrador; o Neovim mostra o comando antes).
------------------------------------------------------------------
local M = {}
local O = require("custom.base.os") -- Linux / macOS / Windows
local ui = require("custom.base.ui")
local Lista = require("custom.base.lista")
local Exec = require("custom.servidores.executar")
local notify = ui.notifier("VPN")

--- interfaces WireGuard ativas agora ("wg show interfaces")
local function wg_active(cb)
  if not O.has("wg") then
    return cb({})
  end
  vim.system(
    { "wg", "show", "interfaces" },
    { text = true },
    vim.schedule_wrap(function(res)
      local set = {}
      for name in (res.stdout or ""):gmatch("%S+") do
        set[name] = true
      end
      cb(set)
    end)
  )
end

--- configs WireGuard disponíveis (nomes em /etc/wireguard/*.conf)
local function wg_configs(cb)
  vim.system(
    O.shell("ls /etc/wireguard/*.conf 2>/dev/null"),
    { text = true },
    vim.schedule_wrap(function(res)
      local names = {}
      for path in (res.stdout or ""):gmatch("[^\n]+") do
        names[#names + 1] = vim.fn.fnamemodify(vim.trim(path), ":t:r")
      end
      cb(names)
    end)
  )
end

--- estado do Tailscale ("tailscale status" → online? IP)
local function tailscale_state(cb)
  if not O.has("tailscale") then
    return cb(nil)
  end
  vim.system(
    { "tailscale", "status", "--json" },
    { text = true },
    vim.schedule_wrap(function(res)
      local ok, j = pcall(vim.json.decode, res.stdout or "")
      if not ok or type(j) ~= "table" then
        return cb({ up = false })
      end
      local self_ip = j.Self and j.Self.TailscaleIPs and j.Self.TailscaleIPs[1]
      cb({ up = j.BackendState == "Running", ip = self_ip })
    end)
  )
end

function M.open()
  Lista.view({
    title = "VPN",
    fit = true,
    every = 10,
    render = function(set)
      wg_active(function(active)
        wg_configs(function(configs)
          tailscale_state(function(ts)
            local lines, items, hl = {}, {}, {}
            local function title(s)
              lines[#lines + 1] = s
              hl[#hl + 1] = { #lines - 1, "Title" }
            end

            title("  WIREGUARD" .. (O.has("wg-quick") and "" or "  (instale wireguard-tools)"))
            if #configs == 0 then
              lines[#lines + 1] = "    (nenhuma config em /etc/wireguard — A importa um arquivo)"
            end
            for _, name in ipairs(configs) do
              local on = active[name]
              lines[#lines + 1] = ("    %s %s"):format(on and "● ligada" or "○", name)
              items[#lines] = { kind = "wg", name = name, on = on }
              hl[#hl + 1] = { #lines - 1, on and "DiagnosticOk" or "Comment" }
            end

            lines[#lines + 1] = ""
            title("  OPENVPN" .. (O.has("openvpn") and "" or "  (instale openvpn)"))
            lines[#lines + 1] = "    <CR> aqui pede um arquivo .ovpn e sobe num terminal"
            items[#lines] = { kind = "ovpn" }
            hl[#hl + 1] = { #lines - 1, "Comment" }

            lines[#lines + 1] = ""
            title("  TAILSCALE" .. (O.has("tailscale") and "" or "  (instale tailscale)"))
            if ts then
              lines[#lines + 1] = ("    %s%s"):format(
                ts.up and "● ligado" or "○ desligado",
                ts.ip and ("  " .. ts.ip) or ""
              )
              items[#lines] = { kind = "tailscale", on = ts.up }
              hl[#hl + 1] = { #lines - 1, ts.up and "DiagnosticOk" or "Comment" }
            end

            lines[#lines + 1] = ""
            lines[#lines + 1] = "  <CR> liga/desliga · A importa WireGuard · confira a saída em <leader>kis"
            hl[#hl + 1] = { #lines - 1, "Comment" }
            set(lines, items, hl)
          end)
        end)
      end)
    end,
    keys = {
      {
        "<CR>",
        function(it, v)
          if not it then
            return
          end
          if it.kind == "wg" then
            if not O.has("wg-quick") then
              return notify("Instale o wireguard-tools (wg-quick) para subir a VPN", vim.log.levels.WARN)
            end
            local action = it.on and "down" or "up"
            Exec.confirm_run(
              nil,
              ("WireGuard %s %s"):format(action, it.name),
              ("sudo wg-quick %s %s"):format(action, it.name),
              Exec.finished("WireGuard " .. action, function()
                v.refresh()
              end)
            )
          elseif it.kind == "ovpn" then
            ui.input("Arquivo .ovpn: ", vim.fn.getcwd() .. "/", function(path)
              if path == "" then
                return
              end
              Exec.confirm_run(
                nil,
                "OpenVPN",
                ("sudo openvpn --config %s"):format(vim.fn.shellescape(vim.fn.expand(path))),
                nil
              )
            end, "file")
          elseif it.kind == "tailscale" then
            local cmd = it.on and "tailscale down" or "tailscale up"
            Exec.confirm_run(
              nil,
              "Tailscale",
              cmd,
              Exec.finished("Tailscale", function()
                v.refresh()
              end)
            )
          end
        end,
        "liga/desliga",
      },
      {
        "A",
        function(_, v)
          ui.input("Arquivo .conf do WireGuard para importar: ", vim.fn.getcwd() .. "/", function(path)
            path = vim.fn.expand(path)
            if path == "" or vim.fn.filereadable(path) == 0 then
              return notify("Arquivo não encontrado: " .. path, vim.log.levels.WARN)
            end
            local name = vim.fn.fnamemodify(path, ":t:r")
            Exec.confirm_run(
              nil,
              "Importar WireGuard " .. name,
              ("sudo install -m600 %s /etc/wireguard/%s.conf"):format(vim.fn.shellescape(path), name),
              Exec.finished("Importar", function()
                v.refresh()
              end)
            )
          end, "file")
        end,
        "importar WireGuard",
      },
    },
  })
end

--- lualine: "" ou "󰖂 wg0"
function M.status()
  return require("custom.rede.saida").status()
end

return M
