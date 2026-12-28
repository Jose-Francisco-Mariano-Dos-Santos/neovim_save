------------------------------------------------------------------
-- REDE · PROXY (pelo terminal): liga um proxy para os programas que o Neovim
-- abre, escrevendo as variáveis http_proxy/https_proxy/all_proxy/no_proxy. Valem
-- para quem as lê (curl, git por https, npm, pip…). O ssh NÃO lê: deploy, túneis
-- e git por ssh continuam saindo direto. Os perfis ficam salvos em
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
M.WAIT = 25 -- segundos até desistir do ssh -D
M.active = nil ---@type string? URL do proxy em uso

local VARS = {
  "HTTP_PROXY",
  "http_proxy",
  "HTTPS_PROXY",
  "https_proxy",
  "ALL_PROXY",
  "all_proxy",
  "NO_PROXY",
  "no_proxy",
}
-- as variáveis que o sistema já trazia antes de ligar um proxy por aqui
local original ---@type table<string, string>?

--- socks5:// → socks5h://: o nome do site também é resolvido pelo proxy (senão o DNS
--- da rede vê tudo o que você acessa). curl, git e npm aceitam
function M.env_url(url)
  return (url:gsub("^socks5://", "socks5h://"))
end

---------------------------------------------------------------
-- Ligar / desligar as variáveis de ambiente
---------------------------------------------------------------
local function set_env(url, no_proxy)
  if not original then
    original = {}
    for _, k in ipairs(VARS) do
      original[k] = vim.env[k]
    end
  end
  url = M.env_url(url)
  for _, k in ipairs({ "HTTP_PROXY", "http_proxy", "HTTPS_PROXY", "https_proxy", "ALL_PROXY", "all_proxy" }) do
    vim.env[k] = url
  end
  vim.env.NO_PROXY = no_proxy
  vim.env.no_proxy = no_proxy
end

--- as variáveis voltam a ser as que o sistema trazia
local function restore_env()
  for _, k in ipairs(original and VARS or {}) do
    vim.env[k] = original[k]
  end
  original = nil
end

--- encerra o ssh -D desta tela; after() roda quando ele tiver saído (a porta fica livre)
local function stop_socks(after)
  local proc = M.socks_proc
  M.socks_proc, M.socks_url = nil, nil
  if not proc then
    return after and after()
  end
  pcall(function()
    proc:kill("sigterm")
  end)
  if after then
    local tries = 0
    local function check()
      tries = tries + 1
      if proc:is_closing() or tries > 40 then
        return after()
      end
      vim.defer_fn(check, 50)
    end
    check()
  end
end

function M.disable()
  if not M.active and not M.socks_proc then
    local from_system = require("custom.rede.conexao_atual").env_proxy()
    if not from_system then
      return notify("Nenhum proxy ligado")
    end
    return ui.ask_yes(
      ("O proxy %s veio do sistema, não desta tela. Tirar só deste Neovim, até fechar?"):format(from_system),
      function()
        for _, k in ipairs(VARS) do
          vim.env[k] = nil
        end
        notify("Proxy do sistema fora deste Neovim")
      end,
      true
    )
  end
  restore_env()
  M.active = nil
  stop_socks()
  local left = require("custom.rede.conexao_atual").env_proxy()
  notify("Proxy desligado" .. (left and (". Voltou o do sistema: " .. left) or ""))
end

--- testa um proxy de verdade: curl pelo proxy até o ipify → cb(ok, ip_ou_erro)
function M.test(url, cb)
  vim.system(
    { "curl", "-s", "--max-time", "8", "--proxy", M.env_url(url), "https://api.ipify.org" },
    { text = true },
    vim.schedule_wrap(function(res)
      local ip = vim.trim(res.stdout or "")
      cb(res.code == 0 and ip ~= "", ip ~= "" and ip or ("sem resposta (código " .. res.code .. ")"))
    end)
  )
end

--- liga o proxy `url` (http://… ou socks5://…) para os processos do Neovim
function M.enable(url)
  local data = M.load()
  if M.socks_url and M.socks_url ~= url then
    stop_socks() -- trocou de proxy: o ssh -D anterior não fica aberto à toa
  end
  set_env(url, data.no_proxy)
  M.active = url
  notify(
    ("Proxy ligado: %s\nPassa por ele: curl, git por https, npm, pip e outros que leem as variáveis de proxy.\n"):format(
      url
    )
      .. "Continua direto: tudo que usa ssh (deploy, servidores, túneis, git@…).\nConfira em <leader>kis."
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
--- alguém escuta em 127.0.0.1:port? → cb(bool)
local function listening(port, cb)
  local tcp = vim.uv.new_tcp()
  local ok = pcall(function()
    tcp:connect("127.0.0.1", port, function(err)
      tcp:close()
      vim.schedule(function()
        cb(err == nil)
      end)
    end)
  end)
  if not ok then
    tcp:close()
    cb(false)
  end
end

function M.start_ssh_socks(dest, port, cb)
  -- um de cada vez: sem isto, o ssh -D anterior ficava rodando
  local old = M.socks_url
  if old and M.active == old then
    M.active = nil
    restore_env()
  end
  stop_socks(function()
    listening(port, function(busy)
      if busy then
        return notify(
          ("A porta %d já está em uso por outro programa: escolha outra"):format(port),
          vim.log.levels.WARN
        )
      end
      M.run_ssh_socks(dest, port, cb)
    end)
  end)
end

function M.run_ssh_socks(dest, port, cb)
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
  local proc
  proc = vim.system(
    cmd,
    { text = true },
    vim.schedule_wrap(function(res)
      if M.socks_proc == proc then
        M.socks_url, M.socks_proc = nil, nil
        local was_on = M.active == url
        if was_on then
          M.active = nil
          restore_env()
        end
        local why = vim.trim(res.stderr or ""):match("[^\n]*$")
        notify(
          ("%s (código %d)%s"):format(
            was_on and "SOCKS ssh -D encerrado" or ("O ssh -D para " .. dest .. " não abriu"),
            res.code,
            why ~= "" and (": " .. why) or ""
          ),
          vim.log.levels.WARN
        )
        if cb then
          cb(nil)
        end
      end
    end)
  )
  M.socks_proc, M.socks_url = proc, url
  require("custom.servidores.seguranca.acessos_abertos").track(proc, "ssh")
  notify("Conectando em " .. dest .. "...")
  -- o ssh só abre a porta depois de entrar no servidor: é esse o sinal de "ativo"
  local tries = 0
  local function check()
    if M.socks_proc ~= proc then
      return
    end
    tries = tries + 1
    listening(port, function(up)
      if M.socks_proc ~= proc then
        return
      elseif up then
        M.enable(url)
        if cb then
          cb(url)
        end
      elseif tries < M.WAIT * 4 then
        vim.defer_fn(check, 250)
      else
        stop_socks()
        notify(("O ssh -D para %s não conectou em %d s: desisti"):format(dest, M.WAIT), vim.log.levels.WARN)
        if cb then
          cb(nil)
        end
      end
    end)
  end
  check()
end

vim.api.nvim_create_autocmd("VimLeavePre", {
  group = vim.api.nvim_create_augroup("custom_rede_proxy", { clear = true }),
  callback = function()
    stop_socks()
  end,
})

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
      local from_system = not M.active and require("custom.rede.conexao_atual").env_proxy() or nil
      local lines = {
        "  Para curl, git por https, npm, pip… O ssh não usa proxy: deploy e túneis saem direto.",
        ("  Em uso: %s"):format(
          M.active or (from_system and from_system .. " (do sistema)") or "nenhum (saída direta)"
        ),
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
