------------------------------------------------------------------
-- SEGURANÇA · VIGIA: timers em segundo plano (ligados 1 min depois de abrir
-- o Neovim, em base/inicializacao.lua): prazos vencidos (a cada 30 s) e coisas
-- abertas na rede há muito tempo (a cada 15 min, avisa uma vez por item).
------------------------------------------------------------------
local M = {}
local uv = vim.uv
local Registro = require("custom.servidores.seguranca.acessos_abertos")
local Varredura = require("custom.servidores.seguranca.procurar_portas_abertas")
local notify = require("custom.base.avisos_e_perguntas").notifier("Segurança")
local MED = "▲"

---------------------------------------------------------------
-- Vigia em segundo plano: prazos (30s) e coisas abertas há muito tempo
---------------------------------------------------------------
local ttl_timer, scan_timer
local warned = {} -- avisa uma vez por item por sessão

local function check_ttls()
  for _, e in pairs(Registro.items) do
    local left = Registro.remaining(e)
    if left and left <= 0 then
      Registro.ask_expired(e)
    end
  end
end

--- varredura de segundo plano (pública para os testes)
function M.check_long_running()
  Varredura.scan(function(r)
    local msgs = {}
    for _, e in ipairs(r.ports) do
      local key = "port:" .. e.port .. ":" .. (e.pid or "")
      if e.age and e.age > Registro.config.long_running and not warned[key] then
        warned[key] = true
        msgs[#msgs + 1] = ("%s %s (porta %d) aberto na rede há %s"):format(
          MED,
          Varredura.port_label(e),
          e.port,
          Registro.human(e.age)
        )
      end
    end
    for _, c in ipairs(r.containers) do
      local key = "ctr:" .. c.name
      if
        c.public
        and not warned[key]
        and (c.age:find("hour") or c.age:find("day") or c.age:find("week") or c.age:find("month"))
      then
        warned[key] = true
        msgs[#msgs + 1] = ("%s container %s publicado na rede (%s)"):format(MED, c.name, c.age)
      end
    end
    -- SSH ligado pelo Neovim com prazo vencido (de uma sessão anterior)
    local st = Registro.read_state()
    if r.ssh and r.ssh.on and st.ssh_until and st.ssh_until < os.time() and not warned.ssh then
      warned.ssh = true
      vim.ui.select({ "Desligar agora", "Manter ligado" }, {
        prompt = ("SSH deste PC foi ligado com prazo até %s (já passou). Desligar?"):format(
          os.date("%d/%m %H:%M", st.ssh_until)
        ),
      }, function(choice)
        if choice == "Desligar agora" then
          require("custom.servidores.este_pc").ssh_disable()
        elseif choice == "Manter ligado" then
          local now = Registro.read_state()
          now.ssh_until = nil
          Registro.write_state(now)
        end
        -- Esc: o prazo fica e a pergunta volta só na próxima abertura (warned.ssh)
      end)
    end
    if #msgs > 0 then
      notify(
        table.concat(msgs, "\n")
          .. "\n\nConsumindo recursos ou exposto sem necessidade? <leader>kz para ver e encerrar.",
        vim.log.levels.WARN
      )
    end
  end)
end

--- liga o vigia (idempotente)
function M.watch()
  if not ttl_timer then
    ttl_timer = uv.new_timer()
    ttl_timer:start(30000, 30000, vim.schedule_wrap(check_ttls))
    -- uma vez por abertura: programas que um Neovim morto deixou rodando
    vim.schedule(Registro.check_orphans)
    vim.defer_fn(require("custom.servidores.seguranca.porta_temporaria").check_leftover, 3000)
  end
  if not scan_timer then
    scan_timer = uv.new_timer()
    scan_timer:start(60000, Registro.config.watch_every * 1000, vim.schedule_wrap(M.check_long_running))
  end
end

return M
