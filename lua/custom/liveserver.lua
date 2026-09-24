------------------------------------------------------------------
-- LIVE SERVER (clone do "Live Server" do VS Code, sem npm)
--
-- Servidor HTTP estático em Lua puro (vim.uv) que:
--   - serve a pasta raiz do projeto (index.html ou listagem da pasta)
--   - injeta um script de reload nas páginas HTML (Server-Sent Events)
--   - ao salvar um arquivo da pasta: .css troca só o estilo (sem reload),
--     qualquer outro recarrega a página
-- Comandos: :LiveServer (liga/desliga), :LiveServerOpen
------------------------------------------------------------------
local uv = vim.uv
local M = {
  port = nil, ---@type integer?
  root = nil, ---@type string?
  server = nil, ---@type uv.uv_tcp_t?
  clients = {}, ---@type table<uv.uv_tcp_t, true>
}

local DEFAULT_PORT = 5500
local EVENTS_PATH = "/__liveserver"

local mime = {
  html = "text/html; charset=utf-8",
  htm = "text/html; charset=utf-8",
  css = "text/css; charset=utf-8",
  js = "text/javascript; charset=utf-8",
  mjs = "text/javascript; charset=utf-8",
  json = "application/json; charset=utf-8",
  map = "application/json; charset=utf-8",
  svg = "image/svg+xml",
  png = "image/png",
  jpg = "image/jpeg",
  jpeg = "image/jpeg",
  gif = "image/gif",
  webp = "image/webp",
  avif = "image/avif",
  ico = "image/x-icon",
  woff = "font/woff",
  woff2 = "font/woff2",
  ttf = "font/ttf",
  otf = "font/otf",
  txt = "text/plain; charset=utf-8",
  md = "text/plain; charset=utf-8",
  xml = "application/xml; charset=utf-8",
  pdf = "application/pdf",
  mp4 = "video/mp4",
  webm = "video/webm",
  mp3 = "audio/mpeg",
  wav = "audio/wav",
  wasm = "application/wasm",
}

local reload_script = [[
<script>
(function () {
  var es = new EventSource("]] .. EVENTS_PATH .. [[");
  es.onmessage = function (e) {
    if (e.data === "css") {
      document.querySelectorAll('link[rel="stylesheet"]').forEach(function (l) {
        var u = new URL(l.href);
        u.searchParams.set("_lr", Date.now());
        l.href = u.toString();
      });
    } else {
      location.reload();
    }
  };
})();
</script>
]]

---------------------------------------------------------------
-- HTTP (roda em contexto "fast": só funções uv.*, nada de vim.fn/api)
---------------------------------------------------------------
local function url_decode(s)
  return (s:gsub("%%(%x%x)", function(h)
    return string.char(tonumber(h, 16))
  end))
end

local function read_file(path)
  local fd = uv.fs_open(path, "r", 438)
  if not fd then
    return nil
  end
  local stat = uv.fs_fstat(fd)
  local data = stat and uv.fs_read(fd, stat.size, 0)
  uv.fs_close(fd)
  return data
end

local function respond(client, status, ctype, body)
  local head = table.concat({
    "HTTP/1.1 " .. status,
    "Content-Type: " .. ctype,
    "Content-Length: " .. #body,
    "Cache-Control: no-cache",
    "Connection: close",
    "",
    "",
  }, "\r\n")
  client:write(head .. body, function()
    if not client:is_closing() then
      client:close()
    end
  end)
end

local function escape_html(s)
  return (s:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

local function listing(dir, url)
  local items = {}
  local req = uv.fs_scandir(dir)
  while req do
    local name, t = uv.fs_scandir_next(req)
    if not name then
      break
    end
    items[#items + 1] = { name = name, dir = t == "directory" }
  end
  table.sort(items, function(a, b)
    if a.dir ~= b.dir then
      return a.dir
    end
    return a.name < b.name
  end)
  local base = url:sub(-1) == "/" and url or (url .. "/")
  local rows = { '<li><a href="../">../</a></li>' }
  for _, it in ipairs(items) do
    local n = escape_html(it.name) .. (it.dir and "/" or "")
    rows[#rows + 1] = ('<li><a href="%s%s">%s</a></li>'):format(base, n, n)
  end
  return ([[<!doctype html><html><head><meta charset="utf-8"><title>%s</title>
<style>body{font-family:system-ui,sans-serif;max-width:48rem;margin:2rem auto;padding:0 1rem}
li{padding:.2rem 0}a{text-decoration:none}</style></head>
<body><h2>%s</h2><ul>%s</ul></body></html>]]):format(escape_html(url), escape_html(url), table.concat(rows))
end

local function inject(html)
  local i = html:find("</body>", 1, true) or html:find("</BODY>", 1, true)
  if i then
    return html:sub(1, i - 1) .. reload_script .. html:sub(i)
  end
  return html .. reload_script
end

local function handle(client, request)
  local method, target = request:match("^(%u+) (%S+) HTTP/")
  if not method then
    return respond(client, "400 Bad Request", "text/plain", "Bad Request")
  end
  local path = url_decode(target:gsub("[?#].*$", ""))

  if path == EVENTS_PATH then
    M.clients[client] = true
    client:write(
      "HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nCache-Control: no-cache\r\nConnection: keep-alive\r\n\r\n"
    )
    return
  end

  -- bloqueia saída da raiz (../)
  if path:find("%.%.") then
    return respond(client, "403 Forbidden", "text/plain", "Forbidden")
  end

  local full = M.root .. path
  local stat = uv.fs_stat(full)
  if stat and stat.type == "directory" then
    local index = full:gsub("/$", "") .. "/index.html"
    if uv.fs_stat(index) then
      full, stat = index, uv.fs_stat(index)
    else
      return respond(client, "200 OK", mime.html, inject(listing(full, path)))
    end
  end
  if not stat then
    return respond(client, "404 Not Found", mime.html, inject("<h1>404</h1><p>" .. escape_html(path) .. "</p>"))
  end

  local body = read_file(full) or ""
  local ext = (full:match("%.([%w]+)$") or ""):lower()
  local ctype = mime[ext] or "application/octet-stream"
  if ext == "html" or ext == "htm" then
    body = inject(body)
  end
  respond(client, "200 OK", ctype, method == "HEAD" and "" or body)
end

local function on_connection(err)
  if err or not M.server then
    return
  end
  local client = uv.new_tcp()
  M.server:accept(client)
  local buffer = ""
  client:read_start(function(read_err, chunk)
    if read_err or not chunk then
      M.clients[client] = nil
      if not client:is_closing() then
        client:close()
      end
      return
    end
    buffer = buffer .. chunk
    if buffer:find("\r\n\r\n", 1, true) then
      client:read_stop()
      -- SSE: continua lendo só para detectar quando a aba fecha
      local ok = pcall(handle, client, buffer)
      if not ok and not client:is_closing() then
        client:close()
      end
      if M.clients[client] then
        client:read_start(function(e, c)
          if e or not c then
            M.clients[client] = nil
            if not client:is_closing() then
              client:close()
            end
          end
        end)
      end
    end
  end)
end

---------------------------------------------------------------
-- Reload
---------------------------------------------------------------
local pending ---@type string?
local timer = uv.new_timer()

function M.notify_clients(kind)
  -- "reload" tem prioridade sobre "css" dentro da mesma janela de debounce
  pending = (pending == "reload" or kind == "reload") and "reload" or "css"
  timer:stop()
  timer:start(80, 0, function()
    local msg = "data: " .. pending .. "\n\n"
    pending = nil
    for c in pairs(M.clients) do
      if c:is_closing() then
        M.clients[c] = nil
      else
        c:write(msg)
      end
    end
  end)
end

---------------------------------------------------------------
-- API
---------------------------------------------------------------
local function pick_root()
  local file = vim.api.nvim_buf_get_name(0)
  return vim.fs.root(0, { "index.html", "package.json", ".git" })
    or (file ~= "" and vim.fs.dirname(file))
    or vim.fn.getcwd()
end

function M.url(file)
  local url = ("http://localhost:%d/"):format(M.port)
  file = file or vim.api.nvim_buf_get_name(0)
  local rel = file ~= "" and vim.fs.relpath(M.root, file)
  if rel and rel:match("%.html?$") then
    url = url .. rel
  end
  return url
end

---@param no_open? boolean não abrir o navegador (ex: o debugger abre o dele)
function M.start(root, no_open)
  if M.server then
    return not no_open and M.open() or nil
  end
  M.root = vim.fs.normalize(root or pick_root()):gsub("/$", "")
  for port = DEFAULT_PORT, DEFAULT_PORT + 20 do
    local server = uv.new_tcp()
    if server:bind("127.0.0.1", port) and server:listen(128, on_connection) then
      M.server, M.port = server, port
      break
    end
    server:close()
  end
  if not M.server then
    vim.notify("Live Server: nenhuma porta livre entre 5500 e 5520", vim.log.levels.ERROR)
    return
  end

  vim.api.nvim_create_autocmd("BufWritePost", {
    group = vim.api.nvim_create_augroup("liveserver", { clear = true }),
    callback = function(ev)
      local file = vim.fs.normalize(ev.match)
      if vim.startswith(file, M.root .. "/") then
        M.notify_clients(file:match("%.css$") and "css" or "reload")
      end
    end,
  })
  vim.notify(
    ("Live Server em http://localhost:%d\nRaiz: %s"):format(M.port, vim.fn.fnamemodify(M.root, ":~")),
    vim.log.levels.INFO,
    { title = "Live Server" }
  )
  if not no_open then
    M.open()
  end
end

function M.stop()
  if not M.server then
    return
  end
  for c in pairs(M.clients) do
    if not c:is_closing() then
      c:close()
    end
  end
  M.clients = {}
  M.server:close()
  M.server, M.port = nil, nil
  pcall(vim.api.nvim_del_augroup_by_name, "liveserver")
  vim.notify("Live Server parado", vim.log.levels.INFO, { title = "Live Server" })
end

function M.toggle()
  if M.server then
    M.stop()
  else
    M.start()
  end
end

function M.open()
  if not M.server then
    return M.start()
  end
  vim.ui.open(M.url())
end

--- Componente para a lualine
function M.status()
  return M.port and ("󰖟 " .. M.port) or ""
end

vim.api.nvim_create_autocmd("VimLeavePre", {
  callback = function()
    M.stop()
  end,
})

return M
