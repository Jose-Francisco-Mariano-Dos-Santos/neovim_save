------------------------------------------------------------------
-- SERVIDORES · DADOS: a lista de servidores, checagens, túneis e apps.
--
-- Arquivo (FORA do git, contém IPs): stdpath("data")/servers.json
--   {
--     "servers": [{ "name": "vps", "host": "1.2.3.4", "user": "root", "port": 22, "key": "~/.ssh/id_ed25519" }],
--     "checks":  [{ "name": "API", "target": "https://api.site.com/health" }],
--     "tunnels": [{ "name": "pg", "server": "vps", "local": 15432, "remote_host": "127.0.0.1", "remote": 5432 }],
--     "deploys": [...], "stacks": [...]   (servidores/publicar)
--     "hidden":  [...]                    hosts do ~/.ssh/config ocultos
--   }
-- Os hosts do ~/.ssh/config também entram na lista (M.servers()).
-- Também: separar "usuário@host:porta", saber se um IP é de rede local ou
-- deste PC, exportar/importar para outra máquina.
------------------------------------------------------------------
local M = {}
local api, uv = vim.api, vim.uv
local notify = require("custom.base.avisos_e_perguntas").notifier("Servidores")
M.config = {
  file = vim.fn.stdpath("data") .. "/servers.json",
  interval = 60, -- segundos entre checagens do monitor
  timeout = 5000, -- ms por checagem
  ssh_options = {}, -- opções extras em todo ssh (ex: { "-o", "UserKnownHostsFile=..." })
}

function M.setup(opts)
  M.config = vim.tbl_deep_extend("force", M.config, opts or {})
end

---------------------------------------------------------------
-- Dados (servers.json)
---------------------------------------------------------------
function M.load()
  local f = io.open(M.config.file, "r")
  local data = {}
  if f then
    local ok, decoded = pcall(vim.json.decode, f:read("*a"))
    f:close()
    data = ok and type(decoded) == "table" and decoded or {}
  end
  data.servers = data.servers or {}
  data.checks = data.checks or {}
  data.tunnels = data.tunnels or {}
  data.deploys = data.deploys or {} -- servidores/publicar/
  data.stacks = data.stacks or {}
  data.hidden = data.hidden or {} -- hosts do ~/.ssh/config ocultos no painel
  return data
end

function M.save(data)
  vim.fn.mkdir(vim.fs.dirname(M.config.file), "p")
  local f = assert(io.open(M.config.file, "w"))
  -- IPs, usuários e caminhos de chave: não deixa outros usuários da máquina lerem
  pcall(vim.uv.fs_chmod, M.config.file, tonumber("600", 8))
  -- uma entrada por linha: fácil de editar à mão
  local out = { "{" }
  local keys = { "servers", "checks", "tunnels", "deploys", "stacks", "hidden" }
  for i, k in ipairs(keys) do
    out[#out + 1] = ('  "%s": ['):format(k)
    local list = data[k] or {}
    for j, item in ipairs(list) do
      out[#out + 1] = "    " .. vim.json.encode(item) .. (j < #list and "," or "")
    end
    out[#out + 1] = "  ]" .. (i < #keys and "," or "")
  end
  out[#out + 1] = "}"
  f:write(table.concat(out, "\n") .. "\n")
  f:close()
end

--- Hosts do ~/.ssh/config (sem curingas)
local function ssh_config_hosts()
  local f = io.open(vim.fn.expand("~/.ssh/config"), "r")
  if not f then
    return {}
  end
  local hosts, current = {}, {}
  for line in f:lines() do
    local key, value = line:match("^%s*(%w+)%s*=?%s*(.-)%s*$")
    key = key and key:lower()
    if key == "host" then
      current = {}
      for name in value:gmatch("%S+") do
        if not name:find("[*?!]") then
          local h = { name = name, alias = name, from_ssh_config = true }
          hosts[#hosts + 1] = h
          current[#current + 1] = h
        end
      end
    elseif key == "hostname" or key == "user" or key == "port" then
      for _, h in ipairs(current) do
        h[key == "hostname" and "host" or key] = value
      end
    end
  end
  f:close()
  for _, h in ipairs(hosts) do
    h.host = h.host or h.name
  end
  return hosts
end

--- Separa o que o usuário digitou em Host/IP: tira "http://", "usuário@",
--- caminho e ":porta" → host, porta (ou nil), usuário (ou nil)
function M.parse_host(text)
  local t = vim.trim(text or ""):gsub("^%a[%w+.-]*://", "")
  local user
  local u, rest = t:match("^([^@/]+)@(.+)$")
  if u then
    user, t = u, rest
  end
  t = t:gsub("/.*$", "")
  local v6, p6 = t:match("^%[([^%]]+)%]:?(%d*)$")
  if v6 then
    return v6, tonumber(p6), user
  end
  local h, p = t:match("^([^:]+):(%d+)$")
  if h then
    return h, tonumber(p), user
  end
  return t, nil, user
end

--- Confere o endereço digitado (para ui.input_valid) → ok, motivo
function M.check_host(text)
  local host = M.parse_host(text)
  if host == "" then
    return false, "Endereço vazio: digite o IP ou nome do servidor (ex: 192.168.0.10 ou vps.site.com)"
  elseif host:find("%s") then
    return false,
      ("Endereço inválido: “%s” tem espaço — digite só o IP ou nome (ex: 192.168.0.10)"):format(text)
  elseif not host:match("^[%w%.%-_:]+$") then
    return false, ("Endereço inválido: “%s” — use só letras, números, ponto, hífen (ou IPv6)"):format(text)
  end
  return true
end

--- IP de rede local (não é alcançável pela internet)
function M.is_private(host)
  local a, b = (host or ""):match("^(%d+)%.(%d+)%.%d+%.%d+$")
  a, b = tonumber(a), tonumber(b)
  if
    host == "localhost"
    or host == "::1"
    or a == 127
    or a == 10
    or (a == 192 and b == 168)
    or (a == 172 and b and b >= 16 and b <= 31)
  then
    return true
  end
  return false
end

--- o host é este próprio PC?
function M.is_this_pc(host)
  if host == "localhost" or host == "::1" or (host or ""):match("^127%.") then
    return true
  end
  for _, addrs in pairs(uv.interface_addresses() or {}) do
    for _, a in ipairs(addrs) do
      if a.ip == host then
        return true
      end
    end
  end
  return false
end

--- lista de servidores (servers.json + hosts do ~/.ssh/config). Aceita um
--- `data` já carregado (ex.: do painel) para não reler o arquivo à toa.
function M.servers(data)
  data = data or M.load()
  local list = vim.deepcopy(data.servers)
  local names, hidden = {}, {}
  for _, n in ipairs(data.hidden) do
    hidden[n] = true
  end
  for _, s in ipairs(list) do
    names[s.name] = true
    -- cadastro antigo com "IP:porta" no host: usa só o IP
    if s.host and s.host:find(":%d+$") and not s.host:find(":.*:") then
      s.host = M.parse_host(s.host)
    end
  end
  for _, h in ipairs(ssh_config_hosts()) do
    if not names[h.name] and not hidden[h.name] then
      list[#list + 1] = h
    end
  end
  return list
end

local function server_by_name(name)
  for _, s in ipairs(M.servers()) do
    if s.name == name then
      return s
    end
  end
end
M.server_by_name = server_by_name

---------------------------------------------------------------
-- Exportar / importar (levar os servidores para outra máquina)
---------------------------------------------------------------
--- troca IPs públicos por "IP" (mantém 127.0.0.1 e 0.0.0.0), inclusive no formato do sslip.io
local function strip_ips(v)
  if type(v) == "string" then
    v = v:gsub("(%d+)%.(%d+)%.(%d+)%.(%d+)", function(...)
      local ip = table.concat({ ... }, ".")
      return (ip == "127.0.0.1" or ip == "0.0.0.0") and ip or "IP"
    end)
    return (v:gsub("%d+%-%d+%-%d+%-%d+%.sslip%.io", "IP.sslip.io"))
  elseif type(v) == "table" then
    local out = {}
    for k, x in pairs(v) do
      out[k] = strip_ips(x)
    end
    return out
  end
  return v
end

--- Exporta servers.json para um arquivo (com ou sem os IPs)
function M.export()
  vim.ui.select({
    { false, "Sem IPs (modelo para compartilhar: nomes, usuários, deploys e checagens)" },
    { true, "Completo (com IPs — só para outra máquina SUA; não publique)" },
  }, {
    prompt = "Exportar servidores",
    format_item = function(x)
      return x[2]
    end,
  }, function(choice)
    if not choice then
      return
    end
    vim.ui.input(
      { prompt = "Salvar em: ", default = vim.fn.expand("~/servidores-exportados.json"), completion = "file" },
      function(path)
        if not path or path == "" then
          return
        end
        local data = M.load()
        if not choice[1] then
          data = strip_ips(data)
        end
        data.exportado = { em = os.date("%Y-%m-%d %H:%M"), com_ips = choice[1] }
        local f = io.open(vim.fn.expand(path), "w")
        if not f then
          return notify("Não consegui gravar em " .. path, vim.log.levels.ERROR)
        end
        f:write(vim.json.encode(data))
        f:close()
        notify(
          ("Exportado para %s (%d servidor(es), %d deploy(s))%s"):format(
            path,
            #data.servers,
            #data.deploys,
            choice[1] and " — contém IPs" or " — sem IPs"
          )
        )
      end
    )
  end)
end

--- Importa um arquivo exportado, somando ao que já existe (não sobrescreve nada)
function M.import()
  vim.ui.input(
    { prompt = "Arquivo exportado: ", default = vim.fn.expand("~/servidores-exportados.json"), completion = "file" },
    function(path)
      if not path or path == "" then
        return
      end
      local f = io.open(vim.fn.expand(path), "r")
      if not f then
        return notify("Arquivo não encontrado: " .. path, vim.log.levels.ERROR)
      end
      local ok, incoming = pcall(vim.json.decode, f:read("*a"))
      f:close()
      if not ok or type(incoming) ~= "table" then
        return notify("Arquivo inválido (não é um JSON exportado)", vim.log.levels.ERROR)
      end
      local data = M.load()
      -- chave de identidade de cada tipo de item: igual = já existe, é pulado
      local ids = {
        servers = function(x)
          return x.name
        end,
        checks = function(x)
          return x.target
        end,
        tunnels = function(x)
          return (x.server or "") .. ":" .. tostring(x["local"])
        end,
        deploys = function(x)
          return (x.name or "") .. "@" .. (x.server or "")
        end,
        stacks = function(x)
          return x.server
        end,
      }
      local added, skipped, fill = {}, 0, {}
      for kind, id in pairs(ids) do
        local have = {}
        for _, x in ipairs(data[kind]) do
          have[id(x)] = true
        end
        added[kind] = 0
        for _, x in ipairs(incoming[kind] or {}) do
          if have[id(x)] then
            skipped = skipped + 1
          else
            table.insert(data[kind], x)
            added[kind] = added[kind] + 1
            if kind == "servers" and (x.host == nil or x.host == "" or x.host == "IP") then
              fill[#fill + 1] = x.name
            end
          end
        end
      end
      M.save(data)
      local msg = ("Importado: %d servidor(es), %d deploy(s), %d checagem(ns), %d túnel(is); %d já existiam (mantidos)"):format(
        added.servers,
        added.deploys,
        added.checks,
        added.tunnels,
        skipped
      )
      if #fill > 0 then
        msg = msg .. "\nPreencha o IP de: " .. table.concat(fill, ", ") .. " (:Servers editar)"
      end
      notify(msg, #fill > 0 and vim.log.levels.WARN or vim.log.levels.INFO)
    end
  )
end

return M
