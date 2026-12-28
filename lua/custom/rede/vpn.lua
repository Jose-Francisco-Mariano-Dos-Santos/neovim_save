------------------------------------------------------------------
-- REDE · VPN: subir/derrubar WireGuard (wg-quick), OpenVPN e Tailscale.
-- Só mostra o que existe neste PC. Subir/derrubar roda num terminal (wg-quick
-- e openvpn precisam de administrador; o Neovim mostra o comando antes).
------------------------------------------------------------------
local M = {}
local O = require("custom.base.sistema_operacional") -- Linux / macOS / Windows
local ui = require("custom.base.avisos_e_perguntas")
local Lista = require("custom.base.janela_de_lista")
local Exec = require("custom.servidores.executar_com_previa")
local Segura = require("custom.base.acao_segura")
local notify = ui.notifier("VPN")

---------------------------------------------------------------
-- WireGuard: de onde vêm as configs
--   pasta      /etc/wireguard (Linux) · etc/wireguard do Homebrew (macOS).
--              No Linux a pasta é só do root: sem permissão tenta `sudo -n`
--              (só funciona se o sudo não pedir senha; nunca pergunta nada)
--   nmcli      conexões WireGuard do NetworkManager (ligam sem sudo)
--   ativas     `wg show interfaces` + `ip link` (aparecem mesmo sem ler a pasta)
---------------------------------------------------------------
--- pastas de config do WireGuard neste sistema (a primeira é onde se importa)
function M.wg_dirs()
  if O.is_win then
    return {}
  elseif O.is_mac then
    -- Apple Silicon primeiro quando o Homebrew está lá
    if vim.uv.fs_stat("/opt/homebrew") then
      return { "/opt/homebrew/etc/wireguard", "/usr/local/etc/wireguard" }
    end
    return { "/usr/local/etc/wireguard", "/opt/homebrew/etc/wireguard" }
  end
  return { "/etc/wireguard" }
end

--- "/etc/wireguard/casa.conf\n..." ou "casa.conf\n..." → { "casa" }
function M.parse_conf_list(text)
  local names = {}
  for line in (text or ""):gmatch("[^\r\n]+") do
    local name = vim.trim(line):match("([^/\\]+)%.conf$")
    if name then
      names[#names + 1] = name
    end
  end
  return names
end

--- saída de `ip -o link show type wireguard` → { "wg0" }
function M.parse_wg_links(text)
  local names = {}
  for line in (text or ""):gmatch("[^\n]+") do
    local name = line:match("^%d+:%s*([^:@%s]+)")
    if name then
      names[#names + 1] = name
    end
  end
  return names
end

--- saída de `nmcli -t -f NAME,TYPE,DEVICE connection show` → { {name, on, dev?} } só WireGuard
function M.parse_nm_wireguard(text)
  local list = {}
  for line in (text or ""):gmatch("[^\n]+") do
    -- o nome pode ter ":" (escapado como "\:"); tipo e dispositivo não têm
    local name, typ, dev = line:match("^(.*):([^:]*):([^:]*)$")
    if name and typ == "wireguard" then
      list[#list + 1] = { name = (name:gsub("\\:", ":")), on = dev ~= "", dev = dev ~= "" and dev or nil }
    end
  end
  return list
end

--- junta as fontes numa lista só, sem repetir nome
--- → { {name, on, via = "wg-quick"|"nmcli"} } em ordem alfabética
function M.merge_wg(confs, active, nm)
  local by, list = {}, {}
  local function add(name, on, via)
    local e = by[name]
    if not e then
      e = { name = name, on = false, via = via }
      by[name] = e
      list[#list + 1] = e
    end
    e.on = e.on or on or false
  end
  -- interface → conexão do NetworkManager: o nome da conexão ("casa") pode ser
  -- diferente do da interface ("wg-casa"); sem isto a interface ativa virava uma
  -- 2ª linha do tipo wg-quick, que não tem .conf para desligar
  local nm_dev = {}
  for _, c in ipairs(nm or {}) do
    add(c.name, c.on, "nmcli")
    if c.dev then
      nm_dev[c.dev] = true
    end
  end
  for _, name in ipairs(confs or {}) do
    add(name, false, "wg-quick")
  end
  for _, name in ipairs(active or {}) do
    if not (nm_dev[name] and not by[name]) then
      add(name, true, "wg-quick")
    end
  end
  table.sort(list, function(a, b)
    return a.name < b.name
  end)
  return list
end

--- roda `argv` → cb(stdout ou "" se falhar ou o programa não existir)
local function out_of(argv, cb)
  local ok = pcall(
    vim.system,
    argv,
    { text = true },
    vim.schedule_wrap(function(res)
      cb(res.code == 0 and (res.stdout or "") or "")
    end)
  )
  if not ok then
    cb("")
  end
end

--- configs e túneis WireGuard deste PC → cb(lista de M.merge_wg, pasta_ilegível?)
local function wg_list(cb)
  local confs, unreadable = {}, nil
  for _, dir in ipairs(M.wg_dirs()) do
    local st = vim.uv.fs_stat(dir)
    if st and vim.uv.fs_access(dir, "R") then
      vim.list_extend(confs, M.parse_conf_list(table.concat(vim.fn.glob(dir .. "/*.conf", false, true), "\n")))
    elseif st then
      unreadable = unreadable or dir
    end
  end
  local function finish(extra)
    vim.list_extend(confs, extra)
    out_of({ "wg", "show", "interfaces" }, function(wg)
      local active = vim.split(vim.trim(wg), "%s+", { trimempty = true })
      out_of(O.is_linux and { "ip", "-o", "link", "show", "type", "wireguard" } or { "true" }, function(links)
        vim.list_extend(active, M.parse_wg_links(links))
        out_of({ "nmcli", "-t", "-f", "NAME,TYPE,DEVICE", "connection", "show" }, function(nm)
          cb(M.merge_wg(confs, active, M.parse_nm_wireguard(nm)), unreadable)
        end)
      end)
    end)
  end
  if unreadable and O.has("sudo") then
    -- -n: nunca pede senha; se pedir, falha na hora e seguimos sem a lista
    out_of({ "sudo", "-n", "ls", unreadable }, function(ls)
      local names = M.parse_conf_list(ls)
      if #names > 0 then
        unreadable = nil
      end
      finish(names)
    end)
  else
    finish({})
  end
end

--- comando que liga/desliga um túnel WireGuard da lista
function M.wg_command(item, action)
  if item.via == "nmcli" then
    return ("nmcli connection %s %s"):format(action, vim.fn.shellescape(item.name))
  end
  return ("sudo wg-quick %s %s"):format(action, vim.fn.shellescape(item.name))
end

--- ligar vai protegido (sem internet pela VPN = desliga sozinho); desligar já é a volta
function M.wg_script(item, action)
  if action ~= "up" then
    return M.wg_command(item, action)
  end
  return Segura.script({
    fazer = M.wg_command(item, "up"),
    desfazer = M.wg_command(item, "down"),
    ja = item.via == "nmcli" and ("nmcli -t -f NAME connection show --active | grep -qxF %s"):format(
      vim.fn.shellescape((item.name:gsub("[\\:]", "\\%0"))) -- o nmcli -t escapa ":" e "\"
    ) or ("ip link show dev %s >/dev/null 2>&1 || [ -e %s ]"):format(
      vim.fn.shellescape(item.name),
      vim.fn.shellescape("/var/run/wireguard/" .. item.name .. ".name") -- macOS
    ),
    sudo = item.via ~= "nmcli",
  })
end

--- importa um .conf. Já existe outro com o mesmo nome: pergunta no terminal (a pasta é só
--- do root, daqui não dá para saber) e guarda o antigo. Sai com 3 se a pessoa não quiser trocar.
function M.wg_import_script(path, dir)
  local q = O.quote
  local name = vim.fn.fnamemodify(path, ":t:r")
  return table.concat({
    "set -e",
    "novo=" .. q(path),
    "dest=" .. q(dir .. "/" .. name .. ".conf"),
    "sudo mkdir -p " .. q(dir),
    'if sudo test -e "$dest" && ! sudo cmp -s "$novo" "$dest"; then',
    ("  printf '%%s' %s"):format(
      q(("Já existe a VPN “%s”, com outra configuração. Trocar? [s/N] "):format(name))
    ),
    "  read -r r || r=",
    '  case "$r" in [sS]*) ;; *) echo "Nada mudou."; exit 3 ;; esac',
    '  copia="$dest.antes-$(date +%Y%m%d-%H%M%S)"',
    '  sudo cp -p "$dest" "$copia"',
    '  echo "A antiga ficou em $copia"',
    "fi",
    'sudo install -m 600 "$novo" "$dest"',
  }, "\n")
end

local WIN_WG = "No Windows o WireGuard é ligado pelo aplicativo WireGuard (importe o .conf nele). "
  .. "Daqui dá para usar o Tailscale e conferir a saída em <leader>kis."
local WIN_OVPN = "No Windows o OpenVPN é ligado pelo OpenVPN GUI/Connect (importe o .ovpn nele): "
  .. "ele precisa de um serviço de administrador que o terminal não tem."

--- saída de `tailscale status --json` → { up, ip? }
function M.parse_tailscale(text)
  local ok, j = pcall(vim.json.decode, text or "")
  if not ok or type(j) ~= "table" then
    return { up = false }
  end
  -- deslogado, o JSON traz "Self"/"TailscaleIPs": null (vim.NIL, que não é tabela)
  local me = type(j.Self) == "table" and j.Self or {}
  local ip = type(me.TailscaleIPs) == "table" and me.TailscaleIPs[1] or nil
  return { up = j.BackendState == "Running", ip = type(ip) == "string" and ip or nil }
end

--- estado do Tailscale ("tailscale status" → online? IP). Público: reusado pelo
--- acesso de outra rede (este_pc/acesso_remoto.lua).
function M.tailscale_state(cb)
  if not O.has("tailscale") then
    return cb(nil)
  end
  vim.system(
    { "tailscale", "status", "--json" },
    { text = true },
    vim.schedule_wrap(function(res)
      cb(M.parse_tailscale(res.stdout))
    end)
  )
end

function M.open()
  Lista.view({
    title = "VPN",
    fit = true,
    every = 10,
    render = function(set)
      wg_list(function(tunnels, unreadable)
        M.tailscale_state(function(ts)
          local lines, items, hl = {}, {}, {}
          local function title(s)
            lines[#lines + 1] = s
            hl[#hl + 1] = { #lines - 1, "Title" }
          end

          title("  WIREGUARD" .. ((O.is_win or O.has("wg-quick")) and "" or "  (instale wireguard-tools: :DevCheck)"))
          if O.is_win then
            lines[#lines + 1] = "    (no Windows: use o aplicativo WireGuard)"
            hl[#hl + 1] = { #lines - 1, "Comment" }
          elseif #tunnels == 0 and not unreadable then
            lines[#lines + 1] = ("    (nenhuma config em %s — A importa um arquivo)"):format(M.wg_dirs()[1])
          end
          for _, t in ipairs(tunnels) do
            lines[#lines + 1] = ("    %s %s%s"):format(
              t.on and "● ligada" or "○",
              t.name,
              t.via == "nmcli" and "  (NetworkManager)" or ""
            )
            items[#lines] = { kind = "wg", name = t.name, on = t.on, via = t.via }
            hl[#hl + 1] = { #lines - 1, t.on and "DiagnosticOk" or "Comment" }
          end
          if unreadable then
            -- pasta só do root: não dá para listar, mas dá para ligar pelo nome
            lines[#lines + 1] = ("    <CR> aqui: ligar pelo nome (só o root lê %s)"):format(unreadable)
            items[#lines] = { kind = "wg_ask" }
            hl[#hl + 1] = { #lines - 1, "Comment" }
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
    end,
    keys = {
      {
        "<CR>",
        function(it, v)
          if not it then
            return
          end
          if it.kind == "wg" or it.kind == "wg_ask" then
            if O.is_win then
              return notify(WIN_WG, vim.log.levels.WARN)
            end
            local function toggle(item)
              if item.via ~= "nmcli" and not O.has("wg-quick") then
                return notify("Instale o wireguard-tools (wg-quick) para subir a VPN: :DevCheck", vim.log.levels.WARN)
              end
              local action = item.on and "down" or "up"
              Exec.confirm_run(
                nil,
                ("WireGuard %s %s"):format(action, item.name),
                M.wg_script(item, action),
                Segura.terminou("WireGuard " .. action, function()
                  v.refresh()
                end)
              )
            end
            if it.kind == "wg" then
              return toggle(it)
            end
            ui.input("Nome da config do WireGuard (arquivo sem o .conf): ", "wg0", function(name)
              if name ~= "" then
                toggle({ name = name, on = false, via = "wg-quick" })
              end
            end)
          elseif it.kind == "ovpn" then
            if O.is_win then
              return notify(WIN_OVPN, vim.log.levels.WARN)
            end
            if not O.has("openvpn") then
              return notify("Instale o openvpn: :DevCheck", vim.log.levels.WARN)
            end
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
            -- ligar pode abrir o navegador para entrar na conta: prazo maior
            local cmd = it.on and "tailscale down"
              or Segura.script({
                fazer = "tailscale up",
                desfazer = "tailscale down",
                ja = "tailscale status >/dev/null 2>&1",
                prazo = 300,
              })
            Exec.confirm_run(
              nil,
              "Tailscale",
              cmd,
              Segura.terminou("Tailscale", function()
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
          if O.is_win then
            return notify(WIN_WG, vim.log.levels.WARN)
          end
          ui.input("Arquivo .conf do WireGuard para importar: ", vim.fn.getcwd() .. "/", function(path)
            path = vim.fn.expand(path)
            if path == "" or vim.fn.filereadable(path) == 0 then
              return notify("Arquivo não encontrado: " .. path, vim.log.levels.WARN)
            end
            local name = vim.fn.fnamemodify(path, ":t:r")
            local dir = M.wg_dirs()[1]
            Exec.confirm_run(nil, "Importar WireGuard " .. name, M.wg_import_script(path, dir), function(code)
              if code == 3 then
                return notify(("Nada mudou: a VPN “%s” continua como estava"):format(name))
              end
              Exec.finished("Importar", v.refresh)(code)
            end)
          end, "file")
        end,
        "importar WireGuard",
      },
    },
  })
end

--- lualine: "" ou "󰖂 wg0"
function M.status()
  return require("custom.rede.conexao_atual").status()
end

return M
