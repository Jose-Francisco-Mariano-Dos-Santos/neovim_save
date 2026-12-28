------------------------------------------------------------------
-- ESTE PC · ACESSO POR SERVIÇO OCULTO TOR (.onion)
-- O jeito que passa em MAIS bloqueio: o acesso inteiro vai por dentro do Tor,
-- então a rede só vê tráfego Tor (e, se o Tor for bloqueado, há as pontes
-- obfs4). Não precisa de porta 443 livre, de conta, nem de VPS.
--
-- Sobe um Tor PRÓPRIO (não mexe no tor do sistema, não precisa de root) com um
-- torrc nosso: SocksPort 0 (só serve o serviço oculto) e um HiddenService que
-- aponta o endereço .onion para o sshd deste PC (127.0.0.1:22). Lê o endereço
-- no arquivo `hostname` que o Tor gera.
--
-- No OUTRO computador é PRECISO ter o Tor rodando:
--   • daemon tor (SOCKS 127.0.0.1:9050):  torsocks ssh usuario@<...>.onion
--   • só o Tor Browser aberto (SOCKS 9150): use M.ssh_command_browser
-- "connection refused" do torsocks = o Tor do outro lado não está no ar (ou está
-- na 9150). O endereço só responde depois do Tor DESTE PC chegar a 100%.
------------------------------------------------------------------
local M = {}
local O = require("custom.base.sistema_operacional") -- Linux / macOS / Windows
local uv = vim.uv

M.BLOCKED_AFTER = 30000 -- ms sem passar de 50% até tentar com pontes

local function base_dir()
  return vim.fn.stdpath("state") .. "/acesso_onion"
end

-- programa que fala cada tipo de ponte; o lyrebird da Central vem primeiro
local CLIENTS = {
  obfs4 = { "~/.local/share/tunel/bin/lyrebird", "lyrebird", "obfs4proxy" },
  webtunnel = { "~/.local/share/tunel/bin/lyrebird", "lyrebird" },
  snowflake = { "snowflake-client" },
}

local function bridges_file()
  return base_dir() .. "/pontes.txt"
end

--- linhas "Bridge obfs4 …" (ou sem o "Bridge") de um texto → só as do primeiro tipo achado
---@return string[] linhas, string? tipo
function M.parse_bridges(text)
  local out, kind = {}, nil
  for line in (text or ""):gmatch("[^\r\n]+") do
    local b = vim.trim(line):gsub("^[Bb]ridge%s+", "")
    local t = b:match("^(%w+)%s+%S+:%d+%s")
    if t and CLIENTS[t] and (not kind or kind == t) then
      kind = t
      out[#out + 1] = "Bridge " .. b
    end
  end
  return out, kind
end

--- pontes para usar: as coladas aqui (kio → b); senão as que a Central já escolheu
---@return { lines:string[], kind:string, client:string }?
function M.bridges(files)
  local central = vim.fn.expand("~/.local/share/tunel/")
  for _, path in ipairs(files or { bridges_file(), central .. "pontes-privadas.txt", central .. "pontes-ativas.txt" }) do
    local f = io.open(path, "r")
    if f then
      local lines, kind = M.parse_bridges(f:read("*a"))
      f:close()
      for _, c in ipairs(kind and CLIENTS[kind] or {}) do
        local bin = vim.fn.exepath(vim.fn.expand(c))
        if bin ~= "" then
          return { lines = lines, kind = kind, client = bin }
        end
      end
    end
  end
end

--- abre o arquivo das pontes para colar as linhas
function M.edit_bridges()
  vim.fn.mkdir(base_dir(), "p")
  local path = bridges_file()
  if not uv.fs_stat(path) then
    vim.fn.writefile({
      "# Pontes do acesso .onion: cole uma por linha e salve (:w). Usadas quando a rede bloqueia o Tor.",
      "# Pegue em https://bridges.torproject.org/options (obfs4) ou no Telegram: @GetBridgesBot",
      "# Precisa do pacote obfs4proxy (ou lyrebird). Sem nada aqui, valem as pontes da Central.",
      "",
    }, path)
  end
  vim.cmd.edit(vim.fn.fnameescape(path))
end

--- conteúdo do torrc do nosso Tor (função pura: testável)
---@param bridges? { lines:string[], kind:string, client:string }
function M.torrc(dir, ssh_port, bridges)
  local extra = {}
  if bridges then
    extra = { "UseBridges 1", ("ClientTransportPlugin %s exec %s"):format(bridges.kind, bridges.client) }
    vim.list_extend(extra, bridges.lines)
  end
  return table.concat({
    "SocksPort 0", -- não oferecemos SOCKS: isto é só para servir o serviço oculto
    "Log notice stdout", -- para lermos o progresso ("Bootstrapped NN%")
    "DataDirectory " .. dir .. "/dados",
    "HiddenServiceDir " .. dir .. "/hs",
    ("HiddenServicePort 22 127.0.0.1:%d"):format(ssh_port or 22),
    table.concat(extra, "\n"),
    "", -- linha final
  }, "\n")
end

--- comando que o OUTRO computador roda para entrar (precisa de Tor + torsocks lá)
function M.ssh_command(user, onion)
  return ("torsocks ssh %s@%s"):format(user, onion)
end

--- variante para quem só tem o Tor Browser aberto (SOCKS na 9150, não na 9050)
function M.ssh_command_browser(user, onion)
  return ("ssh -o ProxyCommand='nc -X 5 -x 127.0.0.1:9150 %%h %%p' %s@%s"):format(user, onion)
end

--- "Bootstrapped NN%" na saída do tor → NN (número) ou nil. Um pedaço pode trazer várias
--- linhas ("95%" e "100%" juntos): vale a maior
function M.bootstrap_percent(data)
  local best
  for pct in (data or ""):gmatch("Bootstrapped (%d+)%%") do
    best = math.max(best or 0, tonumber(pct))
  end
  return best
end

--- lê o endereço .onion já gerado, ou nil
function M.read_hostname()
  local f = io.open(base_dir() .. "/hs/hostname", "r")
  if not f then
    return nil
  end
  local h = vim.trim(f:read("*a") or "")
  f:close()
  return h ~= "" and h or nil
end

--- sobe o serviço oculto. cb(onion, proc) ou cb(nil, erro).
--- opts: { ssh_port=22, on_stop=fun(código), on_progress=fun(pct), on_bridges=fun(tipo) }
--- Rede que bloqueia o Tor: parado abaixo de 50% por 30 s, tenta de novo com as pontes.
--- IMPORTANTE: só chama cb(onion) quando o Tor termina de conectar (Bootstrapped
--- 100%). O arquivo `hostname` aparece em 1-2 s, mas o endereço SÓ FUNCIONA depois
--- que o Tor publica o serviço na rede — avisar antes dava "connection refused".
function M.start(cb, opts)
  opts = opts or {}
  if O.is_win then
    return cb(nil, "No Windows o serviço oculto não é montado por aqui. Use o Tailscale (passa em quase tudo).")
  end
  if not O.has("tor") then
    return cb(nil, "O 'tor' não está instalado: instale o pacote tor (:DevCheck) e tente de novo.")
  end
  local dir = base_dir()
  local hs = dir .. "/hs"
  vim.fn.mkdir(dir .. "/dados", "p")
  vim.fn.mkdir(hs, "p")
  -- o Tor EXIGE que a pasta do serviço oculto seja 0700 (senão recusa subir)
  pcall(uv.fs_chmod, hs, tonumber("700", 8))
  pcall(uv.fs_chmod, dir .. "/dados", tonumber("700", 8))
  local bridges = opts.use_bridges and M.bridges() or nil
  local rc = dir .. "/torrc"
  local f, err = io.open(rc, "w")
  if not f then
    return cb(nil, "não consegui escrever o torrc: " .. tostring(err))
  end
  f:write(M.torrc(dir, opts.ssh_port, bridges))
  f:close()

  local done, ready, retrying = false, false, false
  local last_pct = 0
  local function finish(onion, e)
    if not done then
      done = true
      ready = onion ~= nil
      vim.schedule(function()
        cb(onion, e)
      end)
    end
  end

  local proc
  proc = vim.system({ "tor", "-f", rc }, {
    text = true,
    stdout = function(_, data)
      local pct = M.bootstrap_percent(data)
      if pct and pct > last_pct then
        last_pct = pct
        if opts.on_progress then
          vim.schedule(function()
            opts.on_progress(pct)
          end)
        end
      end
      -- pronto de verdade: 100% conectado E o endereço já gerado
      if last_pct >= 100 then
        local onion = M.read_hostname()
        if onion then
          -- uma folga para o serviço terminar de publicar na rede
          vim.defer_fn(function()
            finish(onion, proc)
          end, 2000)
        end
      end
    end,
  }, function(res)
    if ready and opts.on_stop then
      return vim.schedule(function()
        opts.on_stop(res.code)
      end)
    end
    if retrying then
      return vim.schedule(function() -- só agora a pasta de dados está livre para o próximo
        M.start(cb, vim.tbl_extend("force", opts, { use_bridges = true }))
      end)
    end
    finish(nil, "o Tor do serviço oculto parou (código " .. tostring(res.code) .. ")")
  end)

  require("custom.servidores.seguranca.acessos_abertos").track(proc, "tor")

  if not opts.use_bridges then
    vim.defer_fn(function()
      local b = not done and last_pct < 50 and M.bridges()
      if b then
        done, retrying = true, true
        if opts.on_bridges then
          opts.on_bridges(b.kind)
        end
        pcall(function()
          proc:kill(15)
        end)
      end
    end, M.BLOCKED_AFTER)
  end

  -- tempo limite: publicar o serviço na 1ª vez pode levar ~60-90 s
  vim.defer_fn(function()
    if not done then
      pcall(function()
        proc:kill(15)
      end)
      local hint = last_pct < 100
          and (" O Tor parou em %d%%. %s"):format(
            last_pct,
            bridges and "Nem as pontes passaram: cole outras em <leader>kio → b."
              or "Esta rede bloqueia o próprio Tor? Cole pontes obfs4 em <leader>kio → b e tente de novo."
          )
        or ""
      finish(nil, "o serviço oculto não ficou pronto em 90 s." .. hint)
    end
  end, 90000)

  return proc
end

return M
