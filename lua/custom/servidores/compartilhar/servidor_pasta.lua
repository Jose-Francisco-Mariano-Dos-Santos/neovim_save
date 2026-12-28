------------------------------------------------------------------
-- COMPARTILHAR · SERVIDOR DE PASTA: HTTP próprio, SÓ LEITURA, que serve
-- apenas a pasta escolhida:
--   * caminho com ".." ou link simbólico que saia da pasta → 404
--   * arquivos/pastas ocultos (.env, .git, .ssh...) → nunca servidos,
--     nem por link simbólico nem por nome curto do Windows (GIT~1)
--   * endereço com código aleatório (/<código>/): sem ele → 404
--   * só GET/HEAD; recusa ~, /, ~/.ssh, ~/.config e pastas do sistema
--
--   local srv, err = require("custom.servidores.compartilhar.servidor_pasta").serve(pasta, host, código, nome)
--   srv.port · srv.stats.hits · srv.close()
------------------------------------------------------------------
local M = {}
local uv = vim.uv
local O = require("custom.base.sistema_operacional") -- Linux / macOS / Windows

local mime = {
  html = "text/html; charset=utf-8",
  htm = "text/html; charset=utf-8",
  css = "text/css; charset=utf-8",
  js = "text/javascript; charset=utf-8",
  json = "application/json; charset=utf-8",
  txt = "text/plain; charset=utf-8",
  md = "text/plain; charset=utf-8",
  csv = "text/csv; charset=utf-8",
  xml = "application/xml; charset=utf-8",
  svg = "image/svg+xml",
  png = "image/png",
  jpg = "image/jpeg",
  jpeg = "image/jpeg",
  gif = "image/gif",
  webp = "image/webp",
  ico = "image/x-icon",
  pdf = "application/pdf",
  zip = "application/zip",
  mp4 = "video/mp4",
  m4v = "video/mp4",
  mov = "video/quicktime",
  webm = "video/webm",
  mp3 = "audio/mpeg",
  ogg = "audio/ogg",
  wav = "audio/wav",
  woff2 = "font/woff2",
  woff = "font/woff",
}

local function html_escape(s)
  return (s:gsub("[&<>\"']", { ["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;", ['"'] = "&quot;", ["'"] = "&#39;" }))
end

local function url_decode(s)
  return (s:gsub("%%(%x%x)", function(h)
    return string.char(tonumber(h, 16))
  end))
end

local function url_encode(s)
  return (s:gsub("[^%w%-%._~/]", function(c)
    return ("%%%02X"):format(c:byte())
  end))
end

---------------------------------------------------------------
--- caminho comparável: barras "/" e, no Windows, sem diferença de maiúsculas
local function norm(p)
  p = vim.fs.normalize(p, { win = O.is_win })
  return O.is_win and p:lower() or p
end

--- `path` é a própria `root` ou está dentro dela?
function M.inside(root, path)
  local r, p = norm(root), norm(path)
  return p == r or p:sub(1, #r + 1) == r .. "/"
end

--- algum trecho de `real` abaixo de `root` é oculto (".algo")? Vale para o
--- caminho REAL: pega links para ocultos e, no Windows, nomes curtos (GIT~1)
local function hidden_below(root, real)
  local rel = norm(real):sub(#norm(root) + 2)
  for seg in rel:gmatch("[^/]+") do
    if seg:sub(1, 1) == "." then
      return true
    end
  end
  return false
end

--- pastas que nunca podem ser compartilhadas inteiras (nem nada dentro das ocultas/sistema)
function M.forbidden(real)
  local home = uv.fs_realpath(vim.fn.expand("~")) or vim.fn.expand("~")
  local exact, within = { home }, {}
  if O.is_win then
    local sysdrive = (vim.env.SystemDrive or "C:") .. "/"
    vim.list_extend(exact, { sysdrive, vim.env.USERPROFILE or home })
    within = {
      vim.env.SystemRoot or "C:/Windows",
      vim.env.ProgramFiles or "C:/Program Files",
      vim.env["ProgramFiles(x86)"] or "C:/Program Files (x86)",
      vim.env.ProgramData or "C:/ProgramData",
      home .. "/AppData",
      home .. "/.ssh",
      home .. "/.config",
    }
    if norm(real):match("^%a:/?$") then
      return true -- raiz de qualquer disco
    end
  else
    vim.list_extend(exact, { "/", "/Users", "/home" })
    within = {
      home .. "/.ssh",
      home .. "/.config",
      home .. "/.local",
      home .. "/.gnupg",
      home .. "/Library",
      "/etc",
      "/root",
      "/var",
      "/usr",
      "/boot",
      "/proc",
      "/sys",
      "/dev",
      "/bin",
      "/sbin",
      "/System",
      "/Library",
      "/private",
    }
  end
  for _, d in ipairs(exact) do
    if norm(real) == norm(d) then
      return true
    end
  end
  for _, d in ipairs(within) do
    if M.inside(d, real) then
      return true
    end
  end
  -- qualquer coisa dentro de uma pasta oculta da home (~/.algo/...)
  return norm(real):sub(1, #norm(home) + 2) == norm(home) .. "/."
end

--- resolve o pedido para um caminho real DENTRO da pasta (ou nil)
function M.resolve(root, rel)
  local parts = {}
  for seg in rel:gmatch("[^/\\]+") do
    -- sem subir na árvore, sem ocultos e sem truques do Windows (C:, fluxos "arq:dados");
    -- em Linux e macOS o ":" é uma letra qualquer do nome (captura de tela com hora)
    if seg == ".." or seg:sub(1, 1) == "." or seg:find("%z") or (O.is_win and seg:find(":")) then
      return nil
    end
    parts[#parts + 1] = seg
  end
  local path = root .. (#parts > 0 and ("/" .. table.concat(parts, "/")) or "")
  local real = uv.fs_realpath(path)
  if not real or not M.inside(root, real) or hidden_below(root, real) then
    return nil -- link simbólico apontando para fora da pasta ou para um oculto
  end
  return real
end

local function respond(client, status, ctype, body, head_only)
  local head = table.concat({
    "HTTP/1.1 " .. status,
    "Content-Type: " .. ctype,
    "Content-Length: " .. #body,
    "Cache-Control: no-store",
    "X-Content-Type-Options: nosniff",
    "Referrer-Policy: no-referrer",
    "Connection: close",
    "",
    "",
  }, "\r\n")
  client:write(head .. (head_only and "" or body), function()
    client:close()
  end)
end

--- cabeçalho Range → início, fim (contados de 0) | nil (mandar inteiro) | false (fora do arquivo).
--- O iPhone só toca vídeo de servidor que responde em partes.
function M.parse_range(header, size)
  local from, to = (header or ""):match("^%s*bytes%s*=%s*(%d*)%s*%-%s*(%d*)%s*$")
  if not from or (from == "" and to == "") then
    return nil -- sem Range, ou várias partes de uma vez: vale responder com o arquivo inteiro
  end
  local a, b = tonumber(from), tonumber(to)
  if not a then -- "-500": os últimos 500
    if b == 0 or size == 0 then
      return false
    end
    return math.max(0, size - b), size - 1
  elseif b and b < a then
    return nil
  elseif a >= size then
    return false
  end
  return a, math.min(b or size - 1, size - 1)
end

local function listing(real, urlpath, name, root)
  local items = {}
  for entry in vim.fs.dir(real) do
    -- ocultos e links que apontam para fora da pasta nem aparecem
    local target = entry:sub(1, 1) ~= "." and uv.fs_realpath(real .. "/" .. entry)
    if target and M.inside(root, target) and not hidden_below(root, target) then
      local st = uv.fs_stat(target)
      items[#items + 1] = { entry, st and st.type == "directory" }
    end
  end
  table.sort(items, function(a, b)
    if a[2] ~= b[2] then
      return a[2]
    end
    return a[1]:lower() < b[1]:lower()
  end)
  local li = {}
  for _, it in ipairs(items) do
    local n = it[1] .. (it[2] and "/" or "")
    li[#li + 1] = ('<li><a href="%s">%s</a></li>'):format(url_encode(urlpath .. n), html_escape(n))
  end
  return table.concat({
    '<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">',
    "<title>" .. html_escape(name) .. "</title>",
    "<style>body{font-family:system-ui,sans-serif;max-width:48rem;margin:2rem auto;padding:0 1rem}a{text-decoration:none}li{padding:.2rem 0}</style>",
    "<h1>📁 " .. html_escape(name) .. "</h1><p>Compartilhado temporariamente (somente leitura).</p><ul>",
    #li > 0 and table.concat(li) or "<li><em>pasta vazia</em></li>",
    "</ul>",
  })
end

--- inicia o servidor da pasta; retorna {port, close, stats}
function M.serve(root, host, key, name)
  local server = uv.new_tcp()
  local stats = { hits = 0 }
  local prefix = "/" .. key .. "/"
  local ok_bind = server:bind(host, 0)
  if not ok_bind then
    return nil, "não consegui abrir uma porta"
  end
  server:listen(64, function(err)
    if err then
      return
    end
    local client = uv.new_tcp()
    server:accept(client)
    local buf = ""
    client:read_start(function(rerr, chunk)
      if rerr or not chunk then
        return client:close()
      end
      buf = buf .. chunk
      if #buf > 16384 then
        client:read_stop()
        return respond(client, "413 Payload Too Large", "text/plain", "")
      end
      if not buf:find("\r\n\r\n", 1, true) then
        return
      end
      client:read_stop()
      local method, target = buf:match("^(%u+) (%S+) HTTP/1%.[01]\r\n")
      if method ~= "GET" and method ~= "HEAD" then
        return respond(client, "405 Method Not Allowed", "text/plain", "somente leitura")
      end
      local head_only = method == "HEAD"
      local path = url_decode((target or ""):gsub("[?#].*$", ""))
      if path == "/" .. key then
        client:write(
          "HTTP/1.1 301 Moved Permanently\r\nLocation: "
            .. prefix
            .. "\r\nContent-Length: 0\r\nConnection: close\r\n\r\n",
          function()
            client:close()
          end
        )
        return
      end
      if path:sub(1, #prefix) ~= prefix then
        return respond(client, "404 Not Found", "text/plain", "não encontrado", head_only)
      end
      vim.schedule(function()
        local real = M.resolve(root, path:sub(#prefix + 1))
        local st = real and uv.fs_stat(real)
        if not st then
          return respond(client, "404 Not Found", "text/plain", "não encontrado", head_only)
        end
        local range = buf:match("\r\n[Rr][Aa][Nn][Gg][Ee]:([^\r\n]*)")
        -- um vídeo é pedido em dezenas de partes: conta só a primeira
        if not range or range:find("=%s*0%-") then
          stats.hits = stats.hits + 1
        end
        if st.type == "directory" then
          if path:sub(-1) ~= "/" then
            client:write(
              "HTTP/1.1 301 Moved Permanently\r\nLocation: "
                .. url_encode(path .. "/")
                .. "\r\nContent-Length: 0\r\nConnection: close\r\n\r\n",
              function()
                client:close()
              end
            )
            return
          end
          return respond(client, "200 OK", mime.html, listing(real, path, name .. path:sub(#prefix), root), head_only)
        end
        -- arquivo: envia em pedaços de 64 KB
        local ext = (real:match("%.([%w]+)$") or ""):lower()
        local fd = uv.fs_open(real, "r", 420)
        if not fd then
          return respond(client, "404 Not Found", "text/plain", "não encontrado", head_only)
        end
        local first, last = M.parse_range(range, st.size)
        if first == false then
          uv.fs_close(fd)
          client:write(
            ("HTTP/1.1 416 Range Not Satisfiable\r\nContent-Range: bytes */%d\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"):format(
              st.size
            ),
            function()
              client:close()
            end
          )
          return
        end
        local partial = first ~= nil
        first, last = first or 0, last or st.size - 1
        local head = table.concat({
          partial and ("HTTP/1.1 206 Partial Content\r\nContent-Range: bytes %d-%d/%d"):format(first, last, st.size)
            or "HTTP/1.1 200 OK",
          "Content-Type: " .. (mime[ext] or "application/octet-stream"),
          "Content-Length: " .. (last - first + 1),
          "Accept-Ranges: bytes",
          "Cache-Control: no-store",
          "X-Content-Type-Options: nosniff",
          "Connection: close",
          "",
          "",
        }, "\r\n")
        local offset = first
        local function pump()
          if head_only or offset > last then
            uv.fs_close(fd)
            return client:close()
          end
          local data = uv.fs_read(fd, math.min(65536, last - offset + 1), offset)
          if not data or #data == 0 then
            uv.fs_close(fd)
            return client:close()
          end
          offset = offset + #data
          client:write(data, function(werr)
            if werr then
              uv.fs_close(fd)
              return client:close()
            end
            pump()
          end)
        end
        client:write(head, function()
          pump()
        end)
      end)
    end)
  end)
  local port = server:getsockname().port
  return {
    port = port,
    stats = stats,
    close = function()
      if not server:is_closing() then
        server:close()
      end
    end,
  }
end

return M
