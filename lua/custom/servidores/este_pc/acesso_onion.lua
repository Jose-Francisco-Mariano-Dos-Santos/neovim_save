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

local function base_dir()
  return vim.fn.stdpath("state") .. "/acesso_onion"
end

--- conteúdo do torrc do nosso Tor (função pura: testável)
function M.torrc(dir, ssh_port)
  return table.concat({
    "SocksPort 0", -- não oferecemos SOCKS: isto é só para servir o serviço oculto
    "Log notice stdout", -- para lermos o progresso ("Bootstrapped NN%")
    "DataDirectory " .. dir .. "/dados",
    "HiddenServiceDir " .. dir .. "/hs",
    ("HiddenServicePort 22 127.0.0.1:%d"):format(ssh_port or 22),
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

--- "Bootstrapped NN%" na saída do tor → NN (número) ou nil
function M.bootstrap_percent(data)
  local pct = (data or ""):match("Bootstrapped (%d+)%%")
  return pct and tonumber(pct) or nil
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
--- opts: { ssh_port=22, on_stop=fun(código), on_progress=fun(pct) }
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
  local rc = dir .. "/torrc"
  local f, err = io.open(rc, "w")
  if not f then
    return cb(nil, "não consegui escrever o torrc: " .. tostring(err))
  end
  f:write(M.torrc(dir, opts.ssh_port))
  f:close()

  local done, ready = false, false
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
    finish(nil, "o Tor do serviço oculto parou (código " .. tostring(res.code) .. ")")
  end)

  require("custom.servidores.seguranca.acessos_abertos").track(proc, "tor")

  -- tempo limite: publicar o serviço na 1ª vez pode levar ~60-90 s
  vim.defer_fn(function()
    if not done then
      pcall(function()
        proc:kill(15)
      end)
      local hint = last_pct < 100
          and (" O Tor parou em %d%%: esta rede bloqueia o próprio Tor? Ligue pontes/obfs4 em <leader>kio."):format(
            last_pct
          )
        or ""
      finish(nil, "o serviço oculto não ficou pronto em 90 s." .. hint)
    end
  end, 90000)

  return proc
end

return M
