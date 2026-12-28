------------------------------------------------------------------
-- Tela inicial (snacks.dashboard) em seções sem moldura: título + régua fina,
-- uma linha em branco entre seções.
--   painel 1: Projeto e Menu          painel 2: Recentes, Projetos e Máquina
-- Em janela estreita o snacks empilha o painel 2 embaixo do 1.
-- Regras do desenho: o que se usa para agir (menu, recentes) tem ícone e tecla;
-- o que é só leitura é "rótulo  valor" alinhado, rótulo apagado e valor normal;
-- amarelo só para o que pede atenção (pouca memória/disco/bateria, carga alta,
-- commits a receber). Detalhes ficam nos painéis próprios (:Servers etc.).
-- Cada linha é um item do dashboard com exatamente M.WIDTH colunas.
------------------------------------------------------------------
local M = {}

M.WIDTH = 56 -- largura de cada painel (os dois lado a lado cabem em 116 colunas)

local uv = vim.uv or vim.loop
local sw = vim.api.nvim_strwidth

local DAYS = { "domingo", "segunda", "terça", "quarta", "quinta", "sexta", "sábado" }
--- corta pelo começo ("…/pasta/projeto"): o fim do caminho é a parte útil
local function fit(s, width)
  if sw(s) <= width then
    return s
  end
  local n = vim.fn.strchars(s)
  for skip = 1, n do
    local cut = "…" .. vim.fn.strcharpart(s, skip)
    if sw(cut) <= width then
      return cut
    end
  end
  return ""
end

--- corta pelo fim ("mensagem do comm…"): o começo do texto é a parte útil
local function fit_end(s, width)
  if sw(s) <= width then
    return s
  end
  for keep = vim.fn.strchars(s) - 1, 0, -1 do
    local cut = vim.fn.strcharpart(s, 0, keep) .. "…"
    if sw(cut) <= width then
      return cut
    end
  end
  return ""
end

--- "há 5 min" / "há 3 dias" a partir de um horário unix
local function ago(ts)
  local s = math.max(0, os.time() - ts)
  local function n(v, one, many)
    v = math.floor(v)
    return ("há %d %s"):format(v, v == 1 and one or many)
  end
  if s < 60 then
    return "agora"
  elseif s < 3600 then
    return n(s / 60, "min", "min")
  elseif s < 86400 then
    return n(s / 3600, "hora", "horas")
  elseif s < 86400 * 7 then
    return n(s / 86400, "dia", "dias")
  elseif s < 86400 * 30 then
    return n(s / (86400 * 7), "semana", "semanas")
  elseif s < 86400 * 365 then
    return n(s / (86400 * 30), "mês", "meses")
  end
  return n(s / (86400 * 365), "ano", "anos")
end

--- "1,2 GB" / "850 MB" (vírgula decimal)
local function size(bytes)
  local gb = bytes / 1024 ^ 3
  if gb >= 10 then
    return ("%.0f GB"):format(gb)
  elseif gb >= 1 then
    return (("%.1f GB"):format(gb):gsub("%.", ","))
  end
  return ("%.0f MB"):format(bytes / 1024 ^ 2)
end

--- "2,0 de 3,7 GB livres" (a unidade só aparece uma vez quando é a mesma)
local function free_of(free, total)
  local f, t = size(free), size(total)
  if f:sub(-2) == t:sub(-2) then
    f = f:sub(1, -4)
  end
  return ("%s de %s livres"):format(f, t)
end

--- inicia um comando sem esperar (os do painel rodam todos em paralelo)
local function spawn(cmd)
  if vim.fn.executable(cmd[1]) ~= 1 then
    return nil
  end
  local ok, job = pcall(vim.system, cmd, { text = true })
  return ok and job or nil
end

--- saída do comando iniciado por spawn(); nil se falhou ou demorou demais
local function result(job)
  if not job then
    return nil
  end
  local ok, res = pcall(job.wait, job, 800)
  return ok and res.code == 0 and vim.trim(res.stdout or "") or nil
end

--- situação do repositório da pasta atual; nil fora de um repositório (ou sem git).
--- As três consultas rodam em paralelo; o remoto é o que o último fetch/pull
--- trouxe (nada de rede aqui, para a tela abrir na hora).
local function git(cwd)
  local function run(...)
    return spawn({ "git", "-C", cwd, ... })
  end
  local out = result
  local j_status = run("status", "--porcelain=v1", "--branch")
  local j_last = run("log", "-1", "--format=%h%x1f%ct%x1f%s")
  local j_up = run("log", "-1", "--format=%h%x1f%ct%x1f%s", "@{upstream}")
  local j_url = run("remote", "-v")
  local status, last, up, urls = out(j_status), out(j_last), out(j_up), out(j_url)
  if not status then
    return nil
  end

  local lines = vim.split(status, "\n", { plain = true })
  local head = table.remove(lines, 1) or ""
  local branch = head:match("^## No commits yet on (.+)$")
    or head:match("^## (.-)%.%.%.")
    or head:match("^## (.+)$")
    or "?"
  if branch:find("^HEAD %(") then
    branch = "sem ramo"
  end
  -- XY do porcelain: "??" = novo; X = preparado para o commit; Y = modificado
  local g = { branch = branch, changed = 0, new = 0, modified = 0, staged = 0 }
  for _, l in ipairs(lines) do
    if l ~= "" then
      g.changed = g.changed + 1
      local x, y = l:sub(1, 1), l:sub(2, 2)
      if x == "?" then
        g.new = g.new + 1
      else
        g.staged = g.staged + (x ~= " " and 1 or 0)
        g.modified = g.modified + (y ~= " " and 1 or 0)
      end
    end
  end

  local function commit(text)
    local hash, ts, subject = (text or ""):match("^(.-)\31(.-)\31(.*)$")
    return hash and { hash = hash, when = ago(tonumber(ts) or os.time()), subject = subject } or nil
  end
  g.commit = commit(last)

  local upstream = head:match("%.%.%.(%S+)")
  local at = upstream and commit(up)
  if at then
    g.remote = {
      name = upstream,
      commit = at,
      ahead = tonumber(head:match("ahead (%d+)")) or 0,
      behind = tonumber(head:match("behind (%d+)")) or 0,
    }
  end

  -- endereço do remoto do ramo (ou do primeiro que existir), sem usuário/senha
  local want = upstream and upstream:match("^[^/]+")
  for line in (urls or ""):gmatch("[^\n]+") do
    local name, url = line:match("^(%S+)%s+(%S+)")
    if name and (not g.url or name == want) then
      url = url:gsub("^%a[%w+.-]*://", ""):gsub("^[^@/]*@", ""):gsub(":", "/", 1):gsub("%.git$", "")
      g.url, g.url_name = url, name
      if name == want then
        break
      end
    end
  end
  return g
end

--- tipo de projeto pelos arquivos que marcam a pasta (até dois, ex.: "Node + Docker")
local MARKERS = {
  { "CMakeLists.txt", "CMake" },
  { "platformio.ini", "PlatformIO" },
  { "Cargo.toml", "Rust" },
  { "go.mod", "Go" },
  { "package.json", "Node" },
  { "pyproject.toml", "Python" },
  { "requirements.txt", "Python" },
  { "pom.xml", "Maven" },
  { "build.gradle", "Gradle" },
  { "build.gradle.kts", "Gradle" },
  { "composer.json", "PHP" },
  { "Gemfile", "Ruby" },
  { "lazy-lock.json", "Config Neovim" },
  { "Makefile", "Make" },
  { "index.html", "Site" },
  { "compose.yaml", "Docker" },
  { "compose.yml", "Docker" },
  { "docker-compose.yml", "Docker" },
  { "Dockerfile", "Docker" },
}

local function project(cwd)
  local found, seen = {}, {}
  for _, m in ipairs(MARKERS) do
    if #found < 2 and not seen[m[2]] and uv.fs_stat(cwd .. "/" .. m[1]) then
      seen[m[2]] = true
      found[#found + 1] = m[2]
    end
  end
  return #found > 0 and table.concat(found, " + ") or nil
end

--- IP da rede local e a interface dele (ignora loopback, docker e pontes)
local function local_ip()
  local ok, ifaces = pcall(uv.interface_addresses)
  if not ok or not ifaces then
    return nil
  end
  local names = vim.tbl_keys(ifaces)
  table.sort(names)
  for _, name in ipairs(names) do
    if not name:find("^docker") and not name:find("^br%-") and not name:find("^veth") and not name:find("^virbr") then
      for _, a in ipairs(ifaces[name]) do
        if a.family == "inet" and not a.internal then
          return a.ip, name
        end
      end
    end
  end
end

--- carga e estado da bateria; nil em máquina sem bateria
local function battery()
  local dir = vim.fn.glob("/sys/class/power_supply/BAT*", false, true)[1]
  if not dir then
    return nil
  end
  local function read(name)
    local f = io.open(dir .. "/" .. name, "r")
    if not f then
      return nil
    end
    local v = f:read("*l")
    f:close()
    return v
  end
  local pct = tonumber(read("capacity") or "")
  if not pct then
    return nil
  end
  local states = { Charging = "carregando", Discharging = "na bateria", Full = "cheia", ["Not charging"] = "na tomada" }
  return pct, states[read("status") or ""], read("status") == "Discharging"
end

--- memória disponível e total em bytes (Linux/Termux: /proc/meminfo)
local function memory()
  local f = io.open("/proc/meminfo", "r")
  if f then
    local txt = f:read("*a")
    f:close()
    local total, avail = txt:match("MemTotal:%s*(%d+)"), txt:match("MemAvailable:%s*(%d+)")
    if total and avail then
      return tonumber(avail) * 1024, tonumber(total) * 1024
    end
  end
  if uv.get_available_memory and uv.get_total_memory then
    return uv.get_available_memory(), uv.get_total_memory()
  end
end


------------------------------------------------------------------
-- Dados do painel (coletados uma vez e reaproveitados por alguns segundos:
-- trocar de estilo ou redimensionar a janela não roda git/docker de novo)
------------------------------------------------------------------
local cache, cache_at = nil, 0

local function collect()
  if cache and os.time() - cache_at < 10 then
    return cache
  end
  local cwd = uv.cwd() or vim.fn.getcwd()
  -- docker e ss começam antes do git: tudo roda junto
  local j_ports = spawn({ "ss", "-tulnpH" })
  local j_docker = spawn({ "docker", "ps", "--format", "{{.Names}}\t{{.Image}}\t{{.Ports}}" })
  local j_all = spawn({ "docker", "ps", "-aq" })
  local d = { dir = vim.fn.fnamemodify(cwd, ":~"), project = project(cwd) or "pasta comum", git = git(cwd) }

  local avail, total = memory()
  if avail and total and total > 0 then
    d.mem = { free = avail, total = total, low = avail / total < 0.15 }
  end
  local st = uv.fs_statfs(cwd)
  if st and st.blocks and st.blocks > 0 then
    local free, all = st.bavail * st.bsize, st.blocks * st.bsize
    d.disk = { free = free, total = all, low = free / all < 0.10 }
  end
  d.ip, d.iface = local_ip()
  local ss = result(j_ports)
  if ss then
    -- {port, exp = "local"|"rede"|"todas", proc} (mesmo parser do :Servers)
    d.ports = vim.tbl_filter(function(e)
      return e.proto == "tcp"
    end, require("custom.base.sistema_operacional").parse_ss(ss))
    table.sort(d.ports, function(a, b)
      return a.port < b.port
    end)
  end
  if vim.fn.executable("docker") == 1 then
    local running, all = result(j_docker), result(j_all)
    if running and all then
      d.docker = { running = {}, total = #vim.split(all, "\n", { plain = true, trimempty = true }) }
      for line in running:gmatch("[^\n]+") do
        local name, image, published = line:match("^([^\t]*)\t([^\t]*)\t?(.*)$")
        -- portas publicadas no PC: "0.0.0.0:8080->80/tcp, [::]:8080->80/tcp" → { "8080" }
        local host, seen = {}, {}
        for port in (published or ""):gmatch(":(%d+)%->") do
          if not seen[port] then
            seen[port] = true
            host[#host + 1] = port
          end
        end
        d.docker.running[#d.docker.running + 1] = { name = name or line, image = image or "", ports = host }
      end
    else
      d.docker = "parado"
    end
  end
  -- carga do sistema (só aparece quando passa do número de CPUs)
  d.cores = #(uv.cpu_info() or {})
  d.load = uv.loadavg()
  local pct, state, draining = battery()
  if pct then
    d.bat = { pct = pct, state = state, low = draining and pct < 20 }
  end
  local t = os.date("*t")
  d.date = ("%s, %02d/%02d/%d"):format(DAYS[t.wday], t.day, t.month, t.year)
  cache, cache_at = d, os.time()
  return d
end

------------------------------------------------------------------
-- Textos de cada informação: { texto, hl } (hl nil = cor normal)
------------------------------------------------------------------
local DIM, WARN = "SnacksDashboardFooter", "DiagnosticWarn"

local function plural(n, one, many)
  return n .. " " .. (n == 1 and one or many)
end

--- "main · 5 modificados · 2 novos · 1 preparado"
local function t_git(g)
  if not g then
    return "sem repositório", DIM
  elseif g.changed == 0 then
    return g.branch .. " · limpo"
  end
  local parts = { g.branch }
  if g.modified > 0 then
    parts[#parts + 1] = plural(g.modified, "modificado", "modificados")
  end
  if g.new > 0 then
    parts[#parts + 1] = plural(g.new, "novo", "novos")
  end
  if g.staged > 0 then
    parts[#parts + 1] = plural(g.staged, "preparado", "preparados")
  end
  return table.concat(parts, " · ")
end

local function t_bat(b)
  return b.pct .. "%" .. (b.state and " · " .. b.state or ""), b.low and WARN or nil
end

------------------------------------------------------------------
-- Montagem de linhas de largura fixa
------------------------------------------------------------------
local function width_of(chunks)
  local w = 0
  for _, c in ipairs(chunks) do
    w = w + sw(c[1])
  end
  return w
end

--- esquerda ...... direita, exatamente `width` colunas
local function spread(left, right, width)
  local out = vim.list_extend({}, left)
  out[#out + 1] = { (" "):rep(math.max(0, width - width_of(left) - width_of(right or {}))) }
  return vim.list_extend(out, right or {})
end

------------------------------------------------------------------
-- Seção: título + régua (e nota à direita), linhas "esquerda ... direita"
------------------------------------------------------------------
local RULE = "NonText"
local INNER = M.WIDTH

---@param pane number painel do dashboard em que a seção fica
local function card(title, note, pane)
  local C, rows = {}, {}
  local function push(chunks, extra)
    rows[#rows + 1] = vim.tbl_extend("force", { align = "center", pane = pane, text = chunks }, extra or {})
  end
  local l = { { title .. " ", hl = "SnacksDashboardTitle" } }
  local r = note and { { " " .. note, hl = DIM } } or {}
  local fill = { { ("─"):rep(M.WIDTH - width_of(l) - width_of(r)), hl = RULE } }
  push(vim.list_extend(vim.list_extend(l, fill), r))

  --- extra: campos do item (key e action tornam a linha selecionável)
  function C.row(left, right, extra)
    push(spread(left, right, INNER), extra)
  end

  --- fecha com uma linha em branco (da largura do painel, para não desalinhar o outro)
  function C.done()
    push({ { (" "):rep(M.WIDTH) } })
    return rows
  end

  return C
end

--- barra de uso: parte usada colorida, resto apagado
local function bar(free, total, low, cells)
  local used = math.max(0, math.min(cells, math.floor((1 - free / total) * cells + 0.5)))
  return { { ("━"):rep(used), hl = low and WARN or "SnacksDashboardDesc" }, { ("━"):rep(cells - used), hl = "NonText" } }
end

local function key_chunk(key)
  return { { key, hl = "SnacksDashboardKey" } }
end

------------------------------------------------------------------
-- Seções (cada uma devolve os itens de um cartão)
------------------------------------------------------------------

local LABEL = 9 -- largura da coluna de rótulos ("Memória  ")
local VALUE = INNER - LABEL -- o que sobra para o valor

--- rótulo apagado, pronto para receber o valor
local function label(name)
  return { { name .. (" "):rep(LABEL - sw(name)), hl = DIM } }
end

--- pedaços { texto, hl } em sequência, cortando no fim o que passar de `room`
local function clip(room, parts)
  local out = {}
  for _, p in ipairs(parts) do
    if room <= 0 then
      break
    end
    local text = fit_end(p[1], room)
    out[#out + 1] = { text, hl = p.hl or p[2] or "SnacksDashboardDesc" }
    room = room - sw(text)
  end
  return out
end

--- distribui entradas (listas de pedaços) em até `max` linhas de `room` colunas,
--- separadas por " · "; o que não coube vira "+N" no fim da última linha
local function pack(entries, room, max)
  local lines, cur, used = {}, {}, 0
  local SEP = " · "
  for i, e in ipairs(entries) do
    local w = width_of(e)
    local rest = #entries - i
    local reserve = (#lines + 1 == max and rest > 0) and sw(SEP .. "+" .. rest) or 0
    local need = (used > 0 and sw(SEP) or 0) + w
    if used + need + reserve > room and #lines + 1 == max then
      vim.list_extend(cur, { { (used > 0 and SEP or "") .. "+" .. (rest + 1), hl = DIM } })
      break
    elseif used + need > room and used > 0 then
      lines[#lines + 1] = cur
      cur, used = vim.list_extend({}, e), w
    else
      if used > 0 then
        cur[#cur + 1] = { SEP, hl = DIM }
      end
      vim.list_extend(cur, e)
      used = used + need
    end
  end
  if #cur > 0 then
    lines[#lines + 1] = cur
  end
  return lines
end

--- Projeto: onde estou (pasta e tipo), ramo, último commit e situação do remoto
function M.project()
  local d = collect()
  local c = card("Projeto", d.date, 1)
  local function row(name, parts)
    c.row(vim.list_extend(label(name), clip(VALUE, parts)))
  end
  local kind = " · " .. d.project
  c.row(vim.list_extend(label("Pasta"), { { fit(d.dir, VALUE - sw(kind)), hl = "SnacksDashboardKey" }, { kind, hl = DIM } }))
  row("Ramo", { { t_git(d.git) } })
  local g = d.git
  if g then
    if g.commit then
      row("Commit", { { g.commit.hash .. " · " .. g.commit.when .. " · " .. g.commit.subject } })
    else
      row("Commit", { { "nenhum ainda", DIM } })
    end
    local where = g.url and { " · " .. g.url, DIM } or { "" }
    local r = g.remote
    if not r then
      row("Remoto", { { "ramo ainda não enviado", DIM }, where })
    elseif r.ahead == 0 and r.behind == 0 then
      row("Remoto", { { "em dia" }, where })
    else
      -- a receber pede atenção (o seu ramo está atrás); a enviar é só informação
      local parts = {}
      if r.behind > 0 then
        parts[#parts + 1] = { r.behind .. " a receber", WARN }
      end
      if r.ahead > 0 then
        parts[#parts + 1] = { (#parts > 0 and " · " or "") .. r.ahead .. " a enviar" }
      end
      parts[#parts + 1] = { " · remoto em " .. r.commit.hash .. " " .. r.commit.when, DIM }
      row("Remoto", parts)
    end
  end
  return c.done()
end

--- Máquina: memória e disco (barra), rede, portas abertas à rede e Docker.
--- Bateria e carga só aparecem quando pedem atenção.
function M.machine()
  local d = collect()
  local c = card("Máquina", nil, 2)
  local function row(name, parts)
    c.row(vim.list_extend(label(name), clip(VALUE, parts)))
  end
  local function meter(name, v)
    local l = label(name)
    local pct = math.floor((1 - v.free / v.total) * 100 + 0.5)
    vim.list_extend(l, bar(v.free, v.total, v.low, 10))
    vim.list_extend(l, clip(VALUE - 10, { { ("  %d%% · %s"):format(pct, free_of(v.free, v.total)), v.low and WARN or nil } }))
    c.row(l)
  end
  if d.mem then
    meter("Memória", d.mem)
  end
  if d.disk then
    meter("Disco", d.disk)
  end
  if d.bat and (d.bat.state == "na bateria" or d.bat.low) then
    row("Bateria", { { t_bat(d.bat) } })
  end
  if d.cores > 0 and d.load and d.load > d.cores then
    row("Carga", { { ("%.2f"):format(d.load):gsub("%.", ",") .. " em " .. plural(d.cores, "CPU", "CPUs"), WARN } })
  end

  row("Rede", d.ip and { { d.ip }, { " · " .. d.iface, DIM } } or { { "sem rede", DIM } })

  if d.ports and #d.ports > 0 then
    -- só as que outros aparelhos alcançam entram na lista; o resto é só a contagem
    local entries = {}
    for _, e in ipairs(d.ports) do
      if e.exp ~= "local" then
        entries[#entries + 1] = { { tostring(e.port) .. (e.proc and " " .. e.proc or ""), hl = "SnacksDashboardDesc" } }
      end
    end
    if #entries == 0 then
      row("Portas", { { #d.ports .. " escutando", nil }, { " · nenhuma aberta à rede", DIM } })
    else
      local head = { { plural(#entries, "aberta à rede", "abertas à rede") .. ": ", hl = DIM } }
      local list = pack(entries, VALUE - width_of(head), 1)[1] or {}
      c.row(vim.list_extend(vim.list_extend(label("Portas"), head), list))
    end
  end

  if d.docker == "parado" then
    row("Docker", { { "serviço parado", DIM } })
  elseif d.docker then
    local n, stopped = #d.docker.running, d.docker.total - #d.docker.running
    if n == 0 then
      row("Docker", { { "nenhum rodando", DIM }, { stopped > 0 and " · " .. plural(stopped, "parado", "parados") or "", DIM } })
    else
      local head = { { n .. " rodando: ", hl = DIM } }
      local entries = {}
      for _, ct in ipairs(d.docker.running) do
        local published = #ct.ports > 0 and " :" .. table.concat(ct.ports, " :") or ""
        entries[#entries + 1] = { { ct.name .. published, hl = "SnacksDashboardDesc" } }
      end
      local list = pack(entries, VALUE - width_of(head), 1)[1] or {}
      c.row(vim.list_extend(vim.list_extend(label("Docker"), head), list))
    end
  end
  return c.done()
end

--- Menu: uma linha por atalho (ícone, descrição e a tecla à direita)
function M.menu()
  local c = card("Menu", nil, 1)
  for _, k in ipairs(M.keys()) do
    local left = { { k.icon .. " ", hl = "SnacksDashboardIcon" }, { k.desc, hl = "SnacksDashboardDesc" } }
    c.row(left, key_chunk(k.key), { key = k.key, action = k.action })
  end
  return c.done()
end

--- linha de arquivo/pasta: ícone, caminho (cortado pelo começo) e a tecla
local function path_row(c, path, kind, key, action)
  local icon = Snacks.dashboard.icon(path, kind)
  local left = { { vim.trim(icon[1]) .. "  ", hl = icon.hl } }
  local text = fit(vim.fn.fnamemodify(path, ":~"), INNER - width_of(left) - 3)
  local dir, name = text:match("^(.*/)([^/]*)$")
  if dir and name ~= "" then
    vim.list_extend(left, { { dir, hl = "SnacksDashboardDir" }, { name, hl = "SnacksDashboardFile" } })
  else
    left[#left + 1] = { text, hl = "SnacksDashboardFile" }
  end
  c.row(left, key_chunk(key), { key = key, action = action })
end

local RECENT, PROJECTS = 5, 4

local function recent_items()
  return Snacks.dashboard.sections.recent_files({ limit = RECENT })()
end

--- Recentes: teclas 1, 2, 3...
function M.recent()
  local items = recent_items()
  if #items == 0 then
    return {}
  end
  local c = card("Recentes", nil, 2)
  for i, it in ipairs(items) do
    path_row(c, it.file, "file", tostring(i), it.action)
  end
  return c.done()
end

--- Projetos: as teclas continuam a contagem de Recentes
function M.projects()
  local items = Snacks.dashboard.sections.projects({ limit = PROJECTS })
  if #items == 0 then
    return {}
  end
  local first = #recent_items()
  local c = card("Projetos", nil, 2)
  for i, it in ipairs(items) do
    path_row(c, it.file, "directory", tostring((first + i) % 10), it.action)
  end
  return c.done()
end

--- rodapé: "⚡ Neovim carregou 4/52 plugins em 140ms" (versão em PT do section "startup")
function M.startup()
  local D = Snacks.dashboard
  D.lazy_stats = D.lazy_stats and D.lazy_stats.startuptime > 0 and D.lazy_stats or require("lazy.stats").stats()
  return {
    align = "center",
    text = {
      { "⚡ Neovim carregou ", hl = "footer" },
      { D.lazy_stats.loaded .. "/" .. D.lazy_stats.count, hl = "special" },
      { " plugins em ", hl = "footer" },
      { ("%.0fms"):format(D.lazy_stats.startuptime), hl = "special" },
    },
  }
end

function M.keys()
  local pick = function(src, opts)
    return function()
      Snacks.dashboard.pick(src, opts)
    end
  end
  return {
    { icon = "󰈞 ", key = "f", desc = "Buscar arquivo", action = pick("files") },
    { icon = "󰝒 ", key = "n", desc = "Novo arquivo", action = ":ene | startinsert" },
    {
      icon = "󰈙 ",
      key = "t",
      desc = "Novo de template",
      action = function()
        require("custom.projetos.templates").new()
      end,
    },
    { icon = "󱎸 ", key = "g", desc = "Buscar texto", action = pick("live_grep") },
    { icon = "󰋚 ", key = "r", desc = "Recentes", action = pick("oldfiles") },
    {
      icon = "󰉋 ",
      key = "p",
      desc = "Projetos",
      action = function()
        Snacks.picker.projects()
      end,
    },
    { icon = "󰒍 ", key = "s", desc = "Servidores e rede", action = ":Servers" },
    { icon = "󰗠 ", key = "d", desc = "DevCheck (dependências)", action = ":DevCheck" },
    { icon = "󰋗 ", key = "h", desc = "Guias (como fazer)", action = ":Guias" },
    { icon = "󰒓 ", key = "c", desc = "Configuração", action = pick("files", { cwd = vim.fn.stdpath("config") }) },
    { icon = "󰏗 ", key = "x", desc = "Extras do LazyVim", action = ":LazyExtras" },
    { icon = "󰒲 ", key = "l", desc = "Lazy (plugins)", action = ":Lazy" },
    { icon = "󰗼 ", key = "q", desc = "Sair", action = ":qa" },
  }
end

return M
