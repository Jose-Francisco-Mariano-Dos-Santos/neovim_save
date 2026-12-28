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

--- texto → pedaço de URL ("#", "?", "%", espaço e acentos viram %XX; as barras ficam)
local function url_encode(s)
  return (s:gsub("[^%w%-%._~/]", function(c)
    return ("%%%02X"):format(c:byte())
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

local function respond(client, status, ctype, body, header)
  local head = table.concat({
    "HTTP/1.1 " .. status,
    "Content-Type: " .. ctype,
    "Content-Length: " .. #body,
    "Cache-Control: no-cache",
    "Connection: close" .. (header and ("\r\n" .. header) or ""),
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

local function listing(dir, url, remote)
  local items = {}
  local req = uv.fs_scandir(dir)
  while req do
    local name, t = uv.fs_scandir_next(req)
    if not name then
      break
    end
    if not (remote and name:sub(1, 1) == ".") then
      items[#items + 1] = { name = name, dir = t == "directory" }
    end
  end
  table.sort(items, function(a, b)
    if a.dir ~= b.dir then
      return a.dir
    end
    return a.name < b.name
  end)
  local base = url_encode(url:sub(-1) == "/" and url or (url .. "/"))
  local rows = { '<li><a href="../">../</a></li>' }
  for _, it in ipairs(items) do
    local n = escape_html(it.name) .. (it.dir and "/" or "")
    rows[#rows + 1] = ('<li><a href="%s%s">%s</a></li>'):format(base, url_encode(it.name) .. (it.dir and "/" or ""), n)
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

--- pedido de outro aparelho (Live Server na rede local): nada oculto
--- (.env, .git) e nada fora da raiz, nem por link simbólico
local function remote_blocked(path, full)
  for seg in path:gmatch("[^/]+") do
    if seg:sub(1, 1) == "." then
      return true
    end
  end
  local real, root = uv.fs_realpath(full), uv.fs_realpath(M.root)
  return real ~= nil and root ~= nil and not require("custom.servidores.compartilhar.servidor_pasta").inside(root, real)
end

local function handle(client, request, remote)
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
  if remote and remote_blocked(path, full) then
    return respond(client, "404 Not Found", "text/plain", "Not Found")
  end
  local stat = uv.fs_stat(full)
  if stat and stat.type == "directory" then
    if path:sub(-1) ~= "/" then
      -- sem a barra final o navegador procura o CSS e as imagens na pasta de cima
      local to = "/" .. url_encode(path:gsub("^/+", "")) .. "/" .. (target:match("%?[^#]*") or "")
      return respond(client, "301 Moved Permanently", "text/plain", "", "Location: " .. to)
    end
    local index = full:gsub("/$", "") .. "/index.html"
    if uv.fs_stat(index) then
      full, stat = index, uv.fs_stat(index)
    else
      return respond(client, "200 OK", mime.html, inject(listing(full, path, remote)))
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

--- aceita conexões de `get_server()`; remote = vindas da rede local
local function acceptor(get_server, remote)
  return function(err)
    local server = get_server()
    if err or not server then
      return
    end
    local client = uv.new_tcp()
    server:accept(client)
    M.serve_client(client, remote)
  end
end

function M.serve_client(client, remote)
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
      local ok = pcall(handle, client, buffer, remote)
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
    url = url .. url_encode(rel)
  end
  return url
end

--- Servidor já ligado e o arquivo atual é de OUTRO projeto: passa a servir este
--- (mesma porta). Se estava na rede local, sai dela: o prazo era do outro projeto
local function follow(root)
  local file = vim.api.nvim_buf_get_name(0)
  if not root and (file == "" or vim.bo.buftype ~= "" or vim.fs.relpath(M.root, vim.fs.normalize(file))) then
    return
  end
  root = vim.fs.normalize(root or pick_root()):gsub("/$", "")
  if root == M.root then
    return
  end
  local was_lan = M.lan ~= nil
  M.stop_lan()
  M.root = root
  M.notify_clients("reload")
  vim.notify(
    ("Agora servindo: %s%s"):format(
      vim.fn.fnamemodify(root, ":~"),
      was_lan and "\nSaiu da rede local (<leader>Wl mostra este projeto nela)" or ""
    ),
    vim.log.levels.INFO,
    { title = "Live Server" }
  )
end

---@param no_open? boolean não abrir o navegador (ex: o debugger abre o dele)
function M.start(root, no_open)
  if M.server then
    follow(root)
    if not no_open then
      vim.ui.open(M.url())
    end
    return
  end
  M.root = vim.fs.normalize(root or pick_root()):gsub("/$", "")
  for port = DEFAULT_PORT, DEFAULT_PORT + 20 do
    local server = uv.new_tcp()
    local on_connection = acceptor(function()
      return M.server
    end, false)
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
  M.stop_lan()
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

---------------------------------------------------------------
-- Rede local (<leader>Wl): o mesmo site no celular/notebook do mesmo Wi-Fi.
-- Escuta também no IP do Wi-Fi (o 127.0.0.1 continua), com prazo e registro
-- na Segurança (<leader>kz). Outros aparelhos não veem ocultos nem saem da raiz.
---------------------------------------------------------------
local LAN_ID = "liveserver-lan"

function M.stop_lan()
  local lan = M.lan
  if not lan then
    return
  end
  M.lan = nil
  if not lan.server:is_closing() then
    lan.server:close()
  end
  lan.fw.close()
  local Registro = require("custom.servidores.seguranca.acessos_abertos")
  if Registro.items[LAN_ID] then
    Registro.close(LAN_ID)
  end
end

--- liga o Live Server (se preciso) e o mostra na rede local por `ttl` segundos (nil = sem prazo)
function M.start_lan(ttl)
  local O = require("custom.base.sistema_operacional")
  local ip = O.lan_ip()
  if not ip then
    return vim.notify(
      "Sem IP de rede local: conecte este PC ao Wi-Fi/cabo",
      vim.log.levels.WARN,
      { title = "Live Server" }
    )
  end
  if not M.lan then
    M.start(nil, true)
  end
  if not M.server then
    return
  end
  if M.lan then
    return vim.notify("Já está na rede local: " .. M.lan.url, vim.log.levels.INFO, { title = "Live Server" })
  end
  local server = uv.new_tcp()
  local lan = { server = server }
  if
    not (
      server:bind(ip, M.port)
      and server:listen(
        128,
        acceptor(function()
          return M.lan and M.lan.server
        end, true)
      )
    )
  then
    server:close()
    return vim.notify(("Não consegui abrir %s:%d"):format(ip, M.port), vim.log.levels.ERROR, { title = "Live Server" })
  end
  lan.url = ("http://%s:%d/"):format(ip, M.port)
  lan.fw = require("custom.servidores.seguranca.porta_temporaria").open(M.port, ip, "o Live Server estiver na rede")
  M.lan = lan
  local Registro = require("custom.servidores.seguranca.acessos_abertos")
  Registro.register({
    id = LAN_ID,
    label = "Live Server " .. vim.fn.fnamemodify(M.root, ":~"),
    audience = "rede local",
    risk = "medio",
    url = lan.url,
    ttl = ttl,
    close = function()
      if M.lan == lan then
        M.lan = nil
        if not server:is_closing() then
          server:close()
        end
        lan.fw.close()
      end
    end,
  })
  vim.fn.setreg("+", lan.url)
  vim.notify(
    ("No celular/notebook (mesmo Wi-Fi):\n%s\n\n(copiado · prazo: %s · controle em <leader>kz)%s"):format(
      lan.url,
      ttl and Registro.human(ttl) or "sem prazo",
      require("custom.servidores.compartilhar").LAN_TIP
    ),
    vim.log.levels.INFO,
    { title = "Live Server" }
  )
end

--- <leader>Wl: pergunta o prazo e mostra na rede local (de novo: tira da rede)
function M.lan_toggle()
  if M.lan then
    M.stop_lan()
    return vim.notify(
      "Live Server fora da rede local (continua neste PC)",
      vim.log.levels.INFO,
      { title = "Live Server" }
    )
  end
  vim.ui.select({ { 15 * 60, "15 minutos" }, { 3600, "1 hora" }, { 4 * 3600, "4 horas" }, { false, "Sem prazo" } }, {
    prompt = "Mostrar o Live Server na rede local por quanto tempo?",
    format_item = function(x)
      return x[2]
    end,
  }, function(x)
    if x then
      M.start_lan(x[1] or nil)
    end
  end)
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
  follow()
  vim.ui.open(M.url())
end

--- Componente para a lualine
function M.status()
  -- " rede": também visível para os aparelhos do Wi-Fi
  return M.port and ("󰖟 " .. M.port .. (M.lan and " rede" or "")) or ""
end

vim.api.nvim_create_autocmd("VimLeavePre", {
  callback = function()
    M.stop()
  end,
})

return M
