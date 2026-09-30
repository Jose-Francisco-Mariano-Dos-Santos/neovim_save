------------------------------------------------------------------
-- COMPARTILHAR · LINK RESERVA PELA PORTA 443: pinggy.io (sem conta)
-- Para redes que bloqueiam a porta 7844 da Cloudflare (escolas, empresas,
-- Wi-Fi público) mas deixam sair HTTPS. Usa só o ssh do sistema:
--   ssh -p 443 -R0:<host>:<porta> a.pinggy.io        → https://….pinggy…
--   ssh -p 443 -R0:<host>:<porta> tls@a.pinggy.io    → tls://…  (SSH deste PC)
-- O plano grátis derruba o túnel em 60 min: o prazo nunca passa de M.MAX.
------------------------------------------------------------------
local M = {}

M.MAX = 3600
M.HOST = "a.pinggy.io"

-- chave do pinggy num arquivo próprio: não mexe no ~/.ssh/known_hosts
local function known_hosts()
  return vim.fn.stdpath("state") .. "/pinggy_known_hosts"
end

--- comando para o OUTRO computador entrar neste PC pelo endereço tls://host
--- (só porta 443: funciona até de outra rede que bloqueia a 22)
function M.ssh_command(user, host)
  return ('ssh -o ProxyCommand="openssl s_client -quiet -connect %s:443 -servername %s" %s@%s'):format(
    host,
    host,
    user,
    host
  )
end

--- abre o túnel para <host>:port (padrão 127.0.0.1)
--- mode "http" → cb("https://…"), mode "tls" → cb("tls://…"); ou cb(nil, erro)
--- explicado; retorna o processo
function M.tunnel(port, mode, cb, host)
  local done = false
  local function finish(u, err)
    if not done then
      done = true
      vim.schedule(function()
        cb(u, err)
      end)
    end
  end
  local pattern = mode == "tls" and "tls://[%w%-%.]+" or "https://[%w%-%.]*pinggy[%w%-%.]*"
  local function on_data(_, data)
    -- tira as cores (ESC[…m) que o pinggy manda
    data = (data or ""):gsub("\27%[[%d;?]*%a", "")
    -- "https://dashboard.pinggy.io" vem no aviso do plano grátis: não é o link
    for u in data:gmatch(pattern) do
      if not u:find("%.pinggy%.io$") then
        return finish(u)
      end
    end
    if data:find("Connection refused", 1, true) or data:find("timed out", 1, true) then
      return finish(nil, "a rede deste PC bloqueia também a porta 443 para o pinggy.io: use a internet do celular")
    end
  end
  local target = (mode == "tls" and "tls@" or "") .. M.HOST
  local ok, proc = pcall(vim.system, {
    "ssh",
    "-p",
    "443",
    "-T",
    "-n",
    "-o",
    "StrictHostKeyChecking=accept-new",
    "-o",
    "UserKnownHostsFile=" .. known_hosts(),
    "-o",
    "ServerAliveInterval=30",
    "-o",
    "ExitOnForwardFailure=yes",
    "-o",
    "BatchMode=yes",
    "-R",
    ("0:%s:%d"):format(host or "127.0.0.1", port),
    target,
  }, { text = true, stdout = on_data, stderr = on_data }, function(res)
    finish(nil, "o túnel reserva (pinggy.io) terminou (código " .. tostring(res.code) .. ")")
  end)
  if not ok then
    finish(nil, "ssh não encontrado: o link reserva precisa do cliente ssh")
    return nil
  end
  vim.defer_fn(function()
    finish(nil, "o link reserva não ficou pronto em 30 s (sem internet?)")
  end, 30000)
  return proc
end

return M
