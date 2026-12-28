------------------------------------------------------------------
-- SEGURANÇA · PORTA TEMPORÁRIA: com o ufw ligado, uma porta aberta pelo
-- Neovim na rede local (receber chave, pasta, Live Server) fica bloqueada
-- para os outros aparelhos. Aqui ela é liberada SÓ para a rede /24 deste
-- PC, com prévia e sudo, e a regra é apagada ao fechar.
--
--   local h = PortaTemp.open(porta, ip, "motivo")   -- nada acontece sem ufw ligado
--   h.close()                                       -- apaga a regra (se houver)
------------------------------------------------------------------
local M = {}
local O = require("custom.base.sistema_operacional") -- Linux / macOS / Windows

--- /etc/ufw/ufw.conf dá para ler sem sudo (ufw status não)
function M.ufw_on()
  local f = not O.is_win and not O.is_mac and io.open("/etc/ufw/ufw.conf", "r")
  if not f then
    return false
  end
  local on = f:read("*a"):match("\nENABLED=yes") ~= nil
  f:close()
  return on
end

--- regra do ufw para `port` só a partir da rede /24 de `ip`
function M.rule(port, ip)
  local net = (ip or ""):match("^(%d+%.%d+%.%d+)%.%d+$")
  return net and ("allow from %s.0/24 to any port %d proto tcp"):format(net, port)
end

--- Libera `port` na rede local se o ufw estiver ligado → { close = fn }
function M.open(port, ip, why)
  local h, rule, closed = {}, nil, false
  local r = M.ufw_on() and M.rule(port, ip)
  if r then
    local Exec = require("custom.servidores.executar_com_previa")
    Exec.confirm_run(nil, "Liberar porta " .. port .. " (ufw)", "sudo ufw " .. r, function(c)
      if c ~= 0 then
        return
      end
      if closed then
        -- fechou antes da senha do sudo: apaga já
        Exec.run_script(nil, "sudo ufw delete " .. r, "Fechar porta temporária " .. port)
      else
        rule = r
      end
    end, {
      ("o ufw está ligado: libera a porta %d só para a rede local enquanto %s (fecha depois)"):format(
        port,
        why or "estiver aberta"
      ),
    })
  end
  function h.close()
    if closed then
      return
    end
    closed = true
    if rule then
      require("custom.servidores.executar_com_previa").run_script(
        nil,
        "sudo ufw delete " .. rule,
        "Fechar porta temporária " .. port
      )
    end
  end
  return h
end

return M
