------------------------------------------------------------------
-- COMPARTILHAR (<leader>ke): mostrar uma PASTA ou uma APP deste PC para
-- outras pessoas, na rede local ou na internet, com prazo.
--
-- Pasta: servidor HTTP próprio, SÓ LEITURA, que serve apenas a pasta
-- escolhida:
--   * caminho com ".." ou link simbólico que saia da pasta → 404
--   * arquivos/pastas ocultos (.env, .git, .ssh...) → nunca servidos
--   * endereço com código aleatório (/<código>/): sem ele → 404
--   * só GET/HEAD; recusa ~, /, ~/.ssh, ~/.config e pastas do sistema
-- Internet: link temporário da Cloudflare (cloudflared "quick tunnel":
-- https://<aleatório>.trycloudflare.com), sem conta e sem abrir portas no
-- roteador. Rede local: http://<IP da rede>:<porta>/<código>/.
-- Tudo entra na tela de Segurança (<leader>kz) com prazo.
------------------------------------------------------------------
local M = {}
local api, uv = vim.api, vim.uv
local SEC = require("custom.seguranca")

local function notify(msg, level)
  vim.notify(msg, level or vim.log.levels.INFO, { title = "Compartilhar" })
end

local mime = {
  html = "text/html; charset=utf-8", htm = "text/html; charset=utf-8", css = "text/css; charset=utf-8",
  js = "text/javascript; charset=utf-8", json = "application/json; charset=utf-8", txt = "text/plain; charset=utf-8",
  md = "text/plain; charset=utf-8", csv = "text/csv; charset=utf-8", xml = "application/xml; charset=utf-8",
  svg = "image/svg+xml", png = "image/png", jpg = "image/jpeg", jpeg = "image/jpeg", gif = "image/gif",
  webp = "image/webp", ico = "image/x-icon", pdf = "application/pdf", zip = "application/zip",
  mp4 = "video/mp4", webm = "video/webm", mp3 = "audio/mpeg", ogg = "audio/ogg", wav = "audio/wav",
  woff2 = "font/woff2", woff = "font/woff",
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

--- código aleatório do link (do /dev/urandom: imprevisível e diferente a cada vez)
local function token()
  local f = io.open("/dev/urandom", "rb")
  local bytes = f and f:read(8) or tostring(uv.hrtime())
  if f then
    f:close()
  end
  return (bytes:gsub(".", function(c)
    return ("%02x"):format(c:byte())
  end)):sub(1, 12)
end

---------------------------------------------------------------
-- Servidor de pasta (só leitura)
---------------------------------------------------------------
--- pastas que nunca podem ser compartilhadas inteiras
local function forbidden(real)
  local home = uv.fs_realpath(vim.fn.expand("~")) or vim.fn.expand("~")
  local deny = { "/", home, home .. "/.ssh", home .. "/.config", home .. "/.local", home .. "/.gnupg", "/etc", "/root", "/var", "/usr", "/boot", "/proc", "/sys", "/dev" }
  for _, d in ipairs(deny) do
    if real == d then
      return true
    end
  end
  -- qualquer coisa dentro de uma pasta oculta da home (~/.algo/...)
  return real:sub(1, #home + 2) == home .. "/." or real:match("^/etc/") or real:match("^/root/") ~= nil
end

--- resolve o pedido para um caminho real DENTRO da pasta (ou nil)
local function resolve(root, rel)
  local parts = {}
  for seg in rel:gmatch("[^/]+") do
    if seg == ".." or seg == "." or seg:sub(1, 1) == "." or seg:find("%z") then
      return nil -- sem subir na árvore e sem arquivos ocultos
    end
    parts[#parts + 1] = seg
  end
  local path = root .. (#parts > 0 and ("/" .. table.concat(parts, "/")) or "")
  local real = uv.fs_realpath(path)
  if not real or (real ~= root and real:sub(1, #root + 1) ~= root .. "/") then
    return nil -- link simbólico apontando para fora da pasta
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

local function listing(real, urlpath, name, root)
  local items = {}
  for entry in vim.fs.dir(real) do
    -- ocultos e links que apontam para fora da pasta nem aparecem
    local target = entry:sub(1, 1) ~= "." and uv.fs_realpath(real .. "/" .. entry)
    if target and (target == root or target:sub(1, #root + 1) == root .. "/") then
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
local function serve_dir(root, host, key, name)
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
        client:write("HTTP/1.1 301 Moved Permanently\r\nLocation: " .. prefix .. "\r\nContent-Length: 0\r\nConnection: close\r\n\r\n", function()
          client:close()
        end)
        return
      end
      if path:sub(1, #prefix) ~= prefix then
        return respond(client, "404 Not Found", "text/plain", "não encontrado", head_only)
      end
      vim.schedule(function()
        local real = resolve(root, path:sub(#prefix + 1))
        local st = real and uv.fs_stat(real)
        if not st then
          return respond(client, "404 Not Found", "text/plain", "não encontrado", head_only)
        end
        stats.hits = stats.hits + 1
        if st.type == "directory" then
          if path:sub(-1) ~= "/" then
            client:write("HTTP/1.1 301 Moved Permanently\r\nLocation: " .. url_encode(path .. "/") .. "\r\nContent-Length: 0\r\nConnection: close\r\n\r\n", function()
              client:close()
            end)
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
        local head = table.concat({
          "HTTP/1.1 200 OK",
          "Content-Type: " .. (mime[ext] or "application/octet-stream"),
          "Content-Length: " .. st.size,
          "Cache-Control: no-store",
          "X-Content-Type-Options: nosniff",
          "Connection: close",
          "",
          "",
        }, "\r\n")
        local offset = 0
        local function pump()
          if head_only or offset >= st.size then
            uv.fs_close(fd)
            return client:close()
          end
          local data = uv.fs_read(fd, 65536, offset)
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

---------------------------------------------------------------
-- Link temporário (Cloudflare quick tunnel)
---------------------------------------------------------------
function M.cloudflared()
  local p = vim.fn.exepath("cloudflared")
  if p ~= "" then
    return p
  end
  local local_bin = vim.fn.expand("~/.local/bin/cloudflared")
  return vim.fn.executable(local_bin) == 1 and local_bin or nil
end

local install_script = [[
set -e
case "$(uname -m)" in x86_64) A=amd64 ;; aarch64|arm64) A=arm64 ;; *) echo "arquitetura não suportada"; exit 1 ;; esac
mkdir -p ~/.local/bin
curl -fL -o ~/.local/bin/cloudflared "https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-$A"
chmod +x ~/.local/bin/cloudflared
~/.local/bin/cloudflared --version
]]

--- abre o túnel para 127.0.0.1:port → cb(url) ou cb(nil, erro); retorna o processo
local function quick_tunnel(port, cb)
  local bin = M.cloudflared()
  local done = false
  local function finish(url, err)
    if not done then
      done = true
      vim.schedule(function()
        cb(url, err)
      end)
    end
  end
  local proc = vim.system({ bin, "tunnel", "--no-autoupdate", "--url", "http://127.0.0.1:" .. port }, {
    text = true,
    stderr = function(_, data)
      local url = data and data:match("https://[%w%-]+%.trycloudflare%.com")
      if url then
        finish(url)
      end
    end,
  }, function(res)
    finish(nil, "cloudflared terminou (código " .. tostring(res.code) .. ")")
  end)
  vim.defer_fn(function()
    finish(nil, "o link não ficou pronto em 30 s (sem internet?)")
  end, 30000)
  return proc
end

---------------------------------------------------------------
-- Fluxo
---------------------------------------------------------------
local function lan_ip()
  local out = vim.fn.system("ip -4 -br addr")
  for line in out:gmatch("[^\n]+") do
    local ifname, st, rest = line:match("^(%S+)%s+(%S+)%s+(.*)$")
    if ifname and st ~= "DOWN" and not ifname:match("^lo") and not ifname:match("^docker") and not ifname:match("^br%-") and not ifname:match("^veth") then
      local ip = rest:match("(%d+%.%d+%.%d+%.%d+)/")
      if ip then
        return ip
      end
    end
  end
end

local DURATIONS = {
  { 15 * 60, "15 minutos" },
  { 3600, "1 hora" },
  { 4 * 3600, "4 horas" },
  { false, "Sem prazo (o Neovim ainda mostra em <leader>kz)" },
}

local function choose(items, prompt, cb)
  vim.ui.select(items, {
    prompt = prompt,
    format_item = function(x)
      return x[2]
    end,
  }, function(x)
    if x then
      cb(x)
    end
  end)
end

local function need_cloudflared(cb)
  if M.cloudflared() then
    return cb()
  end
  vim.ui.select({ "Sim, instalar em ~/.local/bin", "Não" }, {
    prompt = "O link pela internet usa o cloudflared (grátis, sem conta). Instalar agora?",
  }, function(c)
    if c and c:find("^Sim") then
      require("custom.deploy").confirm_run(nil, "Instalar cloudflared", install_script, function(code)
        if code == 0 and M.cloudflared() then
          cb()
        end
      end)
    end
  end)
end

--- publica (rede local ou internet) um serviço já rodando em 127.0.0.1/0.0.0.0:port
local function expose(opts)
  -- opts: {label, id, port, audience, ttl, suffix, close_extra, stats, lan_host}
  local function register(url)
    local e = SEC.register({
      id = opts.id,
      label = opts.label,
      audience = opts.audience,
      risk = opts.audience == "internet" and "alto" or "medio",
      url = url,
      ttl = opts.ttl,
      close = opts.close,
    })
    if opts.stats then
      -- contador de acessos aparece na tela de Segurança
      setmetatable(e, {
        __index = function(_, k)
          if k == "hits" then
            return opts.stats.hits
          end
        end,
      })
    end
    vim.fn.setreg("+", url)
    notify(("%s no ar (%s):\n%s\n\n(copiado · prazo: %s · controle em <leader>kz)"):format(
      opts.label, opts.audience, url, opts.ttl and SEC.human(opts.ttl) or "sem prazo"))
  end
  if opts.audience == "internet" then
    notify("Criando o link temporário (uns 5 a 10 segundos)...")
    local proc
    proc = quick_tunnel(opts.port, function(url, err)
      if not url then
        pcall(opts.close)
        pcall(function()
          proc:kill(15)
        end)
        return notify("Não consegui criar o link: " .. tostring(err), vim.log.levels.ERROR)
      end
      local inner = opts.close
      opts.close = function()
        pcall(function()
          proc:kill(15)
        end)
        pcall(inner)
      end
      register(url .. (opts.suffix or ""))
    end)
  else
    register(("http://%s:%d%s"):format(lan_ip() or "IP", opts.port, opts.suffix or ""))
  end
end

--- Compartilhar uma pasta (somente leitura)
function M.folder()
  local start = vim.fn.expand("%:p:h")
  if start == "" or vim.fn.isdirectory(start) == 0 then
    start = vim.fn.getcwd()
  end
  vim.ui.input({ prompt = "Pasta para compartilhar (só ela e o que está dentro): ", default = start, completion = "dir" }, function(dir)
    if not dir or dir == "" then
      return
    end
    local real = uv.fs_realpath(vim.fn.expand(dir))
    if not real or vim.fn.isdirectory(real) == 0 then
      return notify("Pasta não encontrada: " .. dir, vim.log.levels.ERROR)
    end
    if forbidden(real) then
      return notify("Por segurança, não compartilho " .. real .. " inteira (home, sistema ou pasta oculta). Escolha uma subpasta.", vim.log.levels.ERROR)
    end
    -- aviso de conteúdo sensível visível (ocultos já são bloqueados)
    local sensitive = {}
    for name in vim.fs.dir(real, { depth = 2 }) do
      local base = vim.fs.basename(name)
      if base:match("%.pem$") or base:match("%.key$") or base:match("id_rsa") or base:match("id_ed25519") or base:lower():match("senha") or base:lower():match("password") then
        sensitive[#sensitive + 1] = name
      end
    end
    local function go()
      choose({ { "internet", "Internet — qualquer pessoa com o link (link temporário)" }, { "rede local", "Rede local — só quem está no mesmo Wi-Fi" } }, "Para quem?", function(aud)
        choose(DURATIONS, "Por quanto tempo?", function(dur)
          local key = token()
          local name = vim.fs.basename(real)
          local host = aud[1] == "internet" and "127.0.0.1" or "0.0.0.0"
          local function start_srv()
            local srv, err = serve_dir(real, host, key, name)
            if not srv then
              return notify(err, vim.log.levels.ERROR)
            end
            expose({
              id = "pasta:" .. real .. ":" .. key,
              label = "pasta " .. vim.fn.fnamemodify(real, ":~"),
              port = srv.port,
              audience = aud[1],
              ttl = dur[1] or nil,
              suffix = "/" .. key .. "/",
              close = srv.close,
              stats = srv.stats,
            })
          end
          if aud[1] == "internet" then
            need_cloudflared(start_srv)
          else
            start_srv()
          end
        end)
      end)
    end
    if #sensitive > 0 then
      vim.ui.select({ "Compartilhar mesmo assim", "Cancelar" }, {
        prompt = "Arquivos com cara de sensíveis: " .. table.concat(vim.list_slice(sensitive, 1, 4), ", "),
      }, function(c)
        if c == "Compartilhar mesmo assim" then
          go()
        end
      end)
    else
      go()
    end
  end)
end

--- Compartilhar uma app que já está rodando neste PC (pela internet)
function M.app()
  local S = require("custom.servers")
  S.run(nil, "ss -tulpnH 2>/dev/null", function(_, out)
    local ports = vim.tbl_filter(function(e)
      return e.proto == "tcp" and e.port >= 1024 and e.proc ~= nil and e.proc ~= "cloudflared" and e.proc ~= "nvim"
    end, S.parse_ss(out))
    local items = vim.tbl_map(function(e)
      return { e.port, ("porta %d · %s"):format(e.port, e.proc) }
    end, ports)
    items[#items + 1] = { false, "Outra porta (digitar)" }
    choose(items, "Qual app (porta) mostrar na internet?", function(it)
      local function with_port(port)
        choose(DURATIONS, "Por quanto tempo?", function(dur)
          need_cloudflared(function()
            expose({
              id = "app:" .. port,
              label = "app porta " .. port,
              port = port,
              audience = "internet",
              ttl = dur[1] or nil,
              close = function() end,
            })
          end)
        end)
      end
      if it[1] then
        return with_port(it[1])
      end
      vim.ui.input({ prompt = "Porta: " }, function(p)
        if tonumber(p) then
          with_port(tonumber(p))
        end
      end)
    end)
  end)
end

--- <leader>ke
function M.open()
  local help = {
    "# Compartilhar este PC — o que cada opção expõe",
    "",
    "| Opção | Quem vê | O que fica exposto |",
    "|---|---|---|",
    "| **Pasta** | internet ou rede local | só a pasta escolhida, **só leitura**, sem ocultos (.env, .git), com código no link |",
    "| **App (porta)** | internet | só aquela app (as rotas dela); o resto do PC não |",
    "",
    "- Internet usa um link temporário `https://….trycloudflare.com` (grátis, sem conta, sem abrir o roteador).",
    "- Tudo tem **prazo**; ao vencer o Neovim pergunta se fecha (sem resposta em 2 min, fecha).",
    "- Ao sair do Neovim, tudo fecha. Acompanhe e feche antes em `<leader>kz`.",
    "- Para ficar no ar sempre, use uma VPS: `<leader>kw`.",
  }
  choose({
    { "folder", "Pasta (somente leitura) — internet ou rede local" },
    { "app", "App rodando neste PC (porta) — internet" },
    { "sec", "Ver o que está exposto agora (Segurança)" },
    { "help", "Como funciona?" },
  }, "Compartilhar", function(x)
    if x[1] == "folder" then
      M.folder()
    elseif x[1] == "app" then
      M.app()
    elseif x[1] == "sec" then
      SEC.open()
    else
      require("custom.deploy").explain("Compartilhar", help)
    end
  end)
end

-- para testes
M._serve_dir, M._resolve, M._forbidden = serve_dir, resolve, forbidden

return M
