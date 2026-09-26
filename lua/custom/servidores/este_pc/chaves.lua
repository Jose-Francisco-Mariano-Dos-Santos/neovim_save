------------------------------------------------------------------
-- CHAVES SSH AUTORIZADAS: quem pode entrar neste PC (ou num servidor).
--
-- O arquivo ~/.ssh/authorized_keys tem uma chave pública por linha: quem
-- tem a chave PRIVADA correspondente entra. Esta tela mostra cada linha com
-- nome e impressão digital (SHA256, igual ao `ssh-keygen -l`), marca as
-- linhas quebradas e deixa adicionar (a), remover (d) e renomear (c).
--
--   neste PC:        <leader>kA  ·  :Servers chaves  ·  <leader>kh → Chaves
--   num servidor:    menu do servidor → "Chaves SSH autorizadas"
--
-- Proteções:
--   * nada é gravado se o arquivo mudou por fora desde que a tela leu
--   * antes de cada mudança fica uma cópia: authorized_keys.bak-nvim
--   * no servidor, avisa antes de remover a chave DESTE PC ou a última chave
--     (ficar trancado para fora)
------------------------------------------------------------------
local M = {}
local api, uv = vim.api, vim.uv
local O = require("custom.base.os")
local Sistema = require("custom.servidores.este_pc.sistema")
local Lista = require("custom.base.lista")
local Ssh = require("custom.servidores.ssh")

local notify = require("custom.base.ui").notifier("Chaves SSH")

M.file = vim.fn.expand("~/.ssh/authorized_keys") -- trocável nos testes

---------------------------------------------------------------
-- Leitura do arquivo (funções puras)
---------------------------------------------------------------
local function is_key_type(w)
  return w:match("^ssh%-[%w@.-]+$") or w:match("^ecdsa%-[%w@.-]+$") or w:match("^sk%-[%w@.-]+$")
end

---@class AuthKeyEntry
---@field n integer         número da linha no arquivo
---@field raw string        linha como está no arquivo
---@field kind "key"|"broken"|"other"
---@field key? table        de Sistema.parse_pubkey (type, key, comment, fingerprint)
---@field options? string   restrições antes da chave (from="...", command="...")

--- Linhas do authorized_keys → entradas (chave válida, quebrada ou outra coisa)
---@return AuthKeyEntry[]
function M.parse(lines)
  local out = {}
  for n, raw in ipairs(lines) do
    local e = { n = n, raw = raw, kind = "other" }
    if raw:match("^%s*[^#%s]") then
      local words = vim.split(vim.trim(raw), "%s+", { trimempty = true })
      local start
      for i, w in ipairs(words) do
        if is_key_type(w) then
          start = i
          break
        end
      end
      local k = start and Sistema.parse_pubkey(table.concat(words, " ", start))
      if k then
        e.kind, e.key, e.options = "key", k, table.concat(words, " ", 1, start - 1)
      else
        e.kind = "broken" -- não é comentário nem linha vazia, mas não é uma chave válida
      end
    end
    out[#out + 1] = e
  end
  return out
end

--- Texto do arquivo → linhas (aceita \r\n e arquivo sem \n no fim)
function M.split(text)
  local lines = vim.split(((text or ""):gsub("\r\n", "\n")), "\n", { plain = true })
  if lines[#lines] == "" then
    lines[#lines] = nil
  end
  return lines
end

function M.join(lines)
  return #lines > 0 and (table.concat(lines, "\n") .. "\n") or ""
end

--- Linha nova de uma chave com outro nome (comentário), mantendo as restrições
function M.renamed(e, comment)
  local k = e.key
  return (e.options ~= "" and (e.options .. " ") or "")
    .. k.type
    .. " "
    .. k.key
    .. (comment ~= "" and (" " .. comment) or "")
end

--- Chaves públicas DESTE PC (~/.ssh/*.pub): key (base64) → nome do arquivo
function M.my_keys()
  local mine = {}
  for _, f in ipairs(vim.fn.glob(vim.fn.expand("~/.ssh") .. "/*.pub", false, true)) do
    local fh = io.open(f, "r")
    if fh then
      local k = Sistema.parse_pubkey(fh:read("*a"))
      fh:close()
      if k then
        mine[k.key] = { file = f, key = k }
      end
    end
  end
  return mine
end

---------------------------------------------------------------
-- Onde está o arquivo: este PC ou um servidor (via ssh)
---------------------------------------------------------------
--- lê → cb(texto | nil, erro)
local function read(server, cb)
  if not server then
    local f = io.open(M.file, "rb")
    if not f then
      return cb("") -- ainda não existe: nenhuma chave
    end
    local text = f:read("*a")
    f:close()
    return cb(text)
  end
  Ssh.run(server, "cat ~/.ssh/authorized_keys 2>/dev/null; true", function(ok, out, err)
    if not ok then
      return cb(nil, err)
    end
    cb(out)
  end)
end

--- grava `new` só se o arquivo ainda for `old` → cb(ok, erro)
local function write(server, old, new, cb)
  if not server then
    local dir = vim.fs.dirname(M.file)
    vim.fn.mkdir(dir, "p")
    uv.fs_chmod(dir, tonumber("700", 8))
    local cur = io.open(M.file, "rb")
    local now = cur and cur:read("*a") or ""
    if cur then
      cur:close()
    end
    if now ~= old then
      return cb(false, "o arquivo mudou por fora desde que a tela leu: atualize (r) e tente de novo")
    end
    if now ~= "" then
      local bak = io.open(M.file .. ".bak-nvim", "wb")
      if bak then
        bak:write(now)
        bak:close()
        uv.fs_chmod(M.file .. ".bak-nvim", tonumber("600", 8))
      end
    end
    local tmp = M.file .. ".tmp-nvim"
    local f = io.open(tmp, "wb")
    if not f then
      return cb(false, "não consegui gravar em " .. dir)
    end
    f:write(new)
    f:close()
    uv.fs_chmod(tmp, tonumber("600", 8))
    local ok, err = uv.fs_rename(tmp, M.file)
    return cb(ok ~= nil, err)
  end
  Ssh.run(server, M.remote_script(old, new), function(ok, _, err)
    cb(ok, err)
  end)
end

--- Script (bash, no servidor): confere o conteúdo antigo, guarda cópia e troca de uma vez
function M.remote_script(old, new)
  return table.concat({
    "set -e",
    "umask 077",
    "mkdir -p ~/.ssh && chmod 700 ~/.ssh",
    "f=~/.ssh/authorized_keys",
    '[ -f "$f" ] || : > "$f"',
    ('printf %%s %s | base64 -d > "$f.old-nvim"'):format(vim.base64.encode(old)),
    'if ! cmp -s "$f" "$f.old-nvim"; then rm -f "$f.old-nvim"; echo "o arquivo mudou por fora: atualize (r) e tente de novo" >&2; exit 3; fi',
    'rm -f "$f.old-nvim"',
    '[ -s "$f" ] && cp "$f" "$f.bak-nvim"',
    ('printf %%s %s | base64 -d > "$f.tmp-nvim"'):format(vim.base64.encode(new)),
    'chmod 600 "$f.tmp-nvim" && mv "$f.tmp-nvim" "$f"',
  }, "\n")
end

---------------------------------------------------------------
-- Tela
---------------------------------------------------------------
local HELP = {
  "# Chaves SSH autorizadas — como funciona",
  "",
  "Cada linha do `~/.ssh/authorized_keys` é uma **chave pública**. Quem tem a",
  "chave **privada** correspondente entra por SSH, sem senha. Remover a linha",
  "tira o acesso **na hora** (sessões já abertas continuam até sair).",
  "",
  "| Símbolo | Quer dizer |",
  "|---|---|",
  "| ● | chave válida: quem tem a privada dela entra |",
  "| ✖ | linha quebrada (digitada errado, cortada): não serve para nada — apague com d |",
  "| ← este PC | é a chave deste computador (sem ela, este PC não entra mais lá) |",
  "",
  "## Teclas",
  "- **a** adicionar: receber do outro aparelho por `curl` (sem digitar), colar, ou uma chave deste PC",
  "- **d** remover · **c** renomear (o nome é só um lembrete de qual aparelho é)",
  "- **y** copiar a impressão digital · **r** atualizar",
  "",
  "## Conferir se é o aparelho certo",
  "No aparelho, rode `ssh-keygen -lf ~/.ssh/id_ed25519.pub` e compare o `SHA256:...`",
  "com o desta tela. Iguais = mesma chave.",
  "",
  "## Desfazer",
  "Antes de cada mudança fica uma cópia em `~/.ssh/authorized_keys.bak-nvim`.",
  "Para voltar: `cp ~/.ssh/authorized_keys.bak-nvim ~/.ssh/authorized_keys`.",
  "",
  "> Nunca envie a chave **privada** (o arquivo sem `.pub`). A tela recusa se você colar uma.",
}

--- Tela de chaves de `server` (nil = este PC)
function M.open(server)
  local where = server and ("em " .. server.name) or "neste PC"
  local state = { text = nil, entries = {} } -- o que a tela leu por último
  local mine = M.my_keys()
  local view

  --- aplica `change(entries) → linhas novas` e grava (confere antes)
  local function apply(change, done_msg)
    local new_lines = change(state.entries)
    if not new_lines then
      return
    end
    write(server, state.text, M.join(new_lines), function(ok, err)
      if not ok then
        return notify("Nada foi gravado: " .. tostring(err), vim.log.levels.ERROR)
      end
      notify(done_msg)
      if view then
        view.refresh()
      end
    end)
  end

  local function without(entry)
    return function(entries)
      local lines = {}
      for _, e in ipairs(entries) do
        if e.n ~= entry.n then
          lines[#lines + 1] = e.raw
        end
      end
      return lines
    end
  end

  local function add_key(k)
    for _, e in ipairs(state.entries) do
      if e.kind == "key" and e.key.key == k.key then
        return notify(("Essa chave já está autorizada (linha %d: %s)"):format(e.n, e.key.comment))
      end
    end
    apply(function(entries)
      local lines = vim.tbl_map(function(e)
        return e.raw
      end, entries)
      lines[#lines + 1] = k.line
      return lines
    end, ("Chave autorizada %s: %s %s"):format(where, k.fingerprint, k.comment))
  end

  local function add()
    local Receber = require("custom.servidores.este_pc.receber_chave")
    local choices = {
      { "receive", "Receber do celular/notebook (curl, sem digitar)" },
      { "paste", "Colar a chave pública (conteúdo do .pub)" },
    }
    for _, m in pairs(mine) do
      choices[#choices + 1] = { "mine", "Chave deste PC: " .. vim.fn.fnamemodify(m.file, ":~"), m.key }
    end
    vim.ui.select(choices, {
      prompt = "Adicionar chave " .. where,
      format_item = function(c)
        return c[2]
      end,
    }, function(c)
      if not c then
        return
      elseif c[1] == "receive" then
        Receber.receive_key(add_key, where)
      elseif c[1] == "paste" then
        vim.ui.input({ prompt = "Chave pública (ssh-ed25519 AAAA... nome): " }, function(text)
          if not text or vim.trim(text) == "" then
            return
          end
          local k, why = Sistema.parse_pubkey(text)
          if not k then
            return notify("Chave recusada: " .. why, vim.log.levels.WARN)
          end
          Receber.confirm_key(k, nil, add_key, where)
        end)
      else
        Receber.confirm_key(c[3], nil, add_key, where)
      end
    end)
  end

  local function remove(e)
    if not e or e.kind == "other" then
      return notify("Selecione uma chave (ou uma linha quebrada) para remover")
    end
    local msg
    if e.kind == "broken" then
      msg = ("Apagar a linha %d (quebrada, não é uma chave válida)?\n\n  %s"):format(e.n, e.raw:sub(1, 70))
    else
      local warn = {}
      if server and mine[e.key.key] then
        warn[#warn + 1] = ("ATENÇÃO: é a chave DESTE PC. Depois disso, este PC (e o Neovim) não entra mais em %s."):format(
          server.name
        )
      end
      local valid = 0
      for _, x in ipairs(state.entries) do
        valid = valid + (x.kind == "key" and 1 or 0)
      end
      if valid == 1 then
        warn[#warn + 1] = "ATENÇÃO: é a ÚLTIMA chave: ninguém mais entra por chave "
          .. (server and "(e o SSH do servidor provavelmente não aceita senha)." or "neste PC.")
      end
      if not server and vim.env.SSH_CONNECTION then
        warn[#warn + 1] =
          "Você está conectado por SSH agora: se for a chave desta sessão, a próxima conexão falha."
      end
      msg = table.concat({
        ("Remover o acesso de '%s' %s?"):format(e.key.comment ~= "" and e.key.comment or "(sem nome)", where),
        "",
        "  " .. e.key.type .. "  " .. e.key.fingerprint,
        "",
        table.concat(warn, "\n"),
      }, "\n")
    end
    if vim.fn.confirm(vim.trim(msg), "&Remover\n&Cancelar", 2) == 1 then
      apply(
        without(e),
        e.kind == "broken" and ("Linha %d apagada"):format(e.n) or ("Acesso removido: " .. e.key.comment)
      )
    end
  end

  local function rename(e)
    if not e or e.kind ~= "key" then
      return notify("Selecione uma chave válida para renomear")
    end
    vim.ui.input({ prompt = "Nome (qual aparelho é): ", default = e.key.comment }, function(name)
      if not name then
        return
      end
      name = vim.trim(name):gsub("%s+", "-") -- sem espaços: o nome é a última palavra da linha
      apply(function(entries)
        return vim.tbl_map(function(x)
          return x.n == e.n and M.renamed(x, name) or x.raw
        end, entries)
      end, "Renomeada: " .. name)
    end)
  end

  local function fit(s, w)
    s = tostring(s or "")
    if vim.fn.strdisplaywidth(s) > w then
      s = vim.fn.strcharpart(s, 0, w - 1) .. "…"
    end
    return s .. (" "):rep(w - vim.fn.strdisplaywidth(s))
  end

  view = Lista.view({
    title = "Chaves SSH autorizadas · " .. (server and server.name or "este PC"),
    fit = true,
    footer = { "a adicionar", "d remover", "c renomear", "y copiar", "? ajuda" },
    render = function(set)
      read(server, function(text, err)
        if not text then
          local lines = { "  Não consegui ler as chaves de " .. server.name .. ":", "" }
          for _, l in ipairs(vim.split(vim.trim(err or ""), "\n")) do
            lines[#lines + 1] = "  " .. l
          end
          return set(lines, {}, { { 0, "DiagnosticError" } })
        end
        state.text = text
        state.entries = M.parse(M.split(text))
        local valid, broken = 0, 0
        for _, e in ipairs(state.entries) do
          valid = valid + (e.kind == "key" and 1 or 0)
          broken = broken + (e.kind == "broken" and 1 or 0)
        end
        local path = server and "~/.ssh/authorized_keys (no servidor)" or vim.fn.fnamemodify(M.file, ":~")
        local lines = {
          ("  %s · %d chave(s) com acesso%s"):format(
            path,
            valid,
            broken > 0 and (" · %d linha(s) quebrada(s)"):format(broken) or ""
          ),
          "  Quem tem a chave PRIVADA de uma destas entra por SSH. d remove o acesso na hora.",
          "",
        }
        local items, hl = {}, { { 0, "Title" }, { 1, "Comment" } }
        local width = math.min(120, vim.o.columns - 4)
        for _, e in ipairs(state.entries) do
          if e.kind == "key" then
            local k = e.key
            local tag = (server and mine[k.key]) and "  ← este PC" or ""
            local extra = e.options ~= "" and ("  restrita: " .. e.options) or ""
            lines[#lines + 1] = ("  ● %3d  %s %s %s%s%s"):format(
              e.n,
              fit(k.comment ~= "" and k.comment or "(sem nome)", 26),
              fit(k.type:gsub("^ssh%-", ""):upper(), 10),
              k.fingerprint,
              tag,
              extra
            )
            hl[#hl + 1] = { #lines - 1, "DiagnosticOk" }
            items[#lines] = e
          elseif e.kind == "broken" then
            lines[#lines + 1] = ("  ✖ %3d  %s"):format(
              e.n,
              fit("linha quebrada (não é chave válida): " .. e.raw, width - 12)
            )
            hl[#hl + 1] = { #lines - 1, "DiagnosticError" }
            items[#lines] = e
          end
        end
        if valid + broken == 0 then
          lines[#lines + 1] = "    nenhuma chave: ninguém entra por chave " .. where .. " (a = adicionar)"
          hl[#hl + 1] = { #lines - 1, "Comment" }
        end
        if O.is_win and not server then
          vim.list_extend(lines, {
            "",
            "  Windows: contas de administrador usam C:\\ProgramData\\ssh\\administrators_authorized_keys",
            "  (o <leader>kh grava lá como administrador); esta tela mostra o arquivo da sua pasta de usuário.",
          })
          hl[#hl + 1] = { #lines - 2, "Comment" }
          hl[#hl + 1] = { #lines - 1, "Comment" }
        end
        set(lines, items, hl)
      end)
    end,
    keys = {
      { "a", add, "adicionar" },
      {
        "d",
        function(e)
          remove(e)
        end,
        "remover",
      },
      {
        "c",
        function(e)
          rename(e)
        end,
        "renomear",
      },
      {
        "y",
        function(e)
          if e and e.kind == "key" then
            vim.fn.setreg("+", e.key.fingerprint)
            notify("Copiado: " .. e.key.fingerprint)
          end
        end,
        "copiar",
      },
      {
        "?",
        function()
          require("custom.deploy").explain("Chaves SSH — ajuda", HELP)
        end,
        "ajuda",
      },
    },
  })
end

return M
