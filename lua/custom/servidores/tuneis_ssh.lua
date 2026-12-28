------------------------------------------------------------------
-- SERVIDORES · TÚNEIS SSH: acessar uma porta do servidor como se fosse
-- deste PC (ssh -L). Os túneis fecham ao sair do Neovim.
------------------------------------------------------------------
local M = {}
local api, uv = vim.api, vim.uv
local Dados = require("custom.servidores.dados_salvos")
local Lista = require("custom.base.janela_de_lista")
local Monitor = require("custom.servidores.monitor")
local Ssh = require("custom.servidores.ssh")
local ui = require("custom.base.avisos_e_perguntas")
local notify = ui.notifier("Servidores")
---------------------------------------------------------------
-- Túneis SSH (porta remota -> localhost)
---------------------------------------------------------------
M.active = {} ---@type table<string, {tunnel:table, proc:vim.SystemObj}>

local function tunnel_key(t)
  return ("%s:%d"):format(t.server, t["local"])
end

--- túnel já aberto deste servidor para esta porta de lá → tunnel | nil
function M.find(server_name, remote)
  for _, a in pairs(M.active) do
    if a.tunnel.server == server_name and a.tunnel.remote == remote then
      return a.tunnel
    end
  end
end

--- 1ª porta livre deste PC a partir de `port` (dois servidores com o mesmo banco)
function M.free_port(port)
  for p = port, port + 50 do
    local sock = uv.new_tcp()
    local free = sock:bind("127.0.0.1", p) and sock:listen(1, function() end)
    sock:close()
    if free then
      return p
    end
  end
  return port
end

-- quanto esperar o túnel ficar de pé (conectar + entrar pela chave)
M.wait_ms = 15000

--- Abre o túnel → cb(true) quando a porta local atende; cb(false) se ele não subiu
function M.tunnel_start(t, cb)
  cb = cb or function() end
  local server = Dados.server_by_name(t.server)
  if not server then
    return notify("Servidor não encontrado: " .. tostring(t.server), vim.log.levels.ERROR)
  end
  if M.active[tunnel_key(t)] then
    return notify("Túnel já ativo: localhost:" .. t["local"])
  end
  Monitor.check("127.0.0.1:" .. t["local"], function(busy)
    if busy then
      return notify(("A porta local %d já está em uso"):format(t["local"]), vim.log.levels.ERROR)
    end
    local cmd = Ssh.ssh_base(server, { batch = true })
    table.insert(cmd, 2, "-N") -- sem shell remoto, só o encaminhamento
    local dest = table.remove(cmd)
    vim.list_extend(cmd, {
      "-o",
      "ExitOnForwardFailure=yes",
      "-o",
      "ServerAliveInterval=30",
      "-L",
      ("%d:%s:%d"):format(t["local"], t.remote_host or "127.0.0.1", t.remote),
      dest,
    })
    local key = tunnel_key(t)
    local ready = false
    local proc = vim.system(
      cmd,
      { text = true },
      vim.schedule_wrap(function(res)
        if M.active[key] then
          M.active[key] = nil
          notify(
            ("Túnel %s encerrado (código %d) %s"):format(t.name or key, res.code, vim.trim(res.stderr or "")),
            vim.log.levels.WARN
          )
          if not ready then
            cb(false)
          end
        end
      end)
    )
    M.active[key] = { tunnel = t, proc = proc }
    local t0 = uv.now()
    -- o ssh só escuta na porta local depois de entrar no servidor
    local function poll()
      if not (M.active[key] and M.active[key].proc == proc) then
        return
      end
      Monitor.check("127.0.0.1:" .. t["local"], function(up)
        if not (M.active[key] and M.active[key].proc == proc) then
          return
        elseif up then
          ready = true
          notify(
            ("Túnel ativo: localhost:%d → %s %s:%d"):format(
              t["local"],
              t.server,
              t.remote_host or "127.0.0.1",
              t.remote
            )
          )
          return cb(true)
        elseif uv.now() - t0 > M.wait_ms then
          M.active[key] = nil
          proc:kill("sigterm")
          notify(("O túnel para %s não subiu em %d s"):format(t.server, M.wait_ms / 1000), vim.log.levels.ERROR)
          return cb(false)
        end
        vim.defer_fn(poll, 200)
      end)
    end
    poll()
  end)
end

function M.tunnel_stop(t)
  local key = tunnel_key(t)
  local a = M.active[key]
  if a then
    M.active[key] = nil
    a.proc:kill("sigterm")
    notify("Túnel fechado: localhost:" .. t["local"])
  end
end

vim.api.nvim_create_autocmd("VimLeavePre", {
  group = vim.api.nvim_create_augroup("custom_servers_tunnels", { clear = true }),
  callback = function()
    for _, a in pairs(M.active) do
      pcall(function()
        a.proc:kill("sigterm")
      end)
    end
  end,
})

--- dica da porta remota: os bancos ligados na stack deste servidor
function M.remote_port_hint(server_name)
  local Bancos = require("custom.servidores.publicar.bancos_do_servidor")
  local st = require("custom.servidores.publicar.dados_de_publicacao").stack_of(server_name)
  local ports = vim.tbl_map(function(b)
    return ("%d %s"):format(b.porta, b.nome)
  end, Bancos.ligados(st))
  if #ports == 0 then
    return "a porta do serviço no servidor, ex: 5432 do Postgres"
  end
  return "a porta do serviço no servidor; bancos da stack: " .. table.concat(ports, ", ")
end

--- Pergunta os dados de um túnel novo (porta remota já conhecida é opcional)
function M.tunnel_new(server, remote_port, cb)
  local function ask_ports(s)
    ui.input_port("Porta remota (no servidor): ", remote_port, function(rp)
      ui.input_port("Porta local (nesta máquina): ", rp < 1024 and rp + 10000 or rp, function(lp)
        local t = {
          name = ("%s %d"):format(s.name, rp),
          server = s.name,
          ["local"] = lp,
          remote_host = "127.0.0.1",
          remote = rp,
        }
        if vim.fn.confirm("Salvar este túnel na lista?", "&Sim\n&Não", 1) == 1 then
          local data = Dados.load()
          data.tunnels[#data.tunnels + 1] = t
          Dados.save(data)
        end
        M.tunnel_start(t, cb)
      end, { min = 1024, why = "abaixo de 1024 precisa de administrador; ex: 15432" })
    end, { why = M.remote_port_hint(s.name) })
  end
  if server then
    return ask_ports(server)
  end
  require("custom.servidores.gerenciar_servidores").pick_server(ask_ports)
end

function M.tunnels_view()
  Lista.view({
    title = "Túneis SSH",
    render = function(set)
      local lines = { "  Túnel = acessar uma porta do servidor como se fosse local (ssh -L)", "" }
      local items, hl = {}, { { 0, "Comment" } }
      local seen = {}
      local list = vim.deepcopy(Dados.load().tunnels)
      for _, a in pairs(M.active) do
        list[#list + 1] = a.tunnel
      end
      for _, t in ipairs(list) do
        local key = tunnel_key(t)
        if not seen[key] then
          seen[key] = true
          local on = M.active[key] ~= nil
          lines[#lines + 1] = ("  %s %-20s localhost:%-6d → %s %s:%d"):format(
            on and "●" or "○",
            t.name or key,
            t["local"],
            t.server,
            t.remote_host or "127.0.0.1",
            t.remote
          )
          items[#lines] = t
          hl[#hl + 1] = { #lines - 1, on and "DiagnosticOk" or "Comment" }
        end
      end
      if #list == 0 then
        lines[#lines + 1] = "  (nenhum) — tecla A cria um"
      end
      set(lines, items, hl)
    end,
    keys = {
      {
        "<CR>",
        function(t, v)
          if not t then
            return
          end
          if M.active[tunnel_key(t)] then
            M.tunnel_stop(t)
            v.refresh()
          else
            M.tunnel_start(t, v.refresh)
          end
        end,
        "liga/desliga",
      },
      {
        "A",
        function(_, v)
          M.tunnel_new(nil, nil, v.refresh)
        end,
        "novo",
      },
      {
        "o",
        function(t)
          if t then
            vim.ui.open(("http://localhost:%d"):format(t["local"]))
          end
        end,
        "abrir no navegador",
      },
      {
        "d",
        function(t, v)
          if t and vim.fn.confirm("Remover o túnel salvo " .. (t.name or "") .. "?", "&Sim\n&Não", 2) == 1 then
            M.tunnel_stop(t)
            local data = Dados.load()
            data.tunnels = vim.tbl_filter(function(x)
              return tunnel_key(x) ~= tunnel_key(t)
            end, data.tunnels)
            Dados.save(data)
            v.refresh()
          end
        end,
        "remover",
      },
    },
  })
end

return M
