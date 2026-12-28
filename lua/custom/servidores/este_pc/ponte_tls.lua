------------------------------------------------------------------
-- ESTE PC · PONTE TLS → SSH (para o túnel tls@ do pinggy.io, só porta 443)
-- O pinggy só REPASSA o TLS (não decifra). Sem esta ponte o sshd recebe o
-- TLS do `openssl s_client` e derruba a conexão ("write:errno=104").
-- Sobe ponte_tls.py (Python 3 do sistema, sem pacote extra) em 127.0.0.1:<porta livre>
-- com um certificado autoassinado próprio (quem protege é a chave SSH).
------------------------------------------------------------------
local M = {}
local O = require("custom.base.sistema_operacional") -- Linux / macOS / Windows

local script = vim.fs.joinpath(vim.fs.dirname(debug.getinfo(1, "S").source:sub(2)), "ponte_tls.py")

local function cert_paths()
  local dir = vim.fn.stdpath("state") .. "/ponte_tls"
  return dir, dir .. "/cert.pem", dir .. "/chave.pem"
end

--- garante o certificado; cb(cert, key) ou cb(nil, erro)
local function ensure_cert(cb)
  local dir, cert, key = cert_paths()
  if vim.uv.fs_stat(cert) and vim.uv.fs_stat(key) then
    return cb(cert, key)
  end
  if vim.fn.executable("openssl") == 0 then
    return cb(nil, "openssl não encontrado: precisa dele para o certificado da ponte TLS")
  end
  vim.fn.mkdir(dir, "p", "0700")
  vim.system({
    "openssl",
    "req",
    "-x509",
    "-newkey",
    "ec",
    "-pkeyopt",
    "ec_paramgen_curve:prime256v1",
    "-nodes",
    "-days",
    "3650",
    "-subj",
    "/CN=ponte-ssh",
    "-keyout",
    key,
    "-out",
    cert,
  }, { text = true }, function(res)
    vim.schedule(function()
      if res.code ~= 0 then
        return cb(nil, "não consegui criar o certificado: " .. (res.stderr or ""))
      end
      vim.uv.fs_chmod(key, tonumber("600", 8))
      cb(cert, key)
    end)
  end)
end

--- sobe a ponte para o sshd (porta 22). cb(porta_local, proc) ou cb(nil, erro)
--- on_stop(código): chamado se a ponte parar DEPOIS de pronta (quem a derrubou
--- de propósito já sabe; serve para avisar e fechar o que dependia dela)
function M.start(cb, ssh_port, on_stop)
  -- python3 · python · py: no Windows "python3" costuma ser só o atalho da loja
  local py = O.python()
  if not O.has(py) then
    return cb(nil, "Python 3 não encontrado: a ponte TLS precisa dele (:DevCheck)")
  end
  ensure_cert(function(cert, key)
    if not cert then
      return cb(nil, key)
    end
    local done, ready = false, false
    local function finish(p, e)
      if not done then
        done = true
        ready = p ~= nil
        vim.schedule(function()
          cb(p, e)
        end)
      end
    end
    local proc
    proc = vim.system({ py, "-I", script, cert, key, tostring(ssh_port or 22) }, {
      text = true,
      stdout = function(_, data)
        local p = (data or ""):match("PORTA (%d+)")
        if p then
          finish(tonumber(p), proc)
        end
      end,
    }, function(res)
      if ready and on_stop then
        return vim.schedule(function()
          on_stop(res.code)
        end)
      end
      finish(nil, "a ponte TLS parou (código " .. tostring(res.code) .. ")")
    end)
    require("custom.servidores.seguranca.acessos_abertos").track(proc, py)
    vim.defer_fn(function()
      if not done then
        pcall(function()
          proc:kill(15)
        end)
      end
      finish(nil, "a ponte TLS não ficou pronta em 10 s")
    end, 10000)
  end)
end

return M
