------------------------------------------------------------------
-- REDE · PROXY (pelo terminal): liga um proxy para TUDO que o Neovim
-- dispara (vim.system, :terminal, jobs) escrevendo as variáveis de ambiente
-- http_proxy/https_proxy/all_proxy/no_proxy. Os perfis ficam salvos em
-- stdpath("state")/rede_proxy.json.
--
-- Tipos de perfil:
--   http://host:porta        proxy HTTP/HTTPS comum
--   socks5://host:porta      proxy SOCKS5 (ex.: Tor em 127.0.0.1:9050)
--   ssh://usuario@host        cria um SOCKS local via `ssh -D` (porta dinâmica)
--
-- proxychains: para programas que ignoram as variáveis (muitos CLIs), gera um
-- proxychains.conf temporário e abre um terminal já embrulhado.
------------------------------------------------------------------
local M = {}
local O = require("custom.base.sistema_operacional") -- Linux / macOS / Windows
local ui = require("custom.base.avisos_e_perguntas")
local Lista = require("custom.base.janela_de_lista")
local notify = ui.notifier("Proxy")

local function state_file()
  return vim.fn.stdpath("state") .. "/rede_proxy.json"
end

function M.load()
  local f = io.open(state_file(), "r")
  local data = {}
  if f then
    local ok, decoded = pcall(vim.json.decode, f:read("*a"))
    f:close()
    data = ok and type(decoded) == "table" and decoded or {}
  end
  data.profiles = data.profiles or {}
  data.no_proxy = data.no_proxy or "localhost,127.0.0.1,::1"
  return data
end

function M.save(data)
  local f = assert(io.open(state_file(), "w"))
  f:write(vim.json.encode(data))
  f:close()
end

-- o SOCKS local do ssh -D fica num processo só; morre ao sair do Neovim
M.socks_proc = nil ---@type vim.SystemObj?
M.socks_url = nil ---@type string?
M.active = nil ---@type string? URL do proxy em uso

---------------------------------------------------------------
-- Ligar / desligar as variáveis de ambiente
---------------------------------------------------------------
local function set_env(url, no_proxy)
  for _, k in ipairs({ "HTTP_PROXY", "http_proxy", "HTTPS_PROXY", "https_proxy", "ALL_PROXY", "all_proxy" }) do
    vim.env[k] = url
  end
  vim.env.NO_PROXY = no_proxy
  vim.env.no_proxy = no_proxy
end

local function clear_env()
  for _, k in ipairs({
    "HTTP_PROXY",
    "http_proxy",
    "HTTPS_PROXY",
    "https_proxy",
    "ALL_PROXY",
    "all_proxy",
    "NO_PROXY",
    "no_proxy",
  }) do
    vim.env[k] = nil
  end
end

function M.disable()
  clear_env()
  M.active = nil
  if M.socks_proc then
    pcall(function()
      M.socks_proc:kill("sigterm")
    end)
    M.socks_proc, M.socks_url = nil, nil
  end
  notify("Proxy desligado (as variáveis saíram do ambiente do Neovim)")
end

--- liga o proxy `url` (http://… ou socks5://…) para os processos do Neovim
--- testa um proxy de verdade: curl pelo proxy até o ipify → cb(ok, ip_ou_erro)
function M.test(url, cb)
  vim.system(
    { "curl", "-s", "--max-time", "8", "--proxy", url, "https://api.ipify.org" },
    { text = true },
    vim.schedule_wrap(function(res)
      local ip = vim.trim(res.stdout or "")
      cb(res.code == 0 and ip ~= "", ip ~= "" and ip or ("sem resposta (código " .. res.code .. ")"))
    end)
  )
end

function M.enable(url)
  local data = M.load()
  set_env(url, data.no_proxy)
  M.active = url
  notify(
    ("Proxy ligado: %s\nTudo que o Neovim abrir (terminal, deploy, git) passa por ele.\nConfira em <leader>kis."):format(
      url
    )
  )
  -- confere em segundo plano: proxy escrito mas fora do ar vira erro silencioso
  -- em todo comando; melhor avisar agora. Não desliga sozinho (pode ser SOCKS
  -- que o ipify recusa por HTTP) — só alerta.
  M.test(url, function(ok, detail)
    if not ok then
      notify(
        ("Atenção: o proxy %s não respondeu ao teste (%s).\nSe nada abrir conexão, desligue com x em <leader>kip."):format(
          url,
          detail
        ),
        vim.log.levels.WARN
      )
    end
  end)
end

---------------------------------------------------------------
-- SOCKS local via ssh -D (porta dinâmica no 127.0.0.1)
---------------------------------------------------------------
function M.start_ssh_socks(dest, port, cb)
  local Ssh = require("custom.servidores.ssh")
  local server = { host = dest:match("@(.+)$") or dest, user = dest:match("^(.-)@") }
  local cmd = Ssh.ssh_base(server, { batch = true })
  table.insert(cmd, 2, "-N")
  local target = table.remove(cmd)
  vim.list_extend(
    cmd,
    { "-o", "ExitOnForwardFailure=yes", "-o", "ServerAliveInterval=30", "-D", tostring(port), target }
  )
  local url = ("socks5://127.0.0.1:%d"):format(port)
  M.socks_proc = vim.system(
    cmd,
    { text = true },
    vim.schedule_wrap(function(res)
      if M.socks_url == url then
        M.socks_url, M.socks_proc = nil, nil
        if M.active == url then
          M.active = nil
          clear_env()
        end
        notify(("SOCKS ssh -D encerrado (código %d)"):format(res.code), vim.log.levels.WARN)
      end
    end)
  )
  M.socks_url = url
  vim.defer_fn(function()
    if M.socks_proc then
      M.enable(url)
      if cb then
        cb(url)
      end
    end
  end, 1500)
end

---------------------------------------------------------------
-- proxychains: embrulha um comando para programas que ignoram as variáveis
---------------------------------------------------------------
function M.proxychains_terminal(url)
  local bin = O.has("proxychains4") and "proxychains4" or (O.has("proxychains") and "proxychains")
  if not bin then
    return notify("Instale o proxychains-ng (proxychains4) para embrulhar comandos", vim.log.levels.WARN)
  end
  local proto, host, port = url:match("^(%w+)://([^:]+):(%d+)")
  if not proto then
    return notify("Perfil sem host:porta para o proxychains: " .. url, vim.log.levels.WARN)
  end
  proto = proto:match("socks") and "socks5" or "http"
  local conf = vim.fn.tempname() .. ".conf"
  local f = assert(io.open(conf, "w"))
  f:write(table.concat({
    "strict_chain",
    "proxy_dns",
    "[ProxyList]",
    ("%s %s %s"):format(proto, host, port),
    "",
  }, "\n"))
  f:close()
  ui.input("Comando para rodar via proxychains: ", "curl -s https://api.ipify.org; echo", function(cmd)
    if cmd == "" then
      return
    end
    require("custom.servidores.executar_com_previa").terminal(
      { bin, "-f", conf, O.has("bash") and "bash" or "sh", "-c", cmd },
      "proxychains → " .. url
    )
  end)
end

---------------------------------------------------------------
-- Tela
---------------------------------------------------------------
local function add_profile(cb)
  vim.ui.select({
    { "http", "Proxy HTTP/HTTPS — http://host:porta" },
    { "socks5", "Proxy SOCKS5 — socks5://host:porta (ex.: Tor 127.0.0.1:9050)" },
    { "ssh", "SOCKS via SSH — eu crio com ssh -D (só preciso do usuario@host)" },
  }, {
    prompt = "Tipo de proxy",
    format_item = function(x)
      return x[2]
    end,
  }, function(x)
    if not x then
      return
    end
    if x[1] == "ssh" then
      ui.input("Servidor SSH (usuario@host): ", "", function(dest)
        if dest == "" then
          return
        end
        local data = M.load()
        data.profiles[#data.profiles + 1] = { kind = "ssh", dest = dest, name = "SOCKS " .. dest }
        M.save(data)
        cb()
      end)
    else
      local ex = x[1] == "socks5" and "127.0.0.1:9050" or "127.0.0.1:8080"
      ui.input(("Endereço %s (host:porta): "):format(x[1]), ex, function(addr)
        if addr == "" or not addr:match("^[^:]+:%d+$") then
          return notify("Formato esperado host:porta, ex.: " .. ex, vim.log.levels.WARN)
        end
        local data = M.load()
        local url = x[1] .. "://" .. addr
        data.profiles[#data.profiles + 1] = { kind = x[1], url = url, name = url }
        M.save(data)
        cb()
      end)
    end
  end)
end

function M.open()
  Lista.view({
    title = "Proxy do terminal",
    fit = true,
    render = function(set)
      local lines = {
        "  Liga um proxy para TUDO que o Neovim abrir (terminal, deploy, git, curl).",
        ("  Em uso: %s"):format(M.active or "nenhum (saída direta)"),
        "",
      }
      local items, hl = {}, { { 0, "Comment" }, { 1, M.active and "DiagnosticOk" or "Comment" } }
      local data = M.load()
      for _, p in ipairs(data.profiles) do
        local url = p.url or (p.kind == "ssh" and ("ssh -D → " .. p.dest))
        local on = M.active == p.url or (p.kind == "ssh" and M.socks_url and M.active == M.socks_url)
        lines[#lines + 1] = ("  %s %-28s %s"):format(on and "●" or "○", p.name, url)
        items[#lines] = p
        hl[#hl + 1] = { #lines - 1, on and "DiagnosticOk" or "Comment" }
      end
      if #data.profiles == 0 then
        lines[#lines + 1] = "  (nenhum perfil) — tecla A adiciona"
      end
      set(lines, items, hl)
    end,
    keys = {
      {
        "<CR>",
        function(p, v)
          if not p then
            return
          end
          if p.kind == "ssh" then
            ui.input_port("Porta local do SOCKS: ", 1080, function(port)
              M.start_ssh_socks(p.dest, port, v.refresh)
            end, { min = 1024 })
          else
            M.enable(p.url)
            v.refresh()
          end
        end,
        "ligar",
      },
      {
        "x",
        function(_, v)
          M.disable()
          v.refresh()
        end,
        "desligar proxy",
      },
      {
        "t",
        function(p)
          local url = p and (p.url or (M.socks_url and p.kind == "ssh" and M.socks_url))
          if not url then
            return notify("Teste perfis http/socks5 (o ssh -D precisa estar ligado primeiro)", vim.log.levels.WARN)
          end
          notify("Testando " .. url .. "...")
          M.test(url, function(ok, detail)
            notify(
              ok and ("✓ %s funciona — saindo por %s"):format(url, detail) or ("✗ %s: %s"):format(url, detail),
              ok and vim.log.levels.INFO or vim.log.levels.WARN
            )
          end)
        end,
        "testar perfil",
      },
      {
        "e",
        function(_, v)
          local data = M.load()
          ui.input("no_proxy (o que NÃO passa pelo proxy, separado por vírgula): ", data.no_proxy, function(np)
            data.no_proxy = np
            M.save(data)
            if M.active then
              M.enable(M.active) -- reaplica com o novo no_proxy
            end
            v.refresh()
          end)
        end,
        "editar no_proxy",
      },
      {
        "p",
        function(p)
          if p and p.url then
            M.proxychains_terminal(p.url)
          elseif p then
            notify("proxychains precisa de host:porta fixos; use um perfil http/socks5", vim.log.levels.WARN)
          end
        end,
        "rodar via proxychains",
      },
      {
        "A",
        function(_, v)
          add_profile(v.refresh)
        end,
        "novo perfil",
      },
      {
        "d",
        function(p, v)
          if p and vim.fn.confirm("Remover o perfil " .. p.name .. "?", "&Sim\n&Não", 2) == 1 then
            local data = M.load()
            data.profiles = vim.tbl_filter(function(x)
              return x.name ~= p.name
            end, data.profiles)
            M.save(data)
            v.refresh()
          end
        end,
        "remover",
      },
    },
  })
end

return M
