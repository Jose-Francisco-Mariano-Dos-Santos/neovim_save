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
  "^cloudflarewarp",
}

-- proxies locais que este PC pode ter ligados, pela porta. Só os Tor são Tor:
-- 10808 é o Xray e 40000 o WARP (portas da Central, ~/.local/bin/tunel)
M.LOCAL = {
  { port = 9050, name = "Tor", tor = true },
  { port = 9150, name = "Tor da Central ou do Tor Browser", tor = true },
  { port = 10808, name = "Xray" },
  { port = 40000, name = "WARP (Cloudflare)" },
}
local HTTP_PORTS = { [9151] = "Tor da Central", [10809] = "Xray" } -- os mesmos, por HTTP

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

--- a VPN por onde a internet sai de verdade: a interface dona do IP `exit_ip`. Uma VPN
--- ligada sem ser a saída (Tailscale só com a malha) → nil
function M.vpn_in_use(ifaces, exit_ip)
  for _, v in ipairs(M.vpn_from(ifaces)) do
    for _, a in ipairs(ifaces[v.name]) do
      if exit_ip and a.ip == exit_ip then
        return v.name
      end
    end
  end
end

--- IP desta máquina na rota para a internet. "Conectar" um UDP só consulta a rota:
--- nenhum pacote sai, vale nos três sistemas e não bloqueia
function M.exit_ip()
  local udp = uv.new_udp()
  if not udp then
    return nil
  end
  local ok, name = pcall(function()
    assert(udp:connect("1.1.1.1", 53))
    return assert(udp:getsockname())
  end)
  udp:close()
  return ok and name.ip or nil
end

--- quais de M.LOCAL estão ligados → cb({ {port, name, tor?} })
function M.local_proxies(cb)
  local open, left = {}, #M.LOCAL
  for i, p in ipairs(M.LOCAL) do
    local tcp, timer = uv.new_tcp(), uv.new_timer()
    local done = false
    local function finish(up)
      if done then
        return
      end
      done = true
      tcp:close()
      timer:close()
      open[i] = up and p or false
      left = left - 1
      if left == 0 then
        vim.schedule(function()
          cb(vim.tbl_filter(function(x)
            return x ~= false
          end, open))
        end)
      end
    end
    timer:start(600, 0, function()
      finish(false)
    end)
    tcp:connect("127.0.0.1", p.port, function(err)
      finish(err == nil)
    end)
  end
end

--- "Tor", "Xray"… se `url` aponta para um dos proxies locais conhecidos
function M.proxy_name(url)
  local host, port = (url or ""):match("([%w%.%-]+):(%d+)/?$")
  if host ~= "127.0.0.1" and host ~= "localhost" then
    return nil
  end
  port = tonumber(port)
  for _, p in ipairs(M.LOCAL) do
    if p.port == port then
      return p.name
    end
  end
  return HTTP_PORTS[port]
end

--- pergunta ao site do Tor, pela porta `port`, se é Tor mesmo → comando do curl
function M.tor_test_cmd(port)
  return {
    "curl",
    "-s",
    "--max-time",
    "10",
    "--socks5-hostname",
    "127.0.0.1:" .. port,
    "https://check.torproject.org/api/ip",
  }
end

--- resposta do site → IP de saída, ou nil se não passou pelo Tor
function M.tor_ip(text)
  return (text or ""):find('"IsTor"%s*:%s*true') and text:match('"IP"%s*:%s*"([^"]+)"') or nil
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

---@param locals table[] proxies locais ligados (M.local_proxies)
function M.tasks(locals)
  local t = {
    direto = { "curl", "-s", "--max-time", "5", "--noproxy", "*", IPIFY },
    -- sem o proxy: a tela diz "do IP direto"
    pais = { "curl", "-s", "--max-time", "5", "--noproxy", "*", "http://ip-api.com/line/?fields=country,isp,query" },
  }
  -- com o proxy (se houver) para comparar; sem proxy, o curl ignora a var
  local p = M.env_proxy()
  if p then
    t.via_proxy = { "curl", "-s", "--max-time", "6", "--proxy", p, IPIFY }
  end
  for _, l in ipairs(locals or {}) do
    if l.tor then
      t["tor" .. l.port] = M.tor_test_cmd(l.port)
    end
  end
  -- servidores DNS em uso (quem resolve os nomes — também "vaza" o que você acessa)
  t.dns = O.dns_cmd()
  return t
end

-- guardado para as teclas y (copiar IP) e R (copiar relatório)
--- por onde este Neovim sai, a partir do que foi medido (sem rede: testável)
---@param s {proxy?:string, vpn?:string, vpns:table[], locals:table[], r:table}
---@return string via, string[] avisos, string[] ligados_sem_uso
function M.summary(s)
  local via, warn, idle = {}, {}, {}
  if s.vpn then
    via[#via + 1] = "VPN (" .. s.vpn .. ")"
  end
  local used = M.proxy_name(s.proxy)
  if s.proxy then
    if s.r.via_proxy == "" then
      warn[#warn + 1] = ("o proxy %s não responde: curl, git e npm deste Neovim vão falhar (x em <leader>kip desliga)"):format(
        s.proxy
      )
    end
    via[#via + 1] = ("proxy %s%s, só para quem lê as variáveis (o ssh sai direto)"):format(
      s.proxy,
      used and (" = " .. used) or ""
    )
  end
  for _, v in ipairs(s.vpns) do
    if v.name ~= s.vpn then
      idle[#idle + 1] = ("%s: VPN ligada, mas a internet não sai por ela"):format(v.name)
    end
  end
  for _, l in ipairs(s.locals) do
    if l.name ~= used then
      local ip = l.tor and M.tor_ip(s.r["tor" .. l.port])
      idle[#idle + 1] = ("%s em 127.0.0.1:%d: ligado%s, mas este Neovim não usa"):format(
        l.name,
        l.port,
        l.tor and (ip and (" (sai por " .. ip .. ")") or " (ainda sem resposta)") or ""
      )
    end
  end
  return #via > 0 and table.concat(via, " + ") or "direto (sem VPN nem proxy)", warn, idle
end

M.last_ip = nil ---@type string?
M.last_report = nil ---@type string?

--- MAC aleatório numa conexão salva; a volta devolve o valor que estava gravado → cb(script|nil)
function M.mac_script(conn, cb)
  vim.system(
    { "nmcli", "-g", "802-11-wireless.cloned-mac-address", "connection", "show", "id", conn },
    { text = true },
    vim.schedule_wrap(function(res)
      if res.code ~= 0 then
        return cb(nil)
      end
      local q = vim.fn.shellescape
      local before = vim.trim((res.stdout or ""):gsub("\\(.)", "%1"))
      local function set(mac)
        return ("nmcli connection modify id %s wifi.cloned-mac-address %s && nmcli connection up id %s"):format(
          q(conn),
          mac,
          q(conn)
        )
      end
      cb(require("custom.base.acao_segura").script({ fazer = set("random"), desfazer = set(q(before)) }))
    end)
  )
end

function M.open()
  Lista.view({
    title = "Saída para a internet",
    fit = true,
    every = 15,
    render = function(set)
      M.local_proxies(function(locals)
        parallel(M.tasks(locals), function(r)
          local lines, hl = {}, {}
          local function title(s)
            lines[#lines + 1] = s
            hl[#hl + 1] = { #lines - 1, "Title" }
          end

          title("  COMO ESTA MÁQUINA SAI")
          local ifaces = uv.interface_addresses() or {}
          local vpn = M.vpn_in_use(ifaces, M.exit_ip())
          local proxy = M.env_proxy()
          local via, warn, idle =
            M.summary({ proxy = proxy, vpn = vpn, vpns = M.vpn_from(ifaces), locals = locals, r = r })
          lines[#lines + 1] = "    " .. via
          hl[#hl + 1] = { #lines - 1, (vpn or proxy) and "DiagnosticOk" or "Comment" }
          for _, w in ipairs(warn) do
            lines[#lines + 1] = "    ⚠ " .. w
            hl[#hl + 1] = { #lines - 1, "DiagnosticWarn" }
          end
          for _, i in ipairs(idle) do
            lines[#lines + 1] = "    · " .. i
            hl[#hl + 1] = { #lines - 1, "Comment" }
          end

          lines[#lines + 1] = ""
          title("  IP PÚBLICO (visto pela internet)")
          lines[#lines + 1] = "    direto: " .. (r.direto ~= "" and r.direto or "(sem internet?)")
          if r.via_proxy and r.via_proxy ~= "" then
            lines[#lines + 1] = "    via proxy: " .. r.via_proxy
            -- teste de vazamento: proxy ligado mas o IP é o mesmo = não está passando
            if r.direto ~= "" and r.via_proxy == r.direto then
              lines[#lines + 1] = "    ⚠ VAZAMENTO: o proxy está ligado mas o IP é o mesmo do direto"
              hl[#hl + 1] = { #lines - 1, "DiagnosticWarn" }
            elseif r.direto ~= "" then
              lines[#lines + 1] = "    ✓ o proxy troca o seu IP (direto ≠ via proxy)"
              hl[#hl + 1] = { #lines - 1, "DiagnosticOk" }
            end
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
            M.mac_script(conn, function(script)
              if not script then
                return notify("Não achei a conexão “" .. conn .. "”: nada mudou", vim.log.levels.WARN)
              end
              require("custom.servidores.executar_com_previa").confirm_run(
                nil,
                "MAC aleatório em " .. conn,
                script,
                require("custom.base.acao_segura").terminou("MAC aleatório", function()
                  v.refresh()
                end)
              )
            end)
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
  local ifaces = uv.interface_addresses() or {}
  local vpn = #M.vpn_from(ifaces) > 0 and M.vpn_in_use(ifaces, M.exit_ip())
  if vpn then
    v = "󰖂 " .. vpn
  elseif M.env_proxy() then
    v = "󰖟 proxy"
  end
  status_cache.t, status_cache.v = now, v
  return v
end

return M
