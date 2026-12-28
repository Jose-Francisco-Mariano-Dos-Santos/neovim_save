------------------------------------------------------------------
-- ESTE PC · RECEBER CHAVE: o outro aparelho manda a chave pública com
-- `curl -T ~/.ssh/id_ed25519.pub http://<IP>:<porta>/<código>` (nada de
-- digitar: um caractere trocado = acesso negado). A chave é conferida,
-- a impressão digital aparece para confirmar e só então é gravada no
-- ~/.ssh/authorized_keys. Só na rede local, com código aleatório e prazo.
------------------------------------------------------------------
local M = {}
local api, uv = vim.api, vim.uv
local O = require("custom.base.sistema_operacional") -- Linux / macOS / Windows
local Segura = require("custom.base.acao_segura")
local Sistema = require("custom.servidores.este_pc.servidor_ssh")
local notify = require("custom.base.avisos_e_perguntas").notifier("SSH deste PC")

---------------------------------------------------------------
-- Chave do outro aparelho: receber por curl (sem digitar), conferir, gravar
---------------------------------------------------------------
local function keys_file()
  return vim.fn.expand("~/.ssh") .. "/authorized_keys"
end

local function read_keys()
  local file = keys_file()
  return vim.fn.filereadable(file) == 1 and vim.fn.readfile(file) or {}
end

--- O que muda no authorized_keys ao autorizar `key`, SEM gravar nada. Outra chave
--- com o mesmo nome: pergunta se é outro aparelho (as duas entram) ou chave nova do
--- mesmo (a antiga sai). Esc cancela (cb não é chamado).
--- cb({ key?, manter, remover = linhas que saem, present })
function M.plan(key, cb)
  if not key or O.is_win then -- Windows: o script só acrescenta (não dá para ler o arquivo sem ser admin)
    return cb({ key = key, manter = true, remover = {} })
  end
  local function done(manter)
    local _, removed, present = Sistema.authorized_keys_update(read_keys(), key, manter)
    cb({ key = key, manter = manter, remover = removed, present = present })
  end
  local _, _, _, same = Sistema.authorized_keys_update(read_keys(), key)
  if #same == 0 then
    return done(false)
  end
  vim.ui.select({
    "É outro aparelho: as duas chaves entram",
    "É o mesmo aparelho com chave nova: a antiga deixa de entrar",
  }, {
    prompt = ("Já há uma chave com o nome “%s” (%s)"):format(
      key.comment,
      same[1].fingerprint:sub(1, 20) .. "…"
    ),
  }, function(choice, idx)
    if choice then
      done(idx == 1)
    end
  end)
end

--- Grava `key` (de Sistema.parse_pubkey) no ~/.ssh/authorized_keys deste PC, com cópia
--- em .bak-nvim, e apaga as linhas erradas e (sem `manter`) as antigas do mesmo aparelho.
--- Linux/macOS; no Windows quem grava é o script de ligar o SSH, como administrador.
function M.authorize_key(key, manter)
  local dir, file = vim.fn.expand("~/.ssh"), keys_file()
  vim.fn.mkdir(dir, "p")
  uv.fs_chmod(dir, tonumber("700", 8))
  local lines = read_keys()
  local new, removed, present = Sistema.authorized_keys_update(lines, key, manter)
  if #lines > 0 and not vim.deep_equal(lines, new) then
    if not Segura.gravar(file .. ".bak-nvim", table.concat(lines, "\n") .. "\n") then
      return notify("Não consegui guardar a cópia de " .. file .. ": nada mudou", vim.log.levels.ERROR)
    end
  end
  local saved, err = Segura.gravar(file, table.concat(new, "\n") .. "\n")
  if not saved then
    return notify(("Não consegui gravar %s (%s): ficou como estava"):format(file, err), vim.log.levels.ERROR)
  end
  local msg = present and "Chave já estava autorizada: " or "Chave autorizada: "
  msg = msg .. key.fingerprint .. (key.comment ~= "" and (" (" .. key.comment .. ")") or "")
  if #removed > 0 then
    msg = msg .. ("\nApagadas %d linha(s) erradas/antigas deste aparelho:"):format(#removed)
    for _, l in ipairs(removed) do
      msg = msg .. "\n  " .. l:sub(1, 40) .. "…"
    end
  end
  notify(msg)
end

--- Mostra a impressão digital e pergunta → cb(key) só se confirmar
function M.confirm_key(key, from, cb, where)
  local msg = table.concat({
    ("Autorizar esta chave a entrar %s por SSH?"):format(where or "neste PC")
      .. (from and (" (enviada de " .. from .. ")") or ""),
    "",
    "  " .. key.type .. "  " .. key.comment,
    "  " .. key.fingerprint,
    "",
    "Confira no outro aparelho: ssh-keygen -lf ~/.ssh/id_ed25519.pub",
  }, "\n")
  if vim.fn.confirm(msg, "&Autorizar\n&Cancelar", 2) == 1 then
    cb(key)
  end
end

--- Responde e fecha. Antes de fechar, lê o resto do que o curl ainda está
--- mandando: fechar com dados não lidos faz o sistema mandar um "reset" e o
--- curl perde a resposta (a pessoa que errou o endereço não via nada).
local function respond(client, status, body)
  client:write(
    ("HTTP/1.1 %s\r\nContent-Type: text/plain; charset=utf-8\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s"):format(
      status,
      #body,
      body
    ),
    function()
      if client:is_closing() then
        return
      end
      client:shutdown(function()
        local timer = uv.new_timer()
        local function finish()
          if not timer:is_closing() then
            timer:close()
          end
          if not client:is_closing() then
            client:close()
          end
        end
        timer:start(3000, 0, finish) -- o outro lado não fechou: fecha assim mesmo
        pcall(client.read_start, client, function(err, chunk)
          if err or not chunk then
            finish()
          end
        end)
      end)
    end
  )
end

--- Janela com o comando a rodar no outro aparelho (largura pelo texto, com wrap)
local function receive_window(lines, on_close)
  -- margem de 2 dos dois lados; linha comprida (URL) quebra antes da margem direita
  local inner = 0
  for _, l in ipairs(lines) do
    inner = math.max(inner, vim.fn.strdisplaywidth(l))
  end
  inner = math.max(20, math.min(inner, vim.o.columns - 8))
  local width = inner + 4
  local body = { "" }
  for _, l in ipairs(lines) do
    repeat
      local n = vim.fn.strchars(l)
      local take = n
      while vim.fn.strdisplaywidth(vim.fn.strcharpart(l, 0, take)) > inner do
        take = take - 1
      end
      body[#body + 1] = l ~= "" and ("  " .. vim.fn.strcharpart(l, 0, take)) or ""
      l = vim.fn.strcharpart(l, take)
    until l == ""
  end
  body[#body + 1] = ""
  local height = math.min(#body, vim.o.lines - 6)
  local buf = api.nvim_create_buf(false, true)
  api.nvim_buf_set_lines(buf, 0, -1, false, body)
  vim.bo[buf].bufhidden = "wipe"
  local win = api.nvim_open_win(buf, true, {
    relative = "editor",
    width = width,
    height = height,
    row = math.floor((vim.o.lines - height) / 2) - 1,
    col = math.floor((vim.o.columns - width) / 2),
    border = "rounded",
    title = " Receber chave SSH ",
    title_pos = "center",
    footer = " q cancela ",
    footer_pos = "center",
    style = "minimal",
  })
  vim.wo[win].wrap = false
  local function close()
    if api.nvim_win_is_valid(win) then
      api.nvim_win_close(win, true)
    end
  end
  vim.keymap.set("n", "q", close, { buffer = buf, nowait = true })
  vim.keymap.set("n", "<Esc>", close, { buffer = buf, nowait = true })
  api.nvim_create_autocmd("WinClosed", { pattern = tostring(win), once = true, callback = on_close })
  return close
end

M.config = { receive_timeout = 5 * 60 } -- segundos esperando a chave

--- Recebe a chave pública do outro aparelho por HTTP, só na rede local, com
--- código aleatório e prazo: o aparelho roda `curl -T arquivo.pub URL`.
--- Nada de digitar a chave (um caractere trocado = acesso negado).
--- cb(key) depois de conferida e confirmada. `where` = destino mostrado na
--- confirmação ("neste PC" ou "em <servidor>"; a chave passa por este PC).
function M.receive_key(cb, where)
  local ip = O.lan_ip()
  if not ip then
    return notify("Sem IP de rede local: conecte este PC ao Wi-Fi/cabo", vim.log.levels.WARN)
  end
  local code = O.random_hex(6)
  local server = uv.new_tcp()
  if not server:bind(ip, 0) then
    return notify("Não consegui abrir uma porta em " .. ip, vim.log.levels.ERROR)
  end
  local port = server:getsockname().port
  local url = ("http://%s:%d/%s"):format(ip, port, code)
  local done, close_win, fw = false, nil, nil
  local timer = uv.new_timer()

  local function stop(msg, level)
    if done then
      return
    end
    done = true
    timer:stop()
    timer:close()
    if not server:is_closing() then
      server:close()
    end
    if close_win then
      close_win()
    end
    if fw then
      fw.close()
    end
    if msg then
      notify(msg, level)
    end
  end

  server:listen(8, function(err)
    if err then
      return
    end
    local client = uv.new_tcp()
    server:accept(client)
    local peer = (client:getpeername() or {}).ip
    local buf, sent_continue = "", false
    client:read_start(function(rerr, chunk)
      if rerr or not chunk then
        return client:close()
      end
      buf = buf .. chunk
      if #buf > 16384 then
        client:read_stop()
        return respond(client, "413 Payload Too Large", "grande demais: mande só o arquivo .pub\n")
      end
      local head_end = buf:find("\r\n\r\n", 1, true)
      if not head_end then
        return
      end
      local head = buf:sub(1, head_end + 1)
      local method, target = head:match("^(%u+) (%S+) HTTP/1%.[01]\r\n")
      local path = (target or ""):gsub("[?#].*$", "")
      if
        (method ~= "PUT" and method ~= "POST") or (path ~= "/" .. code and path:sub(1, #code + 2) ~= "/" .. code .. "/")
      then
        client:read_stop()
        return respond(client, "404 Not Found", "não encontrado\n")
      end
      local lower = head:lower()
      local len = tonumber(lower:match("\r\ncontent%-length:%s*(%d+)"))
      if not len then
        client:read_stop()
        return respond(client, "411 Length Required", "use: curl -T ~/.ssh/id_ed25519.pub " .. url .. "\n")
      end
      if lower:find("\r\nexpect:%s*100%-continue") and not sent_continue then
        sent_continue = true
        client:write("HTTP/1.1 100 Continue\r\n\r\n")
      end
      local body = buf:sub(head_end + 4)
      if #body < len then
        return
      end
      client:read_stop()
      body = body:sub(1, len)
      vim.schedule(function() -- vim.fn.sha256 não roda no callback do libuv
        local key, why = Sistema.parse_pubkey(body)
        if not key then
          respond(client, "400 Bad Request", "Chave recusada: " .. why .. "\n")
          return notify(
            "Chave recusada" .. (peer and (" (de " .. peer .. ")") or "") .. ": " .. why,
            vim.log.levels.WARN
          )
        end
        if done then
          return respond(client, "410 Gone", "já recebi uma chave: este endereço fechou\n")
        end
        respond(client, "200 OK", ("Chave recebida: %s\nConfirme no PC.\n"):format(key.fingerprint))
        stop()
        M.confirm_key(key, peer, cb, where)
      end)
    end)
  end)

  timer:start(
    M.config.receive_timeout * 1000,
    0,
    vim.schedule_wrap(function()
      stop("Tempo esgotado: nenhuma chave recebida", vim.log.levels.WARN)
    end)
  )
  close_win = receive_window({
    "No outro aparelho (mesma rede), rode:",
    "",
    "curl -T ~/.ssh/id_ed25519.pub " .. url,
    "",
    "Sem esse arquivo? Crie antes: ssh-keygen -t ed25519",
    "Chave RSA: troque por ~/.ssh/id_rsa.pub",
    "Windows: curl -T %USERPROFILE%\\.ssh\\id_ed25519.pub " .. url,
    "",
    ("Esperando a chave (até %d min)..."):format(M.config.receive_timeout / 60),
  }, function()
    close_win = nil
    vim.schedule(function()
      stop()
    end)
  end)

  -- ufw ligado bloqueia a porta aleatória: regra temporária só para a rede /24
  fw = require("custom.servidores.seguranca.porta_temporaria").open(port, ip, "espera a chave")
  if done then
    fw.close()
  end
end

--- Colar a chave (conteúdo do .pub). Chave quebrada: explica o motivo e
--- pergunta de novo com o texto colado (dá para corrigir). → confirm_key
function M.paste_key(cb, where)
  require("custom.base.avisos_e_perguntas").input_valid(
    "Chave pública (ssh-ed25519 AAAA... nome): ",
    "",
    function(text)
      local key, why = Sistema.parse_pubkey(text)
      if key then
        return true
      end
      return false,
        ("Chave recusada: %s — cole a linha inteira do arquivo .pub (começa com ssh-ed25519 ou ssh-rsa; no outro aparelho: cat ~/.ssh/id_ed25519.pub)"):format(
          why
        )
    end,
    function(text)
      M.confirm_key(Sistema.parse_pubkey(text), nil, cb, where)
    end
  )
end

return M
