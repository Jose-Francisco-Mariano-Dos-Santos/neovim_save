------------------------------------------------------------------
-- ESPAÇO (:Espaco): quanto cada parte do ambiente ocupa no disco, com
-- remoção item a item. Nada é apagado sem confirmar.
--
--   Mason   LSPs, linters, formatadores e depuradores (d remove, u atualiza)
--   Caches  pastas que as ferramentas baixam de novo quando precisam
--   Docker  imagens, volumes e cache de build
--
-- M.collect(cb) junta os tamanhos (du e docker, em segundo plano);
-- M.lines(data) monta a tela (função pura, testada em tests/espaco.lua).
------------------------------------------------------------------
local M = {}
local uv = vim.uv
local O = require("custom.base.sistema_operacional")
local notify = require("custom.base.avisos_e_perguntas").notifier("Espaço")

local KB, MB, GB = 1024, 1024 ^ 2, 1024 ^ 3

--- 1536 → "1,5 KB" (vírgula decimal; uma casa só a partir de GB e abaixo de 10)
function M.human(bytes)
  if not bytes then
    return "?"
  end
  local unit, n = "B", bytes
  if bytes >= GB then
    unit, n = "GB", bytes / GB
  elseif bytes >= MB then
    unit, n = "MB", bytes / MB
  elseif bytes >= KB then
    unit, n = "KB", bytes / KB
  end
  local text = (unit == "GB" and n < 100) and ("%.1f"):format(n) or ("%d"):format(math.floor(n + 0.5))
  return (text:gsub("%.", ",")) .. " " .. unit
end

--- tamanho como o Docker escreve ("3.81GB", "94.4MB", "2.405MB", "0B") → bytes
function M.parse_size(text)
  local n, unit = tostring(text or ""):match("^([%d%.]+)%s*([kKMGT]?)i?B")
  if not n then
    return nil
  end
  local mult = ({ [""] = 1, k = 1000, K = 1000, M = 1000 ^ 2, G = 1000 ^ 3, T = 1000 ^ 4 })[unit]
  return math.floor(tonumber(n) * mult)
end

---------------------------------------------------------------
-- O que é medido
---------------------------------------------------------------
local home = vim.fs.normalize(uv.os_homedir() or "~")

--- Pastas que as ferramentas recriam sozinhas. `clean` = comando próprio da
--- ferramenta (quando apagar a pasta à mão não basta ou não é o certo).
--- `keep` = o que há nela e NÃO volta sozinho: não é medido nem apagado.
M.caches = {
  { name = "npm", path = home .. "/.npm", why = "pacotes já baixados pelo npm" },
  { name = "pnpm", path = home .. "/.local/share/pnpm/store", why = "pacotes já baixados pelo pnpm" },
  { name = "yarn", path = home .. "/.cache/yarn", why = "pacotes já baixados pelo yarn" },
  { name = "pip", path = home .. "/.cache/pip", why = "pacotes já baixados pelo pip" },
  { name = "uv", path = home .. "/.cache/uv", why = "pacotes já baixados pelo uv" },
  {
    name = "Go (módulos)",
    path = home .. "/go/pkg/mod",
    why = "módulos Go já baixados",
    clean = { "go", "clean", "-modcache" }, -- os arquivos são somente leitura: só o go apaga direito
  },
  { name = "Go (compilação)", path = home .. "/.cache/go-build", why = "objetos já compilados pelo go" },
  { name = "Cargo", path = home .. "/.cargo/registry", why = "crates já baixados" },
  {
    name = "Maven",
    path = home .. "/.m2/repository",
    why = "dependências Java já baixadas e o que você pôs com mvn install",
  },
  { name = "Gradle", path = home .. "/.gradle/caches", why = "dependências e builds do Gradle" },
  {
    name = "PlatformIO",
    path = home .. "/.platformio/packages", -- só isto: ao lado pode estar o próprio PlatformIO (penv)
    why = "compiladores das placas (baixa de novo ao compilar)",
  },
  -- ~/.julia inteiro não: tem a própria Julia (juliaup) e pacotes que você edita (dev)
  { name = "Julia (pacotes)", path = home .. "/.julia/packages", why = "baixe de novo com Pkg.instantiate()" },
  { name = "Julia (binários)", path = home .. "/.julia/artifacts", why = "baixe de novo com Pkg.instantiate()" },
  { name = "Julia (compilação)", path = home .. "/.julia/compiled", why = "a Julia compila de novo sozinha" },
  {
    name = "Neovim (cache)",
    path = vim.fn.stdpath("cache"),
    why = "cache do editor e dos plugins",
    keep = { "reverso", "dap-chrome" }, -- os dois itens abaixo
  },
  -- feitos por você: com linha própria, para ninguém apagar achando que é cache
  {
    name = "Análises",
    path = vim.fn.stdpath("cache") .. "/reverso",
    why = "do <leader>B: SEUS core dumps, memória e Ghidra. Não voltam",
  },
  {
    name = "Chrome (debug)",
    path = vim.fn.stdpath("cache") .. "/dap-chrome",
    why = "perfil do Chrome de depuração, com os logins feitos nele",
  },
}

--- o que medir e apagar de um cache: a pasta inteira ou, com `keep`, só o resto dela
---@return string[]
function M.cache_paths(c)
  if not c.keep then
    return { vim.fs.normalize(c.path) }
  end
  local out = {}
  if uv.fs_stat(c.path) then
    for name in vim.fs.dir(c.path) do
      if not vim.tbl_contains(c.keep, name) then
        out[#out + 1] = vim.fs.normalize(c.path .. "/" .. name)
      end
    end
  end
  return out
end

--- apaga o cache → true | false (sobrou alguma coisa)
function M.delete_cache(c)
  local ok = true
  for _, p in ipairs(M.cache_paths(c)) do
    ok = vim.fn.delete(p, "rf") == 0 and ok
  end
  return ok
end

--- tamanho em bytes de várias pastas de uma vez → cb({ [caminho] = bytes })
function M.sizes(paths, cb)
  paths = vim.tbl_filter(function(p)
    return uv.fs_stat(p) ~= nil
  end, paths)
  if #paths == 0 then
    return cb({})
  end
  local cmd
  if O.is_win then
    local list = table.concat(
      vim.tbl_map(function(p)
        return "'" .. p:gsub("'", "''") .. "'"
      end, paths),
      ","
    )
    cmd = {
      "powershell",
      "-NoProfile",
      "-Command",
      list
        .. ' | ForEach-Object { $s = (Get-ChildItem -LiteralPath $_ -Recurse -Force -File -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum; "$([math]::Floor($s / 1024))`t$_" }',
    }
  else
    cmd = vim.list_extend({ "du", "-sk" }, paths)
  end
  vim.system(
    cmd,
    { text = true },
    vim.schedule_wrap(function(res)
      local out = {}
      for kb, path in (res.stdout or ""):gmatch("(%d+)\t([^\r\n]+)") do
        out[vim.fs.normalize(path)] = tonumber(kb) * 1024
      end
      cb(out)
    end)
  )
end

--- pacotes do Mason que voltam sozinhos (pedidos pela config/extras do LazyVim)
function M.mason_wanted()
  local wanted = {}
  pcall(function()
    local Plugin = require("lazy.core.plugin")
    local plugins = require("lazy.core.config").spec.plugins
    for _, name in ipairs({ "mason.nvim", "mason-nvim-dap.nvim" }) do
      local opts = plugins[name] and Plugin.values(plugins[name], "opts", false) or {}
      for _, pkg in ipairs(type(opts.ensure_installed) == "table" and opts.ensure_installed or {}) do
        wanted[pkg] = true
      end
    end
    -- servidores LSP configurados: o mason-lspconfig instala o pacote de cada um
    local lsp = plugins["nvim-lspconfig"] and Plugin.values(plugins["nvim-lspconfig"], "opts", false) or {}
    local map = require("mason-lspconfig").get_mappings().lspconfig_to_package or {}
    for server, conf in pairs(lsp.servers or {}) do
      if conf ~= false and map[server] and not (type(conf) == "table" and conf.mason == false) then
        wanted[map[server]] = true
      end
    end
  end)
  -- os que só são instalados ao abrir um arquivo da linguagem também voltam
  pcall(function()
    local F = require("custom.codigo.ferramentas_de_linguagem")
    for _, lang in ipairs(F.enabled()) do
      for _, pkg in ipairs(F.plan(lang).pacotes) do
        wanted[pkg] = true
      end
    end
  end)
  return wanted
end

local function docker(args, cb)
  if not O.has("docker") then
    return cb(nil)
  end
  vim.system(
    vim.list_extend({ "docker" }, args),
    { text = true },
    vim.schedule_wrap(function(res)
      cb(res.code == 0 and (res.stdout or "") or nil)
    end)
  )
end

--- Junta tudo → cb(data). Cada parte roda em paralelo; o que falhar vem vazio.
function M.collect(cb)
  local data = { mason = {}, caches = {}, images = {}, volumes = {}, docker = false }
  local pending = 0
  local function start()
    pending = pending + 1
  end
  local function done()
    pending = pending - 1
    if pending == 0 then
      local st = uv.fs_statfs(home)
      data.free = st and st.bavail * st.bsize or nil
      cb(data)
    end
  end

  start() -- guarda: só fecha depois que todas as partes foram disparadas

  local mason_dir = vim.fn.stdpath("data") .. "/mason/packages"
  local pkgs = {}
  for name, t in vim.fs.dir(mason_dir) do
    if t == "directory" then
      pkgs[#pkgs + 1] = vim.fs.normalize(mason_dir .. "/" .. name)
    end
  end
  local wanted = M.mason_wanted()
  start()
  M.sizes(pkgs, function(sz)
    for _, p in ipairs(pkgs) do
      local name = vim.fs.basename(p)
      data.mason[#data.mason + 1] = { kind = "mason", name = name, size = sz[p] or 0, auto = wanted[name] == true }
    end
    done()
  end)

  start()
  local cache_dirs = {}
  for _, c in ipairs(M.caches) do
    vim.list_extend(cache_dirs, M.cache_paths(c))
  end
  M.sizes(cache_dirs, function(sz)
    for _, c in ipairs(M.caches) do
      local size = 0
      for _, p in ipairs(M.cache_paths(c)) do
        size = size + (sz[p] or 0)
      end
      if size > MB then
        data.caches[#data.caches + 1] =
          { kind = "cache", name = c.name, size = size, path = c.path, why = c.why, clean = c.clean, keep = c.keep }
      end
    end
    done()
  end)

  start()
  docker({ "ps", "-a", "--format", "{{.Image}}" }, function(ps)
    local used = {}
    for image in (ps or ""):gmatch("[^\r\n]+") do
      used[image] = true
      used[image:find(":", 1, true) and image or (image .. ":latest")] = true
    end
    docker({ "images", "--format", "{{.ID}}\t{{.Repository}}:{{.Tag}}\t{{.Size}}" }, function(out)
      data.docker = out ~= nil
      for id, name, size in (out or ""):gmatch("(%S+)\t(%S+)\t([^\n]+)") do
        data.images[#data.images + 1] = {
          kind = "image",
          id = id,
          name = name,
          size = M.parse_size(size) or 0,
          used = used[name] == true or used[id] == true,
        }
      end
      done()
    end)
  end)

  start()
  docker({ "system", "df", "-v", "--format", "{{json .}}" }, function(out)
    local ok, df = pcall(vim.json.decode, out or "")
    if ok and type(df) == "table" then
      for _, v in ipairs(df.Volumes or {}) do
        data.volumes[#data.volumes + 1] = {
          kind = "volume",
          name = v.Name,
          size = M.parse_size(v.Size) or 0,
          used = tonumber(v.Links) ~= nil and tonumber(v.Links) > 0,
        }
      end
      local build = 0
      for _, b in ipairs(df.BuildCache or {}) do
        if b.InUse ~= "true" and b.InUse ~= true then
          build = build + (M.parse_size(b.Size) or 0)
        end
      end
      data.build_cache = build
    end
    done()
  end)

  done()
end

---------------------------------------------------------------
-- Tela
---------------------------------------------------------------
local function by_size(list)
  table.sort(list, function(a, b)
    if a.size ~= b.size then
      return a.size > b.size
    end
    return a.name < b.name
  end)
  return list
end

local function total(list)
  local n = 0
  for _, x in ipairs(list) do
    n = n + x.size
  end
  return n
end

--- nome que cabe na coluna (volumes anônimos são 64 letras de hash)
local function short(name, max)
  if vim.fn.strdisplaywidth(name) <= max then
    return name
  end
  return vim.fn.strcharpart(name, 0, max - 1) .. "…"
end

--- data → linhas, item de cada linha, destaques
function M.lines(data)
  local lines, items, hl = {}, {}, {}
  local function add(text, item, group)
    lines[#lines + 1] = text
    items[#lines] = item
    if group then
      hl[#hl + 1] = { #lines - 1, group }
    end
  end
  local function section(title, list, hint)
    add("")
    add(("  %s · %s"):format(title, M.human(total(list))), nil, "Title")
    if hint then
      add("  " .. hint, nil, "Comment")
    end
  end
  -- com explicação ao lado, o nome ocupa uma coluna curta; sem ela, a linha inteira
  local function row(x, mark, note)
    local name = note and ("%-16s %s"):format(short(x.name, 16), note) or short(x.name, 80)
    add(("  %9s  %s %s"):format(M.human(x.size), mark, name), x, x.used and "Comment" or nil)
  end

  add(
    ("  Livre no disco: %s. Cursor na linha: d remove (pergunta antes), u atualiza."):format(M.human(data.free)),
    nil,
    "Comment"
  )

  section(
    "Ferramentas do Neovim (Mason)",
    data.mason,
    "↻ = um extra do LazyVim pede: volta sozinho até você desligar o extra em :LazyExtras"
  )
  for _, x in ipairs(by_size(data.mason)) do
    row(x, x.auto and "↻" or " ")
  end
  if #data.mason == 0 then
    add("    (nenhum pacote instalado)", nil, "Comment")
  end

  section("Caches", data.caches, "as ferramentas baixam de novo quando precisarem (o próximo build demora mais)")
  for _, x in ipairs(by_size(data.caches)) do
    row(x, " ", x.why)
  end
  if #data.caches == 0 then
    add("    (nada acima de 1 MB)", nil, "Comment")
  end

  if data.docker then
    section("Docker: imagens", data.images, "● = em uso por um container (pare o container antes)")
    for _, x in ipairs(by_size(data.images)) do
      row(x, x.used and "●" or " ")
    end
    if (data.build_cache or 0) > 0 then
      add("")
      add("  Docker: cache de build", nil, "Title")
      row({ kind = "build", name = "camadas de builds antigos", size = data.build_cache }, " ")
    end
    if #data.volumes > 0 then
      section("Docker: volumes", data.volumes, "volume guarda DADOS (bancos, uploads): apagar não tem volta")
      for _, x in ipairs(by_size(data.volumes)) do
        row(x, x.used and "●" or " ")
      end
    end
  else
    add("")
    add("  Docker: não instalado ou sem permissão para este usuário", nil, "Comment")
  end
  return lines, items, hl
end

---------------------------------------------------------------
-- Ações
---------------------------------------------------------------
local function run(cmd, what, after)
  notify(what .. "...")
  vim.system(
    cmd,
    { text = true },
    vim.schedule_wrap(function(res)
      if res.code == 0 then
        notify(what .. ": pronto")
      else
        notify(what .. " falhou:\n" .. vim.trim((res.stderr or "") .. (res.stdout or "")), vim.log.levels.ERROR)
      end
      after()
    end)
  )
end

local function sure(question)
  return vim.fn.confirm(question, "&Sim\n&Não", 2) == 1
end

--- pergunta e comando de remoção de cada tipo de item (nil = não se remove daqui)
function M.removal(x)
  local size = M.human(x.size)
  if x.kind == "mason" then
    return ("Remover %s (%s)?%s"):format(
      x.name,
      size,
      x.auto and "\nUm extra do LazyVim pede este pacote: ele volta na próxima vez que abrir o Neovim." or ""
    ),
      "mason"
  elseif x.kind == "cache" then
    return ("Apagar o cache %s (%s)?\n%s\n%s"):format(x.name, size, x.path, x.why),
      x.clean and O.has(x.clean[1]) and x.clean or "delete"
  elseif x.kind == "image" then
    if x.used then
      return nil, nil, "Esta imagem está em uso por um container: pare e remova o container antes (docker ps -a)"
    end
    return ("Remover a imagem %s (%s)?\nO Docker baixa de novo quando um projeto precisar."):format(x.name, size),
      { "docker", "rmi", x.name:find("<none>", 1, true) and x.id or x.name }
  elseif x.kind == "build" then
    return ("Apagar o cache de build do Docker (%s)?\nO próximo build de cada imagem recomeça do zero."):format(size),
      { "docker", "builder", "prune", "-af" }
  elseif x.kind == "volume" then
    if x.used then
      return nil, nil, "Este volume está em uso por um container: pare e remova o container antes"
    end
    return ("APAGAR o volume %s (%s)?\nVolume guarda dados (bancos, arquivos enviados). Não tem como desfazer."):format(
      x.name,
      size
    ),
      { "docker", "volume", "rm", x.name }
  end
end

local function remove(x, view)
  if not x then
    return
  end
  local question, how, blocked = M.removal(x)
  if blocked then
    return notify(blocked, vim.log.levels.WARN)
  end
  if not question or not sure(question) then
    return
  end
  if how == "mason" then
    local ok, err = pcall(function()
      require("mason-registry").get_package(x.name):uninstall()
    end)
    notify(ok and (x.name .. " removido") or ("Não consegui remover " .. x.name .. ": " .. tostring(err)))
    return vim.defer_fn(view.refresh, 500)
  elseif how == "delete" then
    notify("Apagando " .. x.path .. "...")
    local failed = not M.delete_cache(x)
    notify(
      failed and ("Não consegui apagar tudo em " .. x.path) or ("Cache " .. x.name .. " apagado"),
      failed and vim.log.levels.ERROR or nil
    )
    return view.refresh()
  end
  run(how, "Removendo " .. x.name, view.refresh)
end

local function update(x, view)
  if not x then
    return
  end
  if x.kind == "mason" then
    vim.cmd("MasonInstall " .. x.name) -- instala a versão mais nova por cima
  elseif x.kind == "image" and not x.name:find("<none>", 1, true) then
    run({ "docker", "pull", x.name }, "Atualizando " .. x.name, view.refresh)
  else
    notify("Este item não tem atualização: só remoção (d)")
  end
end

function M.open()
  require("custom.base.janela_de_lista").view({
    title = "Espaço em disco",
    width = 100,
    render = function(set)
      M.collect(function(data)
        set(M.lines(data))
      end)
    end,
    keys = {
      { "d", remove, "remover" },
      { "u", update, "atualizar" },
      {
        "m",
        function(_, v)
          v.close()
          vim.cmd("Mason")
        end,
        "Mason (instalar)",
      },
      {
        "D",
        function(_, v)
          v.close()
          vim.cmd("DevCheck")
        end,
        "DevCheck",
      },
    },
  })
end

return M
