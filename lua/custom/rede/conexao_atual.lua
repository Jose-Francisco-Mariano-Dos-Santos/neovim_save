------------------------------------------------------------------
-- REDE · SAÍDA: como ESTA máquina chega na internet agora — IP público,
-- país, DNS, se há VPN/proxy/Tor ativos e um teste simples de vazamento
-- (o IP visto direto é diferente do IP visto pelo proxy/VPN?).
-- Só leitura: nada aqui muda a rede; quem muda é proxy.lua/vpn.lua/tor.lua.
------------------------------------------------------------------
local M = {}
local uv = vim.uv
local O = require("custom.base.sistema_operacional") -- Linux / macOS / Windows
local Lista = require("custom.base.janela_de_lista")
local notify = require("custom.base.avisos_e_perguntas").notifier("Rede")

-- nomes de interface que denunciam uma VPN, comparados em minúsculas: no Linux
-- e no macOS são curtos (wg0, tun0, utun4); no Windows é o nome da placa
-- ("Tailscale", "WireGuard Tunnel", "OpenVPN TAP-Windows6")
local VPN_PATTERNS = {
  "^wg[%d%-_]", -- wg0, wg-casa
  "^wg$",
  "^tun%d",
  "^tap%d",
  "^utun%d", -- macOS (WireGuard, OpenVPN, Tailscale)
  "^ppp%d",
  "^wt%d", -- warp / netbird
  "^tailscale",
  "^nordlynx",
  "^proton",
  "^mullvad",
  "wireguard",
  "openvpn",
}

--- o nome da interface tem cara de VPN?
function M.is_vpn_name(name)
  name = name:lower()
  for _, p in ipairs(VPN_PATTERNS) do
    if name:find(p) then
      return true
    end
  end
  return false
end

--- das interfaces do sistema (formato do uv.interface_addresses), as que são VPN
--- ligada → { {name, ip} }. Só conta quem tem IPv4: o macOS mantém utun0..3 do
--- próprio sistema sempre de pé, só com IPv6, e isso não é uma VPN sua.
function M.vpn_from(ifaces)
  local out = {}
  for name, addrs in pairs(ifaces or {}) do
    if M.is_vpn_name(name) then
      local ip
      for _, a in ipairs(addrs) do
        if (a.family == "inet" or a.family == "ipv4") and not a.internal then
          ip = a.ip
        end
      end
      if ip then
        out[#out + 1] = { name = name, ip = ip }
      end
    end
  end
  table.sort(out, function(a, b)
    return a.name < b.name
  end)
  return out
end

--- interfaces ativas com cara de VPN → { {name, ip} }
function M.vpn_interfaces()
  return M.vpn_from(uv.interface_addresses())
end

--- proxy ativo nas variáveis de ambiente do Neovim (o que proxy.lua liga)
function M.env_proxy()
  return vim.env.ALL_PROXY
    or vim.env.all_proxy
    or vim.env.HTTPS_PROXY
    or vim.env.https_proxy
    or vim.env.HTTP_PROXY
    or vim.env.http_proxy
end

--- roda vários comandos ao mesmo tempo → cb({chave = saída|""})
local function parallel(tasks, cb)
  local results, pending = {}, vim.tbl_count(tasks)
  if pending == 0 then
    return cb(results)
  end
  for key, argv in pairs(tasks) do
    local ok = pcall(
      vim.system,
      argv,
      { text = true },
      vim.schedule_wrap(function(res)
        results[key] = res.code == 0 and vim.trim(res.stdout or "") or ""
        pending = pending - 1
        if pending == 0 then
          cb(results)
        end
      end)
    )
    if not ok then
      results[key] = ""
      pending = pending - 1
      if pending == 0 then
        cb(results)
      end
    end
  end
end

-- curl com e sem o proxy ativo: o teste de vazamento compara os dois IPs
local IPIFY = "https://api.ipify.org"

local function tasks()
  local t = {
    direto = { "curl", "-s", "--max-time", "5", "--noproxy", "*", IPIFY },
    pais = { "curl", "-s", "--max-time", "5", "http://ip-api.com/line/?fields=country,isp,query" },
  }
  -- com o proxy (se houver) para comparar; sem proxy, o curl ignora a var
  local p = M.env_proxy()
  if p then
    t.via_proxy = { "curl", "-s", "--max-time", "6", "--proxy", p, IPIFY }
  end
  -- há algo escutando em 9050? então Tor provavelmente está de pé
  t.tor = { "curl", "-s", "--max-time", "8", "--socks5-hostname", "127.0.0.1:9050", IPIFY }
  -- servidores DNS em uso (quem resolve os nomes — também "vaza" o que você acessa)
  t.dns = O.dns_cmd()
  return t
end

-- guardado para as teclas y (copiar IP) e R (copiar relatório)
M.last_ip = nil ---@type string?
M.last_report = nil ---@type string?

function M.open()
  Lista.view({
    title = "Saída para a internet",
    fit = true,
    every = 15,
    render = function(set)
      parallel(tasks(), function(r)
        local lines, hl = {}, {}
        local function title(s)
          lines[#lines + 1] = s
          hl[#hl + 1] = { #lines - 1, "Title" }
        end

        title("  COMO ESTA MÁQUINA SAI")
        local vpns = M.vpn_interfaces()
        local proxy = M.env_proxy()
        local via = {}
        if #vpns > 0 then
          via[#via + 1] = "VPN ("
            .. table.concat(
              vim.tbl_map(function(v)
                return v.name
              end, vpns),
              ", "
            )
            .. ")"
        end
        if proxy then
          via[#via + 1] = "proxy " .. proxy
        end
        if r.tor and r.tor ~= "" then
          via[#via + 1] = "Tor (127.0.0.1:9050)"
        end
        lines[#lines + 1] = "    " .. (#via > 0 and table.concat(via, " + ") or "direto (sem VPN/proxy/Tor)")
        hl[#hl + 1] = { #lines - 1, #via > 0 and "DiagnosticOk" or "Comment" }

        lines[#lines + 1] = ""
        title("  IP PÚBLICO (visto pela internet)")
        lines[#lines + 1] = "    direto: " .. (r.direto ~= "" and r.direto or "(sem internet?)")
        if r.via_proxy and r.via_proxy ~= "" then
          lines[#lines + 1] = "    via proxy: " .. r.via_proxy
          -- teste de vazamento: proxy ligado mas o IP é o mesmo = não está passando
          if r.direto ~= "" and r.via_proxy == r.direto then
            lines[#lines + 1] = "    ⚠ VAZAMENTO: o proxy está ligado mas o IP é o mesmo do direto"
            hl[#hl + 1] = { #lines - 1, "DiagnosticWarn" }
          elseif r.via_proxy ~= r.direto then
            lines[#lines + 1] = "    ✓ o proxy troca o seu IP (direto ≠ via proxy)"
            hl[#hl + 1] = { #lines - 1, "DiagnosticOk" }
          end
        end
        if r.tor and r.tor ~= "" then
          lines[#lines + 1] = "    via Tor: " .. r.tor
        end

        M.last_ip = r.direto ~= "" and r.direto or nil

        if r.pais and r.pais ~= "" then
          local country, isp, query = r.pais:match("([^\n]*)\n([^\n]*)\n([^\n]*)")
          lines[#lines + 1] = ""
          title("  LOCAL E PROVEDOR (do IP direto)")
          lines[#lines + 1] = ("    %s · %s · %s"):format(country or "?", isp or "?", query or "")
        end

        if r.dns and r.dns ~= "" then
          lines[#lines + 1] = ""
          title("  DNS (quem resolve os nomes que você acessa)")
          for l in r.dns:gmatch("[^\n]+") do
            if not l:match(":%s*$") then -- resolvectl lista interfaces sem DNS
              lines[#lines + 1] = "    " .. vim.trim(l)
            end
          end
        end

        lines[#lines + 1] = ""
        title("  INTERFACES (IPv4)")
        local lan = O.lan_ip()
        for name, addrs in pairs(uv.interface_addresses() or {}) do
          for _, a in ipairs(addrs) do
            if (a.family == "inet" or a.family == "ipv4") and not a.internal then
              local tag = M.is_vpn_name(name) and "  ← VPN" or (a.ip == lan and "  ← rede local" or "")
              lines[#lines + 1] = ("    %-16s %-16s%s"):format(name, a.ip, tag)
            end
          end
        end

        lines[#lines + 1] = ""
        lines[#lines + 1] = "  Ligar/desligar: proxy <leader>kip · VPN kiv · Tor kio · y copia IP · R relatório"
        hl[#hl + 1] = { #lines - 1, "Comment" }
        -- relatório = tudo da tela, menos o rodapé de ajuda (para colar num chamado)
        M.last_report = table.concat(vim.list_slice(lines, 1, #lines - 1), "\n")
        set(lines, {}, hl)
      end)
    end,
    keys = {
      {
        "y",
        function()
          if M.last_ip then
            vim.fn.setreg("+", M.last_ip)
            notify("Copiado: " .. M.last_ip)
          else
            notify("Ainda sem IP (sem internet?)", vim.log.levels.WARN)
          end
        end,
        "copiar IP",
      },
      {
        "R",
        function()
          if M.last_report then
            vim.fn.setreg("+", M.last_report)
            notify("Relatório de saída copiado")
          end
        end,
        "copiar relatório",
      },
      {
        "m",
        function(_, v)
          if not O.has("nmcli") then
            return notify("Randomizar MAC aqui precisa do nmcli (NetworkManager)", vim.log.levels.WARN)
          end
          require("custom.base.avisos_e_perguntas").input("Conexão Wi-Fi para randomizar o MAC: ", "", function(conn)
            if conn == "" then
              return
            end
            require("custom.servidores.executar_com_previa").confirm_run(
              nil,
              "MAC aleatório em " .. conn,
              ("nmcli connection modify %s wifi.cloned-mac-address random && nmcli connection up %s"):format(
                vim.fn.shellescape(conn),
                vim.fn.shellescape(conn)
              ),
              require("custom.servidores.executar_com_previa").finished("MAC aleatório", function()
                v.refresh()
              end)
            )
          end)
        end,
        "MAC aleatório (nmcli)",
      },
    },
  })
end

--- texto curto da lualine: "" / "󰖂 wg0" / "󰖟 proxy".
-- A lualine chama isto a CADA redraw (e duas vezes: no cond e no valor), e cada
-- cálculo faz um syscall (uv.interface_addresses) + laços. Como a saída não muda
-- de um instante para o outro, guarda o resultado por 1 s (uv.now é barato, sem
-- syscall): no máximo um cálculo por segundo, por mais que redesenhe.
local status_cache = { t = -1e9, v = "" }
function M.status()
  local now = uv.now()
  if now - status_cache.t < 1000 then
    return status_cache.v
  end
  local v = ""
  local vpns = M.vpn_interfaces()
  if #vpns > 0 then
    v = "󰖂 " .. vpns[1].name
  elseif M.env_proxy() then
    v = "󰖟 proxy"
  end
  status_cache.t, status_cache.v = now, v
  return v
end

return M
