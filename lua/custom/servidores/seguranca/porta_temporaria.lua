------------------------------------------------------------------
-- SEGURANÇA · PORTA TEMPORÁRIA: com o ufw ligado, uma porta aberta pelo
-- Neovim na rede local (receber chave, pasta, Live Server) fica bloqueada
-- para os outros aparelhos. Aqui ela é liberada SÓ para a rede local deste
-- PC, com prévia e sudo, e a regra é apagada ao fechar. Ao sair do Neovim não
-- dá para apagar (o sudo pede senha e travaria a saída): a regra fica anotada e a
-- próxima abertura avisa.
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

--- regra do ufw para `port` só a partir da rede de `ip`
function M.rule(port, ip)
  local net = O.lan_range(ip)
  return net and ("allow from %s to any port %d proto tcp"):format(net, port)
end

---------------------------------------------------------------
-- Regras em pé: um arquivo por Neovim (stdpath("state")/portas-temporarias/<pid>.json)
---------------------------------------------------------------
local active = {} ---@type table<string, true>

local function dir()
  local state = require("custom.servidores.seguranca.acessos_abertos").config.state_file
  return vim.fs.dirname(state) .. "/portas-temporarias"
end

local function save()
  local file = ("%s/%d.json"):format(dir(), vim.uv.os_getpid())
  if next(active) == nil then
    return os.remove(file)
  end
  vim.fn.mkdir(dir(), "p")
  local f = io.open(file, "w")
  if f then
    f:write(vim.json.encode(vim.tbl_keys(active)))
    f:close()
  end
end

--- apaga a regra e, se deu certo, a anotação dela
local function delete(rule, port)
  if vim.v.exiting ~= vim.NIL then
    return -- saindo do Neovim: fica anotada, a próxima abertura avisa
  end
  require("custom.servidores.executar_com_previa").run_script(
    nil,
    "sudo ufw delete " .. rule,
    "Fechar porta temporária " .. port,
    function(code)
      if code == 0 then
        active[rule] = nil
        save()
      end
    end
  )
end

--- regras que ficaram de um Neovim que já fechou → { {path, rules} }
function M.leftover()
  local out = {}
  for name in vim.fs.dir(dir()) do
    local owner = tonumber(name:match("^(%d+)%.json$"))
    if owner and owner ~= vim.uv.os_getpid() and vim.uv.kill(owner, 0) ~= 0 then
      local path = dir() .. "/" .. name
      local good, rules = pcall(function()
        return vim.json.decode(table.concat(vim.fn.readfile(path), "\n"))
      end)
      -- só o formato que M.rule escreve: o texto vai para um sudo
      rules = vim.tbl_filter(function(r)
        return type(r) == "string" and r:match("^allow from [%d%.]+/%d+ to any port %d+ proto tcp$") ~= nil
      end, good and type(rules) == "table" and rules or {})
      if #rules == 0 then
        os.remove(path)
      else
        out[#out + 1] = { path = path, rules = rules }
      end
    end
  end
  return out
end

--- na abertura: avisa da liberação que ficou e oferece apagar
function M.check_leftover()
  local left = M.leftover()
  if #left == 0 then
    return
  end
  local ports, cmds = {}, {}
  for _, l in ipairs(left) do
    for _, r in ipairs(l.rules) do
      ports[#ports + 1] = r:match("port (%d+)")
      cmds[#cmds + 1] = "sudo ufw delete " .. r
    end
  end
  local function forget()
    for _, l in ipairs(left) do
      os.remove(l.path)
    end
  end
  vim.ui.select({ "Fechar no firewall (pede a senha)", "Deixar aberta" }, {
    prompt = ("O Neovim saiu e a porta %s continua liberada no firewall para a rede local"):format(
      table.concat(ports, ", ")
    ),
  }, function(_, idx)
    if idx == 1 then
      require("custom.servidores.executar_com_previa").confirm_run(
        nil,
        "Fechar porta temporária",
        table.concat(cmds, "\n"),
        function(code)
          if code == 0 then
            forget()
          end
        end
      )
    elseif idx == 2 then
      forget()
    end -- Esc: pergunta de novo na próxima abertura
  end)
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
      active[r] = true
      save()
      if closed then
        -- fechou antes da senha do sudo: apaga já
        delete(r, port)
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
      delete(rule, port)
    end
  end
  return h
end

return M
