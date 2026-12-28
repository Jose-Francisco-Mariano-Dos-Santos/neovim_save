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
local KEYS = { "servers", "checks", "tunnels", "deploys", "stacks", "hidden" }

--- lê o arquivo → dados | nil, motivo. Sem arquivo (ou vazio) = {}
local function read_file()
  local f = io.open(M.config.file, "r")
  if not f then
    -- existe mas não abre (permissão, disco): não é "lista vazia"
    if uv.fs_stat(M.config.file) then
      return nil, "não consegui ler o arquivo (permissão?)"
    end
    return {}
  end
  local text = f:read("*a") or ""
  f:close()
  if vim.trim(text) == "" then
    return {}, nil, text
  end
  local ok, decoded = pcall(vim.json.decode, text)
  if not ok then
    local pos = tonumber(tostring(decoded):match("at character (%d+)"))
    if pos then
      local _, breaks = text:sub(1, pos):gsub("\n", "")
      return nil, ("erro de digitação perto da linha %d"):format(breaks + 1)
    end
    return nil, "não é um JSON válido"
  end
  if type(decoded) ~= "table" then
    return nil, "não é um JSON válido"
  end
  for _, k in ipairs(KEYS) do
    if decoded[k] == vim.NIL or (type(decoded[k]) == "table" and next(decoded[k]) == nil) then
      decoded[k] = nil -- null ou {}: vazio, sem reclamar
    elseif decoded[k] ~= nil and not vim.islist(decoded[k]) then
      return nil, ("“%s” deveria ser uma lista: [ ... ]"):format(k)
    end
  end
  return decoded, nil, text
end

local function broken_msg(why)
  local msg = ("%s está com problema: %s. Nada será salvo até corrigir em :Servers editar"):format(
    vim.fn.fnamemodify(M.config.file, ":~"),
    why
  )
  if uv.fs_stat(M.config.file .. ".bak") then
    msg = msg .. "\nA versão anterior está em " .. vim.fn.fnamemodify(M.config.file .. ".bak", ":~")
  end
  return msg
end

-- arquivo já avisado: monitor e painel leem o tempo todo, e um aviso basta
local warned

--- Dados do servers.json. Com erro no arquivo: avisa uma vez, devolve listas
--- vazias com `erro` preenchido (as telas continuam) e o M.save recusa gravar.
function M.load()
  local data, why = read_file()
  if data then
    warned = nil
  else
    data = { erro = why }
    if warned ~= M.config.file then
      warned = M.config.file
      vim.schedule(function()
        notify(broken_msg(why), vim.log.levels.ERROR)
      end)
    end
  end
  for _, k in ipairs(KEYS) do -- deploys e stacks: servidores/publicar/; hidden: ocultos no painel
    data[k] = data[k] or {}
  end
  return data
end

--- grava só para você ler (IPs, usuários e caminhos de chave) → true | nil, erro
local function write_private(path, text)
  -- 600 desde a criação: nunca existe um instante em que outros possam ler
  local fd, err = uv.fs_open(path, "w", tonumber("600", 8))
  if not fd then
    return nil, err
  end
  pcall(uv.fs_chmod, path, tonumber("600", 8))
  local n, werr = uv.fs_write(fd, text)
  if n == #text then
    uv.fs_fsync(fd)
  end
  uv.fs_close(fd)
  if n ~= #text then
    uv.fs_unlink(path)
    return nil, werr or "disco cheio?"
  end
  return true
end

--- Grava por troca de arquivo (uma queda no meio não deixa metade) e guarda a
--- versão anterior em servers.json.bak. Arquivo atual com erro: avisa e PARA
--- com erro, para quem chamou não dizer "salvo".
function M.save(data)
  local old, why, old_text = read_file()
  if not old then
    notify(broken_msg(why), vim.log.levels.ERROR)
    error("servers.json não foi alterado: " .. why, 0)
  end
  -- link simbólico (dotfiles): troca o arquivo de verdade, não o link
  local file = uv.fs_realpath(M.config.file) or M.config.file
  vim.fn.mkdir(vim.fs.dirname(file), "p")
  -- uma entrada por linha: fácil de editar à mão
  local out = { "{" }
  for i, k in ipairs(KEYS) do
    out[#out + 1] = ('  "%s": ['):format(k)
    local list = data[k] or {}
    for j, item in ipairs(list) do
      out[#out + 1] = "    " .. vim.json.encode(item) .. (j < #list and "," or "")
    end
    out[#out + 1] = "  ]" .. (i < #KEYS and "," or "")
  end
  out[#out + 1] = "}"
  local text = table.concat(out, "\n") .. "\n"
  if text == old_text then
    return
  end
  if old_text and vim.trim(old_text) ~= "" then
    local ok, err = write_private(M.config.file .. ".bak", old_text)
    if not ok then
      notify("Sem cópia de segurança do servers.json: " .. tostring(err), vim.log.levels.WARN)
    end
  end
  local tmp = ("%s.%d.tmp"):format(file, uv.os_getpid())
  local ok, err = write_private(tmp, text)
  if ok then
    ok, err = uv.fs_rename(tmp, file)
  end
  if not ok then
    uv.fs_unlink(tmp)
    notify("Não consegui gravar " .. M.config.file .. ": " .. tostring(err), vim.log.levels.ERROR)
    error("servers.json não foi gravado", 0)
  end
end

--- arquivos de uma linha Include: "~" e curingas; caminho relativo parte do ~/.ssh
local function included_files(value)
  local files = {}
  local words = {}
  value = value:gsub('"([^"]*)"', function(w)
    words[#words + 1] = w
    return ""
  end)
  vim.list_extend(words, vim.split(value, "%s+", { trimempty = true }))
  for _, w in ipairs(words) do
    if w:sub(1, 1) == "~" then
      w = vim.fn.expand("~") .. w:sub(2)
    elseif not w:match("^[/\\]") and not w:match("^%a:") then
      w = vim.fn.expand("~/.ssh") .. "/" .. w
    end
    vim.list_extend(files, vim.fn.glob(w, true, true))
  end
  return files
end

local MAX_INCLUDE = 100 -- arquivos lidos ao todo: um que inclui a si mesmo travaria o Neovim

--- lê um arquivo de configuração do ssh, seguindo os Include
---@param s { hosts:table[], open:table<string,boolean>, read:integer }
---@param current table[] hosts do bloco em que o Include está
local function read_ssh_config(path, s, current)
  local real = uv.fs_realpath(path)
  local st = real and uv.fs_stat(real)
  if not st or st.type ~= "file" or s.open[real] or s.read >= MAX_INCLUDE then
    return
  end
  local f = io.open(real, "r")
  if not f then
    return
  end
  s.open[real], s.read = true, s.read + 1
  local hosts = s.hosts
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
    elseif key == "match" then
      current = {} -- o que vem abaixo não é do Host de cima
    elseif key == "include" then
      for _, file in ipairs(included_files(value)) do
        read_ssh_config(file, s, current)
      end
    elseif key == "hostname" or key == "user" or key == "port" then
      for _, h in ipairs(current) do
        local field = key == "hostname" and "host" or key
        h[field] = h[field] or value -- como no ssh: vale o primeiro
      end
    end
  end
  f:close()
  s.open[real] = nil
end

--- Hosts do ~/.ssh/config e dos arquivos que ele inclui (sem curingas)
local function ssh_config_hosts()
  local s = { hosts = {}, open = {}, read = 0 }
  read_ssh_config(vim.fn.expand("~/.ssh/config"), s, {})
  local out, seen = {}, {}
  for _, h in ipairs(s.hosts) do
    if not seen[h.name] then -- o mesmo Host em dois blocos: uma linha só
      seen[h.name] = h
      out[#out + 1] = h
    else
      for _, k in ipairs({ "host", "user", "port" }) do
        seen[h.name][k] = seen[h.name][k] or h[k]
      end
    end
  end
  for _, h in ipairs(out) do
    h.host = h.host or h.name
  end
  return out
end
M.ssh_config_hosts = ssh_config_hosts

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
--- domínio dentro de um endereço ("https://api.site.com/x", "db.site.com:5432")
--- → "api.site.com"; IP, localhost e nome sem ponto → nil
local function domain_of(text)
  if type(text) ~= "string" then
    return nil
  end
  local host = M.parse_host((text:gsub("[?#].*$", ""))):lower()
  if host:match("^[%w_-]+%.[%w_.-]*%a[%w-]*$") and not host:find("%.sslip%.io$") and not host:find("%.nip%.io$") then
    return host
  end
end

--- Cópia dos dados sem o que identifica os servidores: IPv4, IPv6, domínios
--- e e-mails (127.0.0.1, 0.0.0.0, ::1 e :: ficam). Cada domínio vira DOMINIO1,
--- DOMINIO2…: o mesmo domínio tem sempre o mesmo nome, então as referências
--- entre servidor, app e checagem continuam certas.
function M.sem_enderecos(data)
  data = vim.deepcopy(data)
  data.hidden = {} -- só nomes do seu ~/.ssh/config
  local domains, seen = {}, {}
  local function add(text)
    local d = domain_of(text)
    if d and not seen[d] then
      seen[d] = true
      domains[#domains + 1] = d
    end
  end
  for _, s in ipairs(data.servers) do
    add(s.host)
    add(s.name)
  end
  for _, d in ipairs(data.deploys) do
    add(type(d.publish) == "table" and d.publish.domain or nil)
  end
  for _, c in ipairs(data.checks) do
    add(c.target)
    add(c.name)
  end
  for _, t in ipairs(data.tunnels) do
    add(t.remote_host)
  end
  local label = {}
  for i, d in ipairs(domains) do
    label[d] = "DOMINIO" .. i
  end
  -- os mais longos primeiro: "api.site.com" antes de "site.com"
  table.sort(domains, function(a, b)
    return #a > #b
  end)
  local function clean(v)
    if type(v) == "table" then
      local out = {}
      for k, x in pairs(v) do
        out[k] = clean(x)
      end
      return out
    elseif type(v) ~= "string" then
      return v
    end
    v = v:gsub("[%w._%%+-]+@[%w-]+%.[%w.-]*%a", "EMAIL")
    for _, d in ipairs(domains) do
      -- sem diferenciar maiúsculas
      local pat = vim.pesc(d):gsub("%a", function(c)
        return ("[%s%s]"):format(c, c:upper())
      end)
      v = v:gsub(pat, label[d])
    end
    v = v:gsub("(%d+)%.(%d+)%.(%d+)%.(%d+)", function(...)
      local ip = table.concat({ ... }, ".")
      return (ip == "127.0.0.1" or ip == "0.0.0.0") and ip or "IP"
    end)
    v = v:gsub("%d+%-%d+%-%d+%-%d+%.sslip%.io", "IP.sslip.io")
    -- IPv6: "::" ou os 8 grupos, e nunca no meio de uma palavra ("std::cout")
    return (
      v:gsub("%f[%w:][%x:]+%f[^%w:]", function(ip)
        local _, colons = ip:gsub(":", "")
        if ip ~= "::1" and ip ~= "::" and (ip:find("::", 1, true) or colons == 7) then
          return "IP"
        end
      end)
    )
  end
  for _, st in ipairs(data.stacks) do
    st.email = st.email and "" or nil -- vazio = nenhum: "EMAIL" iria para o Caddy de quem importar
  end
  data = clean(data)
  for _, s in ipairs(data.servers) do
    -- nome de host também identifica; "IP" é o que o importar pede para preencher
    if s.host and s.host ~= "127.0.0.1" and s.host ~= "localhost" and s.host ~= "::1" then
      s.host = "IP"
    end
  end
  return data
end

--- Exporta servers.json para um arquivo (com ou sem os IPs)
function M.export()
  if M.load().erro then
    return notify("Nada exportado: " .. broken_msg(M.load().erro), vim.log.levels.ERROR)
  end
  vim.ui.select({
    { false, "Sem IPs, domínios e e-mail (modelo para compartilhar: nomes, usuários, deploys e checagens)" },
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
          data = M.sem_enderecos(data)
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
            choice[1] and " — contém IPs" or " — sem IPs, domínios e e-mail"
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
      local added, skipped, fill, domains = {}, 0, {}, {}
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
            if kind == "deploys" and type(x.publish) == "table" and (x.publish.domain or ""):find("^DOMINIO%d") then
              domains[#domains + 1] = x.name
            end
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
      if #domains > 0 then
        msg = msg
          .. "\nPreencha o domínio de: "
          .. table.concat(domains, ", ")
          .. " (<leader>kw → Mudar forma de publicar)"
      end
      notify(msg, (#fill > 0 or #domains > 0) and vim.log.levels.WARN or vim.log.levels.INFO)
    end
  )
end

return M
