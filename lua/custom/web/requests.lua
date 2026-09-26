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

function parsers.java(text, add)
  -- prefixo da classe: @RequestMapping("/base") antes de "class"
  local class_pos = text:find("%f[%w]class%s") or #text
  local base = text:sub(1, class_pos):match('@RequestMapping%s*%(%s*[%w_]*%s*=?%s*"([^"]*)"') or ""
  for pos, verb, args in text:gmatch("()@(%a+)Mapping%s*(%b())") do
    local method = methods[verb:lower()]
    if method then
      add(method, join(base, args:match('"([^"]*)"') or ""), pos)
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
      add(method, path, pos)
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
      add(m:upper(), url, pos)
    end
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
  for _, f in ipairs(source_files(root)) do
    local text = read(f.path)
    if #text < 512 * 1024 then
      parsers[f.lang](text, function(method, path, pos)
        local key = method .. " " .. path
        if not seen[key] then
          seen[key] = true
          routes[#routes + 1] =
            { method = method, path = path, file = vim.fs.relpath(root, f.path) or f.path, line = line_of(text, pos) }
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
      local p = read(root .. "/" .. f):match(pattern)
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
    port = port_in({ "src/main/resources/application.properties" }, "server%.port%s*=%s*(%d+)")
      or port_in({ "src/main/resources/application.yml", "src/main/resources/application.yaml" }, "\n%s*port:%s*(%d+)")
      or "8080"
  elseif vim.uv.fs_stat(root .. "/artisan") then
    port = "8000"
  elseif vim.uv.fs_stat(root .. "/go.mod") then
    port = port_in({ "main.go", "cmd/main.go", "cmd/server/main.go", "cmd/api/main.go" }, '"[%w%.]*:(%d+)"') or "8080"
  else
    port = port_in({ ".env" }, "PORT%s*=%s*(%d+)")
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
      or port_in({ "src/index.ts", "src/main.ts", "src/server.ts", "index.js", "server.js" }, "PORT[^\n]-(%d%d%d%d)")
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
