------------------------------------------------------------------
-- Coleção de requisições HTTP por projeto (arquivos .http do kulala)
--
-- Pasta: <raiz do projeto>/http/*.http
--   <leader>Ro  abre/cria um arquivo da coleção
--   <leader>Ra  lê as rotas do código e gera/atualiza http/api.http
--               (só acrescenta rotas novas; o que você editou fica)
--
-- Rotas reconhecidas:
--   Spring   @GetMapping/@PostMapping/... (+ @RequestMapping da classe)
--   NestJS   @Get/@Post/... (+ @Controller('base'))
--   Express/Fastify/Hono  app.get('/x'), router.post('/x'), ...
--   Laravel  Route::get(...) e Route::apiResource(...) em routes/*.php
--   Go       HandleFunc("GET /x"), gin/echo r.GET("/x"), chi r.Get("/x")
-- No kulala: <CR> ou <leader>Rs envia a requisição sob o cursor.
------------------------------------------------------------------
local M = {}

local root_markers =
  { "pom.xml", "build.gradle", "build.gradle.kts", "artisan", "go.mod", "package.json", "composer.json", ".git" }
local skip_dirs = {
  node_modules = true,
  vendor = true,
  target = true,
  build = true,
  dist = true,
  [".git"] = true,
  [".next"] = true,
  bin = true,
  obj = true,
  storage = true,
}
local exts = { java = "java", kt = "java", js = "js", ts = "js", mjs = "js", cjs = "js", php = "php", go = "go" }
local methods = { get = "GET", post = "POST", put = "PUT", patch = "PATCH", delete = "DELETE", del = "DELETE" }

function M.root()
  return vim.fs.root(0, root_markers) or vim.fn.getcwd()
end

--- raiz utilizável → root | nil (avisa): a home inteira seria varrida (lento) e
--- ganharia uma pasta ~/http
local function project_root()
  local root = M.root()
  if vim.fs.normalize(root) == vim.fs.normalize(vim.fn.expand("~")) then
    vim.notify(
      "Nenhum projeto aberto (a pasta seria a sua home inteira): abra um arquivo do projeto e tente de novo",
      vim.log.levels.WARN,
      { title = "Requisições" }
    )
    return nil
  end
  return root
end

local function read(path)
  local f = io.open(path, "r")
  if not f then
    return ""
  end
  local s = f:read("*a")
  f:close()
  return s
end

local function join(base, path)
  base = (base or ""):gsub("/+$", "")
  path = (path or ""):gsub("^/*", "/")
  local full = ("/" .. base .. path):gsub("//+", "/")
  return full == "" and "/" or (full ~= "/" and full:gsub("/$", "") or full)
end

--- arquivos de código do projeto (sem node_modules, vendor, build...)
local function source_files(root)
  local files = {}
  local function walk(dir, depth)
    if depth > 8 then
      return
    end
    for name, t in vim.fs.dir(dir) do
      local path = dir .. "/" .. name
      if t == "directory" and not skip_dirs[name] and not name:match("^%.") then
        walk(path, depth + 1)
      elseif t == "file" then
        local lang = exts[name:match("%.(%w+)$") or ""]
        if lang and not name:match("%.d%.ts$") and not name:match("%.test%.") and not name:match("%.spec%.") then
          files[#files + 1] = { path = path, lang = lang }
        end
      end
    end
  end
  walk(root, 0)
  return files
end

---@alias Route {method:string, path:string, file:string, line:integer}

local function line_of(text, pos)
  local _, n = text:sub(1, pos):gsub("\n", "")
  return n + 1
end

local parsers = {}

--- caminho nos argumentos de um @...Mapping: value/path = "/x", ou o primeiro texto solto
--- (produces = "application/json" não é caminho)
local function spring_path(args)
  return args:match('%f[%w]value%s*=%s*{?%s*"([^"]*)"')
    or args:match('%f[%w]path%s*=%s*{?%s*"([^"]*)"')
    or args:match('^%(%s*{?%s*"([^"]*)"')
    or ""
end

function parsers.java(text, add)
  -- prefixo da classe: @RequestMapping("/base") antes de "class"
  local class_pos = ("\n" .. text):find("\n[%l \t]*%f[%w]class%s+%u") or text:find("%f[%w]class%s") or #text
  local base = spring_path(text:sub(1, class_pos):match("@RequestMapping%s*(%b())") or "")
  for pos, verb, args in text:gmatch("()@(%a+)Mapping%s*(%b())") do
    local method = methods[verb:lower()]
    if method then
      add(method, join(base, spring_path(args)), pos)
    end
  end
  -- @RequestMapping(value = "/x", method = RequestMethod.POST) num método (sem method: aceita todos)
  for pos, args in text:gmatch("()@RequestMapping%s*(%b())") do
    if pos > class_pos then
      local path, any = join(base, spring_path(args)), false
      local list = args:match("%f[%w]method%s*=%s*(%b{})") or args:match("%f[%w]method%s*=%s*([%w_.]+)") or ""
      for verb in list:gmatch("%f[%u](%u+)%f[^%u]") do
        if methods[verb:lower()] then
          any = true
          add(verb, path, pos)
        end
      end
      if not any and list == "" then
        add("GET", path, pos)
      end
    end
  end
  for pos, verb in text:gmatch("()@(%a+)Mapping%f[^%w(]") do
    if methods[verb:lower()] then
      add(methods[verb:lower()], join(base, ""), pos)
    end
  end
end

function parsers.js(text, add)
  -- NestJS
  local base = text:match("@Controller%s*%(%s*['\"`]([^'\"`]*)['\"`]")
  if base or text:find("@Controller%s*%(") then
    for pos, verb, args in text:gmatch("()@(%a+)%s*(%b())") do
      local method = methods[verb:lower()]
      if method and verb:match("^%u") then
        add(method, join(base or "", args:match("['\"`]([^'\"`]*)['\"`]") or ""), pos)
      end
    end
    return
  end
  -- Express / Fastify / Hono / Koa-router (só objetos com cara de servidor,
  -- para não confundir com chamadas de cliente como axios.get('/x'))
  local function server_call(pos, obj, verb, path)
    local method = methods[verb]
    local server = obj == "app"
      or obj == "server"
      or obj == "fastify"
      or obj == "instance"
      or obj == "r"
      or obj:lower():find("route")
    if method and server then
      add(method, path, pos, obj)
    end
  end
  for pos, obj, verb, path in text:gmatch("()([%w_]+)%.(%a+)%s*%(%s*['\"`](/[^'\"`]*)['\"`]") do
    server_call(pos, obj, verb, path)
  end
  -- com tipo genérico: app.post<{ Body: X }>('/x', ...)
  for pos, obj, verb, path in text:gmatch("()([%w_]+)%.(%a+)%s*%b<>%s*%(%s*['\"`](/[^'\"`]*)['\"`]") do
    server_call(pos, obj, verb, path)
  end
  -- fastify.route({ method: 'GET', url: '/x' })
  for pos, body in text:gmatch("()%.route%s*%(%s*(%b{})") do
    local m, url = body:match("method%s*:%s*['\"](%a+)['\"]"), body:match("url%s*:%s*['\"]([^'\"]+)['\"]")
    if m and url then
      add(m:upper(), url, pos, text:sub(1, pos - 1):match("([%w_]+)$"))
    end
  end
end

--- Express/Hono/Fastify: onde cada roteador é montado (app.use('/api', rotas),
--- app.route('/api', rotas), register(rotas, { prefix: '/api' })), seguindo o import
--- até o arquivo dele. → prefixos(arquivo, objeto): {"/api", …} ({""} = nenhum)
local function js_mounts(texts)
  local mounts = {} ---@type {file:string, obj:string, prefix:string, to:string, to_obj?:string}[]
  local function resolve(from, spec)
    if not spec:match("^%.") then
      return nil -- pacote do npm
    end
    local base = vim.fs.normalize(vim.fs.dirname(from) .. "/" .. spec)
    local stem = base:gsub("%.[mc]?[jt]s$", "")
    for _, p in ipairs({ base, stem }) do
      for _, ext in ipairs({ "", ".js", ".ts", ".mjs", ".cjs", "/index.js", "/index.ts" }) do
        if texts[p .. ext] then
          return p .. ext
        end
      end
    end
  end
  for file, text in pairs(texts) do
    local from = {} -- nome importado → arquivo
    local function import(names, spec)
      local target = resolve(file, spec)
      for name in (target and names or ""):gsub("[%w_$]+%s+as%s+", ""):gsub("[%w_$]+%s*:%s*", ""):gmatch("[%w_$]+") do
        from[name] = target
      end
    end
    for names, spec in text:gmatch("import%s+([^;'\"]-)%s+from%s*['\"]([^'\"]+)['\"]") do
      import(names, spec)
    end
    for names, spec in text:gmatch("[%l]+%s+([%w_$]+)%s*=%s*require%s*%(%s*['\"]([^'\"]+)['\"]") do
      import(names, spec)
    end
    for names, spec in text:gmatch("[%l]+%s+(%b{})%s*=%s*require%s*%(%s*['\"]([^'\"]+)['\"]") do
      import(names, spec)
    end
    for obj, verb, args in text:gmatch("([%w_]+)%.(%a+)%s*(%b())") do
      if verb == "use" or verb == "route" or verb == "register" then
        local prefix = verb == "register" and args:match("prefix%s*:%s*['\"`](/[^'\"`]*)['\"`]")
          or verb ~= "register" and args:match("^%(%s*['\"`](/[^'\"`]*)['\"`]")
          or ""
        local function mount(to, to_obj)
          mounts[#mounts + 1] = { file = file, obj = obj, prefix = prefix, to = to, to_obj = to_obj }
        end
        for spec in args:gmatch("require%s*%(%s*['\"]([^'\"]+)['\"]") do
          local target = resolve(file, spec)
          if target then
            mount(target)
          end
        end
        for name in args:gmatch("%f[%w_$]([%a_$][%w_$]*)") do
          if from[name] then
            mount(from[name])
          elseif name ~= obj and name:lower():find("route") then
            mount(file, name) -- roteador criado neste mesmo arquivo
          end
        end
      end
    end
  end
  local function prefixes(file, obj, depth)
    local out, seen, own = {}, {}, false
    if depth > 6 then
      return { "" }
    end
    for _, m in ipairs(mounts) do
      own = own or (m.to == file and m.to_obj == obj)
    end
    for _, m in ipairs(mounts) do
      -- montado por nome no próprio arquivo: vale essa montagem, não a do arquivo inteiro
      if m.to == file and m.to_obj == (own and obj or nil) and not (m.file == file and m.obj == obj) then
        for _, up in ipairs(prefixes(m.file, m.obj, depth + 1)) do
          local full = up .. m.prefix:gsub("/+$", "")
          if not seen[full] then
            seen[full] = true
            out[#out + 1] = full
          end
        end
      end
    end
    return #out > 0 and out or { "" }
  end
  return function(file, obj)
    return prefixes(file, obj, 0)
  end
end

function parsers.php(text, add, file)
  if not file:match("/routes/[^/]+%.php$") then
    return
  end
  local base = file:match("/routes/api%.php$") and "/api" or ""
  for pos, verb, path in text:gmatch("()Route::(%a+)%s*%(%s*['\"]([^'\"]*)['\"]") do
    local method = methods[verb:lower()]
    if method then
      add(method, join(base, path), pos)
    elseif verb == "apiResource" or verb == "resource" then
      local res = join(base, path)
      local id = res .. "/{id}"
      add("GET", res, pos)
      add("POST", res, pos)
      add("GET", id, pos)
      add("PUT", id, pos)
      add("DELETE", id, pos)
    end
  end
end

function parsers.go(text, add)
  for pos, pattern in text:gmatch('()HandleFunc%s*%(%s*"([^"]*)"') do
    local verb, path = pattern:match("^(%u+)%s+(/.*)$")
    add(verb or "GET", path or pattern, pos)
  end
  for pos, verb, path in text:gmatch('()%.(%a+)%s*%(%s*"(/[^"]*)"') do
    local method = methods[verb:lower()]
    if method and (verb:match("^%u+$") or verb:match("^%u%l+$")) then
      add(method, path, pos)
    end
  end
end

---@return Route[]
function M.scan(root)
  local routes, seen = {}, {}
  local files, texts, js = source_files(root), {}, {}
  for _, f in ipairs(files) do
    local text = read(f.path)
    if #text < 512 * 1024 then
      f.path = vim.fs.normalize(f.path)
      texts[f.path] = text
      js[f.path] = f.lang == "js" and text or nil
    end
  end
  local prefixes = js_mounts(js)
  for _, f in ipairs(files) do
    local text = texts[f.path]
    if text then
      parsers[f.lang](text, function(method, path, pos, obj)
        for _, prefix in ipairs(obj and prefixes(f.path, obj) or { "" }) do
          local full = prefix ~= "" and join(prefix, path) or path
          local key = method .. " " .. full
          if not seen[key] then
            seen[key] = true
            routes[#routes + 1] =
              { method = method, path = full, file = vim.fs.relpath(root, f.path) or f.path, line = line_of(text, pos) }
          end
        end
      end, f.path)
    end
  end
  table.sort(routes, function(a, b)
    return a.path == b.path and a.method < b.method or a.path < b.path
  end)
  return routes
end

--- porta provável do servidor
function M.base_url(root)
  local function port_in(files, pattern)
    for _, f in ipairs(files) do
      local p = ("\n" .. read(root .. "/" .. f)):match(pattern)
      if p then
        return p
      end
    end
  end
  local port
  if
    vim.uv.fs_stat(root .. "/pom.xml")
    or vim.uv.fs_stat(root .. "/build.gradle")
    or vim.uv.fs_stat(root .. "/build.gradle.kts")
  then
    port = port_in({ "src/main/resources/application.properties" }, "\n%s*server%.port%s*=%s*(%d+)")
      or port_in({ "src/main/resources/application.yml", "src/main/resources/application.yaml" }, "\n%s*port:%s*(%d+)")
      or "8080"
  elseif vim.uv.fs_stat(root .. "/artisan") then
    port = "8000"
  elseif vim.uv.fs_stat(root .. "/go.mod") then
    port = port_in({ "main.go", "cmd/main.go", "cmd/server/main.go", "cmd/api/main.go" }, '"[%w%.]*:(%d+)"') or "8080"
  else
    -- a variável inteira: DB_PORT e REDIS_PORT não são a porta do servidor
    port = port_in({ ".env" }, "\n%s*PORT%s*=%s*[\"']?(%d+)")
      or port_in({ ".env" }, "\n%s*export%s+PORT%s*=%s*[\"']?(%d+)")
      or port_in({
        "src/index.ts",
        "src/main.ts",
        "src/server.ts",
        "src/app.ts",
        "index.js",
        "server.js",
        "app.js",
        "src/index.js",
      }, "listen%s*%(%s*[{%s%w:]*(%d%d%d%d)")
      or port_in(
        { "src/index.ts", "src/main.ts", "src/server.ts", "index.js", "server.js" },
        "%f[%w_]PORT[^\n]-(%d%d%d%d)"
      )
      or "3000"
  end
  return "http://localhost:" .. port
end

local function request_block(r)
  local path = r.path:gsub("{[^}]+}", "1"):gsub(":[%a_][%w_]*", "1")
  local out = {
    "### " .. r.method .. " " .. r.path,
    "# " .. r.file .. ":" .. r.line,
    r.method .. " {{baseUrl}}" .. path,
    "Accept: application/json",
  }
  if r.method == "POST" or r.method == "PUT" or r.method == "PATCH" then
    vim.list_extend(out, { "Content-Type: application/json", "", "{", '  "exemplo": "valor"', "}" })
  end
  out[#out + 1] = ""
  return out
end

--- Gera/atualiza http/api.http com as rotas do projeto
function M.generate()
  local root = project_root()
  if not root then
    return
  end
  local routes = M.scan(root)
  if #routes == 0 then
    vim.notify(
      "Nenhuma rota encontrada em "
        .. vim.fn.fnamemodify(root, ":~")
        .. " (reconheço Spring, NestJS, Express/Fastify/Hono, Laravel e Go). Crie à mão: <leader>Ro → Novo arquivo",
      vim.log.levels.WARN,
      { title = "Requisições" }
    )
    return
  end
  local dir = root .. "/http"
  local file = dir .. "/api.http"
  vim.fn.mkdir(dir, "p")
  local existing = read(file)
  local lines = {}
  if existing == "" then
    lines = { "# Gerado a partir das rotas do projeto (<leader>Ra atualiza)", "@baseUrl = " .. M.base_url(root), "" }
  end
  local added = 0
  for _, r in ipairs(routes) do
    local heading = "### " .. r.method .. " " .. r.path
    if not existing:find(heading .. "\n", 1, true) and not existing:find(heading .. "$") then
      vim.list_extend(lines, request_block(r))
      added = added + 1
    end
  end
  if added == 0 then
    vim.notify(
      "Nenhuma rota nova (" .. #routes .. " já na coleção)",
      vim.log.levels.INFO,
      { title = "Requisições" }
    )
  else
    local f = assert(io.open(file, "a"))
    if existing ~= "" and not existing:match("\n\n$") then
      f:write("\n")
    end
    f:write(table.concat(lines, "\n") .. "\n")
    f:close()
    vim.notify(
      ("%d rota(s) adicionada(s) em http/api.http"):format(added),
      vim.log.levels.INFO,
      { title = "Requisições" }
    )
  end
  vim.cmd.edit(vim.fn.fnameescape(file))
  vim.cmd.checktime()
end

--- Abre um arquivo da coleção (ou cria um novo)
function M.open()
  local root = project_root()
  if not root then
    return
  end
  local dir = root .. "/http"
  local items = {}
  if vim.uv.fs_stat(dir) then
    for name, t in vim.fs.dir(dir, { depth = 3 }) do
      if t == "file" and (name:match("%.http$") or name:match("%.rest$")) then
        items[#items + 1] = { text = name, file = dir .. "/" .. name }
      end
    end
  end
  table.sort(items, function(a, b)
    return a.text < b.text
  end)
  table.insert(items, 1, { text = "+ Novo arquivo .http", new = true })
  table.insert(items, 2, { text = "+ Gerar a partir das rotas (api.http)", generate = true })
  Snacks.picker.pick({
    title = "Requisições · " .. vim.fn.fnamemodify(root, ":~"),
    items = items,
    format = "text",
    preview = function(ctx)
      if ctx.item.file then
        return Snacks.picker.preview.file(ctx)
      end
      ctx.preview:reset()
    end,
    confirm = function(picker, item)
      picker:close()
      if not item then
        return
      elseif item.generate then
        M.generate()
      elseif item.new then
        Snacks.input({ prompt = "Nome (sem .http)", default = "requisicoes" }, function(name)
          if name and name ~= "" then
            vim.fn.mkdir(dir, "p")
            local path = dir .. "/" .. name:gsub("%.http$", "") .. ".http"
            vim.cmd.edit(vim.fn.fnameescape(path))
            if vim.api.nvim_buf_line_count(0) == 1 and vim.api.nvim_get_current_line() == "" then
              vim.api.nvim_buf_set_lines(0, 0, -1, false, {
                "@baseUrl = " .. M.base_url(root),
                "",
                "### Exemplo",
                "GET {{baseUrl}}/",
                "Accept: application/json",
              })
            end
          end
        end)
      else
        vim.cmd.edit(vim.fn.fnameescape(item.file))
      end
    end,
  })
end

return M
